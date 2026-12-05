import 'dart:convert';
import 'dart:io' as io;

import 'package:http/http.dart' as http;

import '../models/project_state.dart';
import 'demo_fallback_service.dart';
import 'shortlist_generator.dart';
import 'catalogue_repository.dart';

/// A minimal http.BaseClient backed directly by dart:io's HttpClient,
/// used instead of package:http's default IOClient.
///
/// The reason this exists: http.Client() on IO platforms resolves to
/// IOClient, whose send() has a catch block of the shape
/// `on SocketException catch (e) { throw ClientException(e.message, url); }`
/// — it silently rewraps genuine connectivity failures (SocketException)
/// AND reached-but-broken-response failures (HttpException) into the
/// same ClientException type, with no field to recover which one it
/// originally was. That collapsing makes it impossible for
/// ChatController.isNetworkUnreachable to correctly distinguish "the
/// phone never reached the service" from "the service was reached and
/// something else broke" — which is the exact distinction TFS-005
/// exists to get right.
///
/// This client deliberately does NOT catch or rewrap exceptions from
/// the underlying HttpClient — SocketException and HttpException
/// propagate to the caller exactly as dart:io throws them, so
/// isNetworkUnreachable can check `is SocketException` and have that
/// mean what it says.
class _UnwrappingIOClient extends http.BaseClient {
  final io.HttpClient _inner = io.HttpClient();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final ioRequest = await _inner.openUrl(request.method, request.url);
    request.headers.forEach((key, value) => ioRequest.headers.set(key, value));

    if (request is http.Request && request.bodyBytes.isNotEmpty) {
      ioRequest.contentLength = request.bodyBytes.length;
      ioRequest.add(request.bodyBytes);
    } else {
      ioRequest.contentLength = 0;
    }

    // Deliberately no try/catch here. A SocketException or HttpException
    // thrown by openUrl(...) or close() below propagates to the caller
    // untouched — that's the entire point of this class.
    final ioResponse = await ioRequest.close();

    final headers = <String, String>{};
    ioResponse.headers.forEach((name, values) {
      headers[name] = values.join(',');
    });

    return http.StreamedResponse(
      ioResponse,
      ioResponse.statusCode,
      contentLength: ioResponse.contentLength == -1
          ? null
          : ioResponse.contentLength,
      headers: headers,
      reasonPhrase: ioResponse.reasonPhrase,
    );
  }

  @override
  void close() {
    _inner.close(force: true);
    super.close();
  }
}

/// Groq's default model. The Llama 3.x models were retired for free and
/// developer keys on 16 August 2026; gpt-oss-120b is Groq's replacement.
const kDefaultGroqModel = 'openai/gpt-oss-120b';

/// Models Kaizen used to offer that Groq no longer serves on free keys.
const kRetiredGroqModels = {'llama-3.3-70b-versatile', 'llama-3.1-8b-instant'};

/// The model to use, given what the user saved: blank or retired names
/// fall back to [kDefaultGroqModel].
String resolveGroqModel(String? saved) {
  final model = saved?.trim() ?? '';
  if (model.isEmpty || kRetiredGroqModels.contains(model)) {
    return kDefaultGroqModel;
  }
  return model;
}

class GroqReplyService {
  GroqReplyService({
    required this.apiKey,
    this.model = kDefaultGroqModel,
    Uri? endpoint,
    http.Client? client,
    Map<String, ToolPriceEstimate>? catalogue,
  }) : _catalogue = catalogue,
       _endpoint =
           endpoint ??
           Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
       _client = client ?? _UnwrappingIOClient();

  factory GroqReplyService.fromEnvironment({http.Client? client}) {
    return GroqReplyService(
      apiKey: const String.fromEnvironment('GROQ_API_KEY'),
      model: resolveGroqModel(const String.fromEnvironment('GROQ_MODEL')),
      client: client,
    );
  }

  final String apiKey;
  final String model;
  final Uri _endpoint;
  final http.Client _client;
  final Map<String, ToolPriceEstimate>? _catalogue;

  Map<String, ToolPriceEstimate> get catalogue =>
      _catalogue ?? CatalogueRepository.instance.catalogue;

  Future<String> generateReply(String prompt) async {
    final result = await generateShortlistResult(prompt);
    return result.toReplyText();
  }

  Future<ShortlistResult> generateShortlistResult(String prompt) async {
    if (apiKey.isEmpty) {
      throw StateError(
        'GROQ_API_KEY is not configured. Run with '
        '--dart-define=GROQ_API_KEY=your-key.',
      );
    }

    var envelope = await _askForFacts(prompt);
    var projectState = ProjectState.fromJson(envelope);

    // The model sometimes reads "do not infer" too strictly and leaves the
    // project type empty for a clear description such as "an AI chatbot
    // for customer support". When simple keyword rules can see a project
    // in the person's own words, ask once more with a nudge.
    if (_isBlank(projectState.projectType)) {
      final userWords = _userWords(prompt);
      final ruleType = DemoFallbackService.extractDemoFacts(
        userWords,
      ).projectType;
      if (ruleType != null) {
        final retry = await _askForFacts(
          prompt,
          hint:
              'The user has described what they want to build, so '
              'projectType must not be null: use a short phrase from their '
              'description.',
        );
        final retried = ProjectState.fromJson(retry);
        if (!_isBlank(retried.projectType)) {
          envelope = retry;
          projectState = retried;
        }
      }
    }

    return generateShortlist(
      projectState,
      priceEstimates: catalogue,
      aiPicks:
          parseAiPicks(
            envelope['tools'] ??
                envelope['recommendations'] ??
                envelope['shortlist'],
          ) ??
          (envelope.containsKey('projectType') ? const [] : null),
    );
  }

  static bool _isBlank(String? value) => value == null || value.trim().isEmpty;

  /// The person's own messages, without the chat controller's preamble.
  static String _userWords(String prompt) {
    final lines = prompt
        .split('\n')
        .where((line) => line.startsWith('- '))
        .map((line) => line.substring(2));
    final joined = lines.join(' ').trim();
    return joined.isEmpty ? prompt : joined;
  }

  Future<Map<String, dynamic>> _askForFacts(
    String prompt, {
    String? hint,
  }) async {
    final response = await _client.post(
      _endpoint,
      headers: {
        'Authorization': 'Bearer $apiKey',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'model': model,
        'messages': [
          {'role': 'system', 'content': buildSystemPrompt(catalogue)},
          if (hint != null) {'role': 'system', 'content': hint},
          {'role': 'user', 'content': prompt},
        ],
        'response_format': {'type': 'json_object'},
      }),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final detail = response.body.trim();
      throw StateError(
        'Groq request failed with HTTP ${response.statusCode}'
        '${detail.isEmpty ? '.' : ': $detail'}',
      );
    }

    final Object? decodedResponse;
    try {
      decodedResponse = jsonDecode(response.body);
    } on FormatException catch (error) {
      throw StateError('Groq returned invalid response JSON: ${error.message}');
    }
    if (decodedResponse is! Map<String, dynamic>) {
      throw StateError('Groq returned a response that was not a JSON object.');
    }
    final choices = decodedResponse['choices'];
    if (choices is! List || choices.isEmpty || choices.first is! Map) {
      throw StateError('Groq returned no valid completion choice.');
    }
    final message = choices.first['message'];
    if (message is! Map || message['content'] is! String) {
      throw StateError('Groq returned a completion without text content.');
    }
    final text = message['content'] as String;
    if (text.trim().isEmpty) {
      throw StateError('Groq returned no text content.');
    }

    final Object? envelope;
    try {
      envelope = jsonDecode(text);
    } on FormatException catch (error) {
      throw StateError(
        'Groq returned invalid project facts JSON: ${error.message}',
      );
    }
    if (envelope is! Map<String, dynamic>) {
      throw StateError(
        'Groq returned project facts that were not a JSON object.',
      );
    }

    return envelope;
  }
}

/// The system prompt: extract the stated facts, then choose 3 to 6 tools
/// from the catalogue below and explain each for this project. Prices are
/// never asked of the model; Kaizen adds them from the catalogue.
String buildSystemPrompt(Map<String, ToolPriceEstimate> catalogue) {
  final tools = StringBuffer();
  for (final entry in catalogue.entries) {
    final e = entry.value;
    final category = e.category.isEmpty ? '' : ' [${e.category}]';
    final summary = e.summary.isEmpty ? e.basis : e.summary;
    final entryPrice = e.tokenPriced
        ? 'pay per token'
        : e.transactionFee != null
        ? e.transactionFee!.label
        : e.monthlyAmount == 0
        ? 'free plan available'
        : 'from ${e.currency} ${e.monthlyAmount.toStringAsFixed(0)}/month';
    tools.writeln('- ${entry.key}$category: $summary ($entryPrice)');
  }
  return 'You help someone choose the tools to build their app.\n\n'
      'STEP 1. Extract only facts the user explicitly stated, and do not '
      'infer missing details. Use keys projectType (string or null), budget '
      '(object with numeric amount, currency string, hard boolean, and '
      'period "monthly", "total" or "unspecified", or null), platforms '
      '(array of strings) and features (array of strings). Use null for an '
      'unstated projectType or budget and empty arrays for unstated '
      'platforms or features. If the user says tools must be free, or '
      'states a hard zero-cost requirement without a figure, record budget '
      'as amount 0, currency "USD" unless another was stated, hard true, '
      'period "unspecified". A stated free constraint is a budget, not a '
      'feature. '
      'Record period "monthly" or "total" only when explicitly stated.\n\n'
      'STEP 2. If projectType is not null, choose 3 to 6 tools for this '
      'specific project ONLY from the catalogue below, spelled exactly as '
      'listed; if the ideal tool is not listed, choose the closest listed '
      'tool instead of naming an unlisted one. Pick what the project actually needs (for example auth, '
      'payments, AI, email, maps) instead of a generic stack, prefer tools '
      'that fit the stated budget and platforms, and do not pick two tools '
      'that do the same job unless you say they are alternatives. For each '
      'tool give: name, why (one or two sentences on why it fits THIS '
      "project, naming the user's features) and tradeoff (one sentence on "
      'the main downside for this project). Never state prices; the app '
      'adds them. If projectType is null, return an empty tools array.\n\n'
      'Return one JSON object with keys projectType, budget, platforms, '
      'features and tools (array of objects with keys name, why, '
      'tradeoff).\n\n'
      'CATALOGUE:\n$tools';
}

/// Reads the model's tool picks, accepting the key names models commonly
/// use instead of the requested ones. Returns null when there are none, and
/// an empty list when the AI was asked but answered without usable tools
/// (so the shortlist says the built-in rules were used, and why).
List<ToolRecommendation>? parseAiPicks(Object? raw) {
  if (raw is Map) {
    // e.g. {"tools": {"tools": [...]}} or a single object
    raw = raw['tools'] ?? raw['items'] ?? [raw];
  }
  if (raw is! List) return raw == null ? null : const [];
  String? text(Map item, List<String> keys) {
    for (final key in keys) {
      final value = item[key];
      if (value is String && value.trim().isNotEmpty) return value;
    }
    return null;
  }

  final picks = <ToolRecommendation>[];
  for (final item in raw) {
    if (item is String) {
      // Bare names get a generic reason rather than being dropped.
      picks.add(
        ToolRecommendation(
          name: item,
          category: '',
          rationale: 'Suggested by the AI for this project.',
          tradeoff: 'Check its limits against your expected usage.',
        ),
      );
      continue;
    }
    if (item is! Map) continue;
    final name = text(item, const ['name', 'tool', 'toolName', 'title']);
    if (name == null) continue;
    picks.add(
      ToolRecommendation(
        name: name,
        category: text(item, const ['category']) ?? '',
        rationale:
            text(item, const ['why', 'rationale', 'reason', 'fit']) ??
            'Suggested by the AI for this project.',
        tradeoff:
            text(item, const ['tradeoff', 'tradeOff', 'downside', 'cons']) ??
            'Check its limits against your expected usage.',
      ),
    );
  }
  return picks;
}
