import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/models/pricing.dart';
import 'package:kaizen/models/usage_level.dart';
import 'package:kaizen/services/recommendation_gate.dart';
import 'package:kaizen/services/shortlist_generator.dart';
import 'package:kaizen/services/stack_diagram.dart';
import 'package:kaizen/services/subscription_tracker.dart';
import 'package:kaizen/services/tool_price_catalogue.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

const _shortlist = ShortlistResult(
  gate: GateResult(verdict: GateVerdict.enough),
  recommendations: [
    ToolRecommendation(
      name: 'Supabase',
      category: 'Database and backend',
      rationale: 'r',
      tradeoff: 't',
    ),
    ToolRecommendation(
      name: 'Vercel',
      category: 'Web hosting',
      rationale: 'r',
      tradeoff: 't',
    ),
    ToolRecommendation(
      name: 'Stripe',
      category: 'Payments',
      rationale: 'r',
      tradeoff: 't',
    ),
  ],
);

TrackedSubscription _sub(
  String tool, {
  double? cost,
  int? day,
  String? plan,
  double? was,
  double? limit,
  double? used,
}) => TrackedSubscription(
  id: tool,
  projectTitle: 'Support Bot',
  toolName: tool,
  planName: plan,
  monthlyCost: cost,
  currency: 'USD',
  priceWhenTracked: was ?? cost,
  billingDay: day,
  freeLimit: limit,
  usageAmount: used,
);

void main() {
  group('Stack diagram', () {
    test('groups tools by layer with costs that match the estimate', () {
      final diagram = buildStackDiagram(
        appLabel: 'Support Bot',
        shortlist: _shortlist,
        chosenToolNames: const ['Supabase', 'Vercel'],
        usageLevel: UsageLevel.scale,
        catalogue: kToolPriceCatalogue,
      );
      expect(diagram.groups.map((g) => g.layer), [
        DiagramLayer.hosting,
        DiagramLayer.data,
      ]);
      final supabase = diagram.groups[1].nodes.single;
      expect(supabase.planName, 'Pro');
      expect(supabase.costLabel, r'$25/mo');
      expect(diagram.totalLabel, r'$45/mo');
    });

    test('an unknown cost stays Unknown and blanks the total', () {
      final diagram = buildStackDiagram(
        appLabel: '',
        shortlist: _shortlist,
        chosenToolNames: const ['Supabase', 'Stripe'],
        usageLevel: UsageLevel.growth,
        catalogue: kToolPriceCatalogue,
      );
      expect(diagram.appLabel, 'Your app');
      final stripe = diagram.groups
          .expand((g) => g.nodes)
          .singleWhere((n) => n.toolName == 'Stripe');
      expect(stripe.costLabel, 'Unknown');
      expect(diagram.totalLabel, 'Unknown');
    });

    test('exports Mermaid text with every tool linked to the app', () {
      final mermaid = buildStackDiagram(
        appLabel: 'My "best" app',
        shortlist: _shortlist,
        chosenToolNames: const ['Supabase', 'Vercel'],
        usageLevel: UsageLevel.starter,
        catalogue: kToolPriceCatalogue,
      ).toMermaid();
      expect(mermaid, startsWith('flowchart TD\n'));
      expect(mermaid, contains("app[\"My 'best' app\"]"));
      expect(mermaid, contains('subgraph g0["Hosting and builds"]'));
      expect(mermaid, contains('Supabase Free<br/>Free'));
      expect('app -->'.allMatches(mermaid).length, 2);
    });

    test('categories map to sensible layers', () {
      expect(layerForCategory('AI model API'), DiagramLayer.ai);
      expect(layerForCategory('Authentication'), DiagramLayer.usersAndMoney);
      expect(layerForCategory('Push notifications'), DiagramLayer.messaging);
      expect(layerForCategory('Mobile builds'), DiagramLayer.hosting);
      expect(layerForCategory('Something new'), DiagramLayer.monitoring);
    });
  });

  group('Subscription tracking', () {
    test('tracking chosen tools uses the plan at the chosen usage', () {
      var n = 0;
      final subs = trackChosenTools(
        projectTitle: 'Support Bot',
        chosenToolNames: const ['Supabase', 'Stripe'],
        requestsPerMonth: 100000,
        catalogue: kToolPriceCatalogue,
        newId: () => 'id${n++}',
      );
      expect(subs.first.planName, 'Pro');
      expect(subs.first.monthlyCost, 25);
      expect(subs.first.priceWhenTracked, 25);
      expect(subs.last.monthlyCost, isNull); // per-sale fees, not guessed
    });

    test('a per-token tool is tracked at the chosen model\'s price', () {
      const model = AiModelPrice(
        id: 'openai/gpt-4o-mini',
        name: 'GPT-4o mini',
        inputPerToken: 0.00000015,
        outputPerToken: 0.0000006,
      );
      final subs = trackChosenTools(
        projectTitle: 'Support Desk',
        chosenToolNames: const ['OpenRouter'],
        requestsPerMonth: 10000,
        catalogue: kToolPriceCatalogue,
        newId: () => 'id',
        aiModel: model,
      );
      expect(subs.single.monthlyCost, closeTo(3.30, 0.001));
      expect(subs.single.planName, 'GPT-4o mini');
      final unpriced = trackChosenTools(
        projectTitle: 'Support Desk',
        chosenToolNames: const ['OpenRouter'],
        requestsPerMonth: 10000,
        catalogue: kToolPriceCatalogue,
        newId: () => 'id',
      );
      expect(unpriced.single.monthlyCost, isNull);
    });

    test('monthly spend counts paid, free and unknown separately', () {
      final spend = monthlySpend([
        _sub('Vercel', cost: 20),
        _sub('Shopify', cost: 39),
        _sub('Supabase', cost: 0),
        _sub('Stripe'),
      ]);
      expect(spend.totalsByCurrency, {'USD': 59});
      expect(spend.paidCount, 2);
      expect(spend.freeCount, 1);
      expect(spend.unknownCount, 1);
      expect(spend.isComplete, isFalse);
    });

    test('renewals: next date, short months, and soonest first', () {
      expect(nextRenewal(15, DateTime(2026, 12, 5)), DateTime(2026, 12, 15));
      expect(nextRenewal(3, DateTime(2026, 12, 5)), DateTime(2027, 1, 3));
      expect(nextRenewal(31, DateTime(2027, 2, 10)), DateTime(2027, 2, 28));
      expect(nextRenewal(5, DateTime(2026, 12, 5, 18)), DateTime(2026, 12, 5));

      final soon = upcomingRenewals([
        _sub('Shopify', cost: 39, day: 18),
        _sub('Vercel', cost: 20, day: 8),
        _sub('Supabase', cost: 0, day: 6), // free: no renewal reminder
        _sub('Far', cost: 5, day: 1), // 27 days away
      ], DateTime(2026, 12, 5));
      expect(soon.map((r) => r.subscription.toolName), ['Vercel', 'Shopify']);
      expect(soon.first.daysAway, 3);
    });

    test('spots a catalogue price change for a tracked plan', () {
      final changes = priceChanges([
        _sub('Supabase', cost: 20, plan: 'Pro', was: 20),
        _sub('Vercel', cost: 20, plan: 'Pro', was: 20),
        _sub('Gone Tool', cost: 9, was: 9),
      ], kToolPriceCatalogue);
      expect(changes.single.subscription.toolName, 'Supabase');
      expect(
        changes.single.message,
        r'Supabase Pro went from $20 to $25 a month.',
      );
    });

    test('warns when a free plan is nearly used up', () {
      final near = nearFreeLimit([
        _sub('Supabase', cost: 0, limit: 500, used: 410),
        _sub('Resend', cost: 0, limit: 3000, used: 900),
        _sub('Clerk', cost: 0, limit: 10000, used: 9900),
      ]);
      expect(near.map((s) => s.toolName), ['Clerk', 'Supabase']);
    });

    test('saves and loads on the device, and survives bad data', () async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      final store = SubscriptionStore();
      await store.save([_sub('Vercel', cost: 20, day: 8, plan: 'Pro')]);
      final loaded = await store.load();
      expect(loaded.single.toolName, 'Vercel');
      expect(loaded.single.billingDay, 8);
      expect(loaded.single.planName, 'Pro');

      await SharedPreferencesAsync().setString(
        'tracked_subscriptions_v1',
        'not json',
      );
      expect(await store.load(), isEmpty);
    });
  });
}
