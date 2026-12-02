// Writes the built-in price catalogue to catalogue/tool_prices.json, the
// hosted copy the app downloads at launch.
//
//   dart run tool/export_catalogue.dart 2026-12-02
//
// After editing prices in lib/services/tool_price_catalogue.dart, run this
// and commit both files; test/catalogue_json_test.dart checks they match.
import 'dart:io';

import 'package:kaizen/services/catalogue_json.dart';
import 'package:kaizen/services/tool_price_catalogue.dart';

void main(List<String> args) {
  final reviewed = args.isNotEmpty ? args.first : _latestCheck();
  File('catalogue/tool_prices.json').writeAsStringSync(
    encodeCatalogueJson(kToolPriceCatalogue, reviewed: reviewed),
  );
  stdout.writeln('Wrote catalogue/tool_prices.json (reviewed $reviewed).');
}

String _latestCheck() {
  final dates = kToolPriceCatalogue.values.map((e) => e.lastChecked).toList()
    ..sort();
  return dates.last;
}
