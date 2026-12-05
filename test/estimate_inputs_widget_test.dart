import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/models/project_item.dart';
import 'package:kaizen/services/recommendation_gate.dart';
import 'package:kaizen/services/shortlist_generator.dart';
import 'package:kaizen/widgets/shortlist_estimate_widget.dart';

const _shopShortlist = ShortlistResult(
  gate: GateResult(verdict: GateVerdict.enough),
  recommendations: [
    ToolRecommendation(
      name: 'Shopify',
      category: 'Storefront',
      rationale: 'Hosted store',
      tradeoff: 'Monthly fee',
    ),
    ToolRecommendation(
      name: 'Stripe',
      category: 'Payments',
      rationale: 'Card payments',
      tradeoff: 'Per-sale fees',
    ),
  ],
);

const _aiShortlist = ShortlistResult(
  gate: GateResult(verdict: GateVerdict.enough),
  recommendations: [
    ToolRecommendation(
      name: 'OpenRouter',
      category: 'AI model API',
      rationale: 'Many models',
      tradeoff: 'Per-token cost',
    ),
  ],
);

const _knownModel = AiModelPrice(
  id: 'openai/gpt-4o-mini',
  name: 'GPT-4o mini',
  inputPerToken: 0.00000015,
  outputPerToken: 0.0000006,
);

const _cheapModel = AiModelPrice(
  id: 'test/small-model',
  name: 'Small Model',
  inputPerToken: 0.0000001,
  outputPerToken: 0.0000004,
);

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  testWidgets('entering sales turns Stripe from Unknown into a real figure', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(const ShortlistEstimateWidget(shortlist: _shopShortlist)),
    );

    await tester.tap(find.byKey(const Key('tool_checkbox_Shopify')));
    await tester.tap(find.byKey(const Key('tool_checkbox_Stripe')));
    await tester.pump();

    expect(find.byKey(const Key('sales_inputs')), findsOneWidget);
    expect(find.text('Unknown (recurring)'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('project_estimate_total'))).data,
      'Unknown',
    );

    await tester.enterText(
      find.byKey(const Key('sales_per_month_field')),
      '500',
    );
    await tester.enterText(find.byKey(const Key('average_sale_field')), '20');
    await tester.pump();

    // 2.9% of $10,000 + 500 × $0.30 = $440; plus Shopify Basic $39.
    expect(find.text(r'$440/month (recurring)'), findsOneWidget);
    expect(
      find.text(r'500 sales × $20 at 2.9% + $0.30 per sale'),
      findsOneWidget,
    );
    expect(find.text(r'$479 / month'), findsOneWidget);
  });

  testWidgets('no sales question when no marked tool charges per sale', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(const ShortlistEstimateWidget(shortlist: _shopShortlist)),
    );
    await tester.tap(find.byKey(const Key('tool_checkbox_Shopify')));
    await tester.pump();

    expect(find.byKey(const Key('sales_inputs')), findsNothing);
    expect(find.text('Plan: Basic'), findsNothing); // Shopify has one price
  });

  testWidgets('an AI tool is priced with a default model straight away', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        ShortlistEstimateWidget(
          shortlist: _aiShortlist,
          loadAiModels: () async => const [_cheapModel, _knownModel],
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('tool_checkbox_OpenRouter')));
    await tester.pumpAndSettle();

    // GPT-4o mini is on the default list, so it wins over the cheaper model.
    expect(find.byKey(const Key('ai_model_default_note')), findsOneWidget);
    expect(find.textContaining('Priced with GPT-4o mini'), findsOneWidget);
    // 10,000 requests × (1,000 × $0.00000015 + 300 × $0.0000006) = $3.30
    expect(find.text(r'$3.30 / month'), findsOneWidget);
  });

  testWidgets('picking a live AI model prices the requests', (tester) async {
    await tester.pumpWidget(
      _host(
        ShortlistEstimateWidget(
          shortlist: _aiShortlist,
          loadAiModels: () async => const [_cheapModel, _knownModel],
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('tool_checkbox_OpenRouter')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('ai_model_picker')), findsOneWidget);

    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('ai_model_field')),
        matching: find.byType(TextField),
      ),
      'small',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Small Model').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai_model_default_note')), findsNothing);

    // 10,000 requests × (1,000 × $0.0000001 + 300 × $0.0000004) = $2.20
    expect(find.text(r'$2.20 / month'), findsOneWidget);
    expect(
      find.byKey(const Key('contribution_basis_OpenRouter')),
      findsOneWidget,
    );
  });

  testWidgets('if live model prices fail, the cost stays Unknown', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        ShortlistEstimateWidget(
          shortlist: _aiShortlist,
          loadAiModels: () async => throw StateError('offline'),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('tool_checkbox_OpenRouter')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('ai_models_error')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('project_estimate_total'))).data,
      'Unknown',
    );
  });

  testWidgets('tools ticked last time come back ticked', (tester) async {
    List<String>? reported;
    await tester.pumpWidget(
      _host(
        ShortlistEstimateWidget(
          shortlist: _shopShortlist,
          initiallyChosen: const ['Shopify', 'Not In This Shortlist'],
          onEstimateChanged: (tools, _) => reported = tools,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('project_estimate_total')), findsOneWidget);
    expect(reported, ['Shopify']);
  });

  test('saved projects without chosenTools still load', () {
    final project = ProjectItem.fromJson({
      'id': 'p1',
      'title': 'Old',
      'description': '',
      'domain': 'Web',
      'tools': <String>[],
      'estimatedMonthlyCost': r'$0',
      'updatedAt': '2026-12-01T00:00:00.000',
    });
    expect(project.chosenTools, isEmpty);
    final round = ProjectItem.fromJson(
      project.copyWith(chosenTools: ['Shopify']).toJson(),
    );
    expect(round.chosenTools, ['Shopify']);
  });
}
