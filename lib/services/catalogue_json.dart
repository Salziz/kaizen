import 'dart:convert';

import 'shortlist_generator.dart';

/// Parses the hosted catalogue JSON:
/// `{"reviewed": "2026-12-02", "currency": "USD", "tools": {name: {...}}}`.
/// Throws [FormatException] on anything malformed, so a broken edit never
/// replaces good prices.
Map<String, ToolPriceEstimate> parseCatalogueJson(String body) {
  final decoded = jsonDecode(body);
  if (decoded is! Map<String, dynamic> || decoded['tools'] is! Map) {
    throw const FormatException('Catalogue JSON needs a "tools" object.');
  }
  final tools = decoded['tools'] as Map<String, dynamic>;
  if (tools.isEmpty) {
    throw const FormatException('Catalogue JSON lists no tools.');
  }
  try {
    return {
      for (final entry in tools.entries)
        entry.key:
            ToolPriceEstimate.fromJson(entry.value as Map<String, dynamic>),
    };
  } on TypeError catch (error) {
    throw FormatException('Catalogue JSON has a malformed tool: $error');
  }
}

/// Encodes a catalogue in the hosted file's format.
String encodeCatalogueJson(
  Map<String, ToolPriceEstimate> catalogue, {
  required String reviewed,
}) {
  const encoder = JsonEncoder.withIndent('  ');
  return '${encoder.convert({
        'reviewed': reviewed,
        'currency': 'USD',
        'tools': {
          for (final entry in catalogue.entries) entry.key: entry.value.toJson(),
        },
      })}\n';
}
