import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kaizen/models/project_state.dart';
import 'package:kaizen/services/groq_reply_service.dart';
import 'package:kaizen/services/shortlist_generator.dart';
import 'package:kaizen/services/tool_price_catalogue.dart';

http.Client _groqReturning(
  Map<String, Object?> content, {
  void Function(Map<String, dynamic> body)? onRequest,
}) {
  return MockClient((request) async {
    onRequest?.call(jsonDecode(request.body) as Map<String, dynamic>);
    return http.Response(
      jsonEncode({
        'choices': [
          {
            'message': {'content': jsonEncode(content)},
          },
        ],
      }),
      200,
    );
  });
}

const _facts = {
  'projectType': 'customer support chatbot',
  'budget': {
    'amount': 50,
    'currency': 'USD',
    'hard': true,
    'period': 'monthly',
  },
  'platforms': ['web'],
  'features': ['AI replies', 'ticket history'],
};

ToolRecommendation _pick(String name) => ToolRecommendation(
  name: name,
  category: '',
  rationale: 'Fits the support bot because of its AI replies.',
  tradeoff: 'Costs grow with conversations.',
);

void main() {
  group('validateAiPicks', () {
    test('accepts catalogue tools and uses the catalogue spelling', () {
      final picks = validateAiPicks([
        _pick('openrouter'),
        _pick('SUPABASE'),
        _pick('Vercel'),
      ], kToolPriceCatalogue);
      expect(picks!.map((p) => p.name), ['OpenRouter', 'Supabase', 'Vercel']);
    });

    test('rejects an invented tool, so the rules take over', () {
      expect(
        validateAiPicks([
          _pick('OpenRouter'),
          _pick('Supabase'),
          _pick('MadeUpDB'),
        ], kToolPriceCatalogue),
        isNull,
      );
    });

    test('drops duplicates and rejects fewer than three tools', () {
      expect(
        validateAiPicks([
          _pick('Supabase'),
          _pick('supabase'),
          _pick('Vercel'),
        ], kToolPriceCatalogue),
        isNull,
      );
    });
  });

  test('the AI chooses the tools and explains them for this prompt', () async {
    late Map<String, dynamic> sent;
    final service = GroqReplyService(
      apiKey: 'test-key',
      catalogue: kToolPriceCatalogue,
      client: _groqReturning({
        ..._facts,
        'tools': [
          {
            'name': 'OpenRouter',
            'why': 'Lets the support bot answer customers with a cheap model.',
            'tradeoff': 'Per-token cost rises with long chats.',
          },
          {
            'name': 'Supabase',
            'why': 'Stores ticket history and agent logins.',
            'tradeoff': 'You design the schema yourself.',
          },
          {
            'name': 'Vercel',
            'why': 'Hosts the web chat widget.',
            'tradeoff': 'Commercial use needs Pro.',
          },
        ],
      }, onRequest: (body) => sent = body),
    );

    final result = await service.generateShortlistResult(
      'An AI chatbot for customer support on the web, under \$50 a month.',
    );

    expect(result.recommendations.map((r) => r.name), [
      'OpenRouter',
      'Supabase',
      'Vercel',
    ]);
    final first = result.recommendations.first;
    expect(
      first.rationale,
      'Lets the support bot answer customers with a cheap model.',
    );
    expect(first.tradeoff, 'Per-token cost rises with long chats.');
    expect(first.budgetAssessment, isNotEmpty);

    // The catalogue is in the prompt, and the model is told not to price.
    final system = (sent['messages'] as List).first['content'] as String;
    expect(system, contains('- OpenRouter'));
    expect(system, contains('- Stripe'));
    expect(system, contains('Never state prices'));
  });

  test('a bad AI pick falls back to the rule-based shortlist', () async {
    final service = GroqReplyService(
      apiKey: 'test-key',
      catalogue: kToolPriceCatalogue,
      client: _groqReturning({
        ..._facts,
        'tools': [
          {'name': 'NotARealTool', 'why': 'x', 'tradeoff': 'y'},
        ],
      }),
    );

    final result = await service.generateShortlistResult('support chatbot');
    final names = result.recommendations.map((r) => r.name);
    expect(names, contains('Supabase'));
    expect(names, isNot(contains('NotARealTool')));
  });

  test('without AI picks the rules still decide', () {
    final result = generateShortlist(
      ProjectState.fromJson(_facts),
      priceEstimates: kToolPriceCatalogue,
    );
    expect(result.recommendations, isNotEmpty);
  });

  test('slightly different names and key names are still accepted', () async {
    final service = GroqReplyService(
      apiKey: 'test-key',
      catalogue: kToolPriceCatalogue,
      client: _groqReturning({
        ..._facts,
        'tools': [
          {
            'tool': 'OpenRouter (AI models)',
            'rationale': 'AI replies.',
            'downside': 'Token costs.',
          },
          {'name': 'supabase', 'why': 'Tickets.', 'tradeoff': 'Schema work.'},
          {'name': 'Made Up Tool', 'why': 'x', 'tradeoff': 'y'},
          {'name': 'Resend', 'why': 'Ticket emails.', 'tradeoff': 'Limits.'},
        ],
      }),
    );
    final result = await service.generateShortlistResult('support chatbot');
    expect(result.recommendations.map((r) => r.name), [
      'OpenRouter',
      'Supabase',
      'Resend',
    ]);
    expect(result.pickedBy, 'AI');
  });

  test('says why the rules were used when the AI gives no tools', () async {
    final service = GroqReplyService(
      apiKey: 'test-key',
      catalogue: kToolPriceCatalogue,
      client: _groqReturning(_facts),
    );
    final result = await service.generateShortlistResult('support chatbot');
    expect(result.pickedBy, 'Built-in rules (the AI returned no tools)');
  });

  test('retired Llama models move to the current Groq default', () {
    expect(resolveGroqModel(null), 'openai/gpt-oss-120b');
    expect(resolveGroqModel(' '), 'openai/gpt-oss-120b');
    expect(resolveGroqModel('llama-3.3-70b-versatile'), 'openai/gpt-oss-120b');
    expect(resolveGroqModel('llama-3.1-8b-instant'), 'openai/gpt-oss-120b');
    expect(resolveGroqModel('openai/gpt-oss-20b'), 'openai/gpt-oss-20b');
    expect(GroqReplyService(apiKey: 'k').model, 'openai/gpt-oss-120b');
  });
}
