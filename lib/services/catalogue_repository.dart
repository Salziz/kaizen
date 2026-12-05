import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'catalogue_json.dart';
import 'shortlist_generator.dart';
import 'tool_price_catalogue.dart';

export 'catalogue_json.dart';

/// Where the hosted price catalogue lives. Editing this file on GitHub
/// updates prices in every installed app on its next launch.
const kHostedCatalogueUrl =
    'https://raw.githubusercontent.com/Salziz/kaizen/main/catalogue/tool_prices.json';

const _cacheKey = 'hosted_price_catalogue';

/// Holds the price catalogue the app is using right now.
///
/// It starts as the built-in [kToolPriceCatalogue], switches to the last
/// cached hosted copy, then to a freshly downloaded one. Any failure keeps
/// the copy it already has.
class CatalogueRepository extends ChangeNotifier {
  CatalogueRepository({
    http.Client? client,
    this.url = kHostedCatalogueUrl,
    Map<String, ToolPriceEstimate> fallback = kToolPriceCatalogue,
  })  : _client = client ?? http.Client(),
        _catalogue = fallback;

  /// The app-wide instance.
  static final CatalogueRepository instance = CatalogueRepository();

  final http.Client _client;
  final String url;
  // Created on first refresh, so reading prices never needs storage.
  late final SharedPreferencesAsync _preferences = SharedPreferencesAsync();

  Map<String, ToolPriceEstimate> _catalogue;
  CatalogueSource _source = CatalogueSource.builtIn;

  Map<String, ToolPriceEstimate> get catalogue => _catalogue;
  CatalogueSource get source => _source;

  /// Loads the cached copy, then tries the network. Safe to call more than
  /// once; never throws.
  Future<void> refresh() async {
    try {
      final cached = await _preferences.getString(_cacheKey);
      if (cached != null) {
        _use(parseCatalogueJson(cached), CatalogueSource.cached);
      }
    } catch (_) {
      // A bad cache is ignored; the built-in copy stays.
    }

    try {
      final response = await _client
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return;
      final parsed = parseCatalogueJson(response.body);
      _use(parsed, CatalogueSource.hosted);
      await _preferences.setString(_cacheKey, response.body);
    } catch (_) {
      // Offline or a broken file: keep what we have.
    }
  }

  void _use(Map<String, ToolPriceEstimate> catalogue, CatalogueSource source) {
    _catalogue = catalogue;
    _source = source;
    notifyListeners();
  }
}

enum CatalogueSource { builtIn, cached, hosted }
