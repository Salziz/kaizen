import '../models/usage_level.dart';
import 'project_estimate.dart';
import 'shortlist_generator.dart';

/// Builds the plain-text "stack summary" a user shares once they have
/// marked the tools they want to build with.
///
/// The summary follows the same honesty rules as the on-screen estimate:
/// a tool the catalogue holds no figure for reads "Unknown", a partial
/// figure carries its limitation, and no grand total is printed unless
/// every chosen tool has a complete figure in one currency.
String buildStackSummary({
  required String projectTitle,
  required ShortlistResult shortlist,
  required List<String> chosenToolNames,
  required UsageLevel usageLevel,
  required Map<String, ToolPriceEstimate> catalogue,
  SalesVolume? sales,
  AiModelPrice? aiModel,
}) {
  if (chosenToolNames.isEmpty) {
    throw ArgumentError.value(
      chosenToolNames,
      'chosenToolNames',
      'A stack summary needs at least one chosen tool.',
    );
  }

  final title = projectTitle.trim().isEmpty ? 'My project' : projectTitle.trim();
  final estimate = buildProjectEstimate(
    chosenToolNames: chosenToolNames,
    usageLevel: usageLevel,
    catalogue: catalogue,
    sales: sales,
    aiModel: aiModel,
  );
  final byName = {
    for (final recommendation in shortlist.recommendations)
      recommendation.name: recommendation,
  };

  final buffer = StringBuffer()
    ..writeln('$title: starter stack from Kaizen')
    ..writeln();

  for (final contribution in estimate.contributions) {
    final recommendation = byName[contribution.toolName];
    final category =
        recommendation == null ? '' : ' (${recommendation.category})';
    final plan =
        contribution.planName == null ? '' : ', ${contribution.planName} plan';
    buffer.writeln('- ${contribution.toolName}$category: '
        '${_formatCost(contribution)}$plan');
    if (contribution.costBasis != null) {
      buffer.writeln('  Worked out from: ${contribution.costBasis}');
    }
    if (recommendation != null && recommendation.rationale.trim().isNotEmpty) {
      buffer.writeln('  Why: ${recommendation.rationale.trim()}');
    }
    if (contribution.hasKnownLimitation) {
      buffer.writeln('  Note: ${contribution.knownLimitation}');
    }
  }

  buffer
    ..writeln()
    ..writeln('Usage assumption: ${estimate.usageAssumptionLabel}.');

  final total = estimate.total;
  if (total != null) {
    final allRecurring = estimate.contributions.every((c) => c.isRecurring);
    final allOneTime = estimate.contributions.every((c) => !c.isRecurring);
    final unit = allRecurring ? ' a month' : '';
    final cadence = allRecurring
        ? ''
        : allOneTime
            ? ' (one-time)'
            : ' (mixes one-time and monthly costs)';
    buffer.writeln('Estimated total: '
        '${_money(total, estimate.currency ?? 'USD')}$unit$cadence.');
  } else {
    buffer.writeln('Estimated total: not shown, because at least one tool '
        'has an unknown or partial figure.');
  }

  final checkedDates = estimate.contributions
      .map((c) => c.lastChecked)
      .where((d) => d.trim().isNotEmpty)
      .toSet()
      .toList()
    ..sort();
  if (checkedDates.isNotEmpty) {
    buffer.writeln('Prices last checked: ${checkedDates.join(', ')}.');
  }

  buffer.write('These are catalogue estimates, not live quotes. Check each '
      "provider's pricing before committing to a budget.");
  return buffer.toString();
}

String _formatCost(ToolContribution contribution) {
  final cost = contribution.monthlyCost;
  if (cost == null) {
    return 'Unknown';
  }
  final unit = contribution.isRecurring ? '/month' : ' one-time';
  final partial = contribution.hasKnownLimitation ? ' (partial)' : '';
  return '${_money(cost, contribution.currency)}$unit$partial';
}

String _money(double amount, String currency) {
  final symbol = switch (currency) {
    'USD' => '\$',
    'EUR' => '€',
    'GBP' => '£',
    _ => '$currency ',
  };
  return '$symbol${formatMoneyAmount(amount)}';
}

/// Whole amounts print without cents ("440"), others with two ("2.20").
/// Rounds to the cent first, so floating-point dust like 440.0000001 still
/// reads as a whole amount.
String formatMoneyAmount(double amount) {
  final cents = (amount * 100).round();
  return cents % 100 == 0
      ? (cents ~/ 100).toString()
      : (cents / 100).toStringAsFixed(2);
}
