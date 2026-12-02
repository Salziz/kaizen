import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/models/usage_level.dart';
import 'package:kaizen/services/recommendation_gate.dart';
import 'package:kaizen/services/shortlist_generator.dart';
import 'package:kaizen/services/stack_summary.dart';

void main() {
  const shortlist = ShortlistResult(
    gate: GateResult(verdict: GateVerdict.enough),
    recommendations: [
      ToolRecommendation(
        name: 'Supabase',
        category: 'Backend',
        rationale: 'Postgres, auth and storage in one place.',
        tradeoff: 'Less control than a custom backend.',
      ),
      ToolRecommendation(
        name: 'Mystery Tool',
        category: 'Analytics',
        rationale: 'Tracks usage.',
        tradeoff: 'None known.',
      ),
    ],
  );

  const catalogue = {
    'Supabase': ToolPriceEstimate(
      monthlyAmount: 25,
      currency: 'USD',
      basis: 'Pro plan',
      sourceUrl: 'https://supabase.com/pricing',
      lastChecked: '2026-09-01',
    ),
    'Setup Kit': ToolPriceEstimate(
      monthlyAmount: 40,
      currency: 'USD',
      basis: 'One-time licence',
      sourceUrl: 'https://example.com',
      lastChecked: '2026-08-15',
      isRecurring: false,
    ),
  };

  test('prints a monthly total when every chosen tool has a full figure', () {
    final summary = buildStackSummary(
      projectTitle: 'Campus marketplace',
      shortlist: shortlist,
      chosenToolNames: const ['Supabase'],
      usageLevel: UsageLevel.growth,
      catalogue: catalogue,
    );

    expect(summary, startsWith('Campus marketplace: starter stack from Kaizen'));
    expect(summary, contains(r'- Supabase (Backend): $25/month'));
    expect(summary, contains('Why: Postgres, auth and storage in one place.'));
    expect(summary,
        contains('Usage assumption: assumes around 10,000 requests a month.'));
    expect(summary, contains(r'Estimated total: $25 a month.'));
    expect(summary, contains('Prices last checked: 2026-09-01.'));
    expect(summary, endsWith('before committing to a budget.'));
  });

  test('never prints a total when a chosen tool is not in the catalogue', () {
    final summary = buildStackSummary(
      projectTitle: 'Campus marketplace',
      shortlist: shortlist,
      chosenToolNames: const ['Supabase', 'Mystery Tool'],
      usageLevel: UsageLevel.starter,
      catalogue: catalogue,
    );

    expect(summary, contains('- Mystery Tool (Analytics): Unknown'));
    expect(summary, contains('Estimated total: not shown'));
    expect(summary, isNot(contains(r'Estimated total: $')));
  });

  test('labels mixed one-time and monthly costs instead of hiding them', () {
    final summary = buildStackSummary(
      projectTitle: '  ',
      shortlist: shortlist,
      chosenToolNames: const ['Supabase', 'Setup Kit'],
      usageLevel: UsageLevel.growth,
      catalogue: catalogue,
    );

    expect(summary, startsWith('My project: starter stack from Kaizen'));
    expect(summary, contains(r'- Setup Kit: $40 one-time'));
    expect(summary,
        contains(r'Estimated total: $65 (mixes one-time and monthly costs).'));
    expect(summary, contains('Prices last checked: 2026-08-15, 2026-09-01.'));
  });

  test('refuses to build a summary with no chosen tools', () {
    expect(
      () => buildStackSummary(
        projectTitle: 'Empty',
        shortlist: shortlist,
        chosenToolNames: const [],
        usageLevel: UsageLevel.growth,
        catalogue: catalogue,
      ),
      throwsArgumentError,
    );
  });
}
