import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/pricing.dart';

/// OpenRouter's public model list. Reading it needs no account or key and
/// costs nothing; it only lists models and their per-token prices.
const kOpenRouterModelsUrl = 'https://openrouter.ai/api/v1/models';

/// Parses OpenRouter's `/models` response into priced models.
///
/// Prices arrive as strings in USD per token. Models with a missing,
/// negative or variable ("-1") price are skipped rather than guessed, and
/// free models are kept (a real $0 price). Sorted by cost per request.
List<AiModelPrice> parseOpenRouterModels(String body) {
  final decoded = jsonDecode(body);
  if (decoded is! Map<String, dynamic> || decoded['data'] is! List) {
    throw const FormatException('OpenRouter response has no "data" list.');
  }
  final models = <AiModelPrice>[];
  for (final item in decoded['data'] as List) {
    if (item is! Map<String, dynamic>) continue;
    final id = item['id'];
    final pricing = item['pricing'];
    if (id is! String || pricing is! Map<String, dynamic>) continue;
    final input = double.tryParse('${pricing['prompt']}');
    final output = double.tryParse('${pricing['completion']}');
    if (input == null || output == null || input < 0 || output < 0) continue;
    final name = item['name'];
    models.add(
      AiModelPrice(
        id: id,
        name: name is String && name.trim().isNotEmpty ? name.trim() : id,
        inputPerToken: input,
        outputPerToken: output,
      ),
    );
  }
  models.sort((a, b) => a.costPerRequest().compareTo(b.costPerRequest()));
  return models;
}

/// Fetches live model prices from OpenRouter, once per app run.
///
/// There is deliberately no built-in price list to fall back on: if the
/// fetch fails, the AI model cost stays "Unknown" instead of showing stale
/// numbers as if they were current.
class AiModelPriceService {
  AiModelPriceService({http.Client? client, this.url = kOpenRouterModelsUrl})
    : _client = client ?? http.Client();

  static final AiModelPriceService instance = AiModelPriceService();

  final http.Client _client;
  final String url;
  Future<List<AiModelPrice>>? _pending;

  /// Returns the live list, or throws if OpenRouter can't be reached.
  Future<List<AiModelPrice>> models() {
    return _pending ??= _fetch().catchError((Object error) {
      _pending = null; // allow a retry next time
      throw error;
    });
  }

  Future<List<AiModelPrice>> _fetch() async {
    final response = await _client
        .get(Uri.parse(url))
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      throw StateError('OpenRouter answered ${response.statusCode}.');
    }
    return parseOpenRouterModels(response.body);
  }
}

/// Well-known, low-cost general models, best first. The first one OpenRouter
/// still lists becomes the starting choice, so an AI tool is priced straight
/// away instead of showing "Unknown" until a model is picked.
const kDefaultAiModelIds = [
  'openai/gpt-4o-mini',
  'openai/gpt-4.1-mini',
  'google/gemini-2.5-flash',
  'google/gemini-2.0-flash-001',
  'meta-llama/llama-3.3-70b-instruct',
];

/// The model to price with until the person picks one: the first of
/// [kDefaultAiModelIds] in [models], else the cheapest paid model (free
/// models are rate limited, so they understate a real bill), else null.
AiModelPrice? pickDefaultAiModel(List<AiModelPrice> models) {
  for (final id in kDefaultAiModelIds) {
    for (final model in models) {
      if (model.id == id) return model;
    }
  }
  for (final model in models) {
    if (model.costPerRequest() > 0) return model;
  }
  return models.isEmpty ? null : models.first;
}
