import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/models/usage_level.dart';
import 'package:kaizen/screens/stack_diagram_screen.dart';
import 'package:kaizen/screens/subscriptions_screen.dart';
import 'package:kaizen/services/stack_diagram.dart';
import 'package:kaizen/services/recommendation_gate.dart';
import 'package:kaizen/services/shortlist_generator.dart';
import 'package:kaizen/services/subscription_tracker.dart';
import 'package:kaizen/services/tool_price_catalogue.dart';
import 'package:kaizen/widgets/shortlist_estimate_widget.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

const _shortlist = ShortlistResult(
  gate: GateResult(verdict: GateVerdict.enough),
  recommendations: [
    ToolRecommendation(
      name: 'Shopify',
      category: 'Storefront',
      rationale: 'Hosted store',
      tradeoff: 'Monthly fee',
    ),
    ToolRecommendation(
      name: 'Supabase',
      category: 'Database and backend',
      rationale: 'Orders and logins',
      tradeoff: 'Schema work',
    ),
  ],
);

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  testWidgets('"Track these tools" saves the marked tools with their plan', (
    tester,
  ) async {
    final store = SubscriptionStore();
    await tester.pumpWidget(
      _host(
        ShortlistEstimateWidget(
          shortlist: _shortlist,
          projectTitle: 'Nova Store',
          catalogue: kToolPriceCatalogue,
          subscriptionStore: store,
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('tool_checkbox_Shopify')));
    await tester.tap(find.byKey(const Key('tool_checkbox_Supabase')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('track_stack_button')));
    await tester.tap(find.byKey(const Key('track_stack_button')));
    await tester.pumpAndSettle();

    final saved = await tester.runAsync(store.load);
    expect(saved!.map((s) => s.toolName), ['Shopify', 'Supabase']);
    expect(saved.first.monthlyCost, 39);
    expect(saved.last.planName, 'Free');
    expect(find.textContaining('Tracking 2 tools'), findsOneWidget);
  });

  testWidgets('"See diagram" draws the chosen tools and the total', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        ShortlistEstimateWidget(
          shortlist: _shortlist,
          projectTitle: 'Nova Store',
          catalogue: kToolPriceCatalogue,
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('tool_checkbox_Shopify')));
    await tester.tap(find.byKey(const Key('tool_checkbox_Supabase')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('view_diagram_button')));
    await tester.tap(find.byKey(const Key('view_diagram_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('stack_diagram')), findsOneWidget);
    expect(find.byKey(const Key('diagram_node_Shopify')), findsOneWidget);
    expect(find.byKey(const Key('diagram_node_Supabase')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('diagram_total'))).data,
      r'$39/mo',
    );
  });

  testWidgets('a big total stays on one line on a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final diagram = buildStackDiagram(
      appLabel: 'df',
      shortlist: _shortlist,
      chosenToolNames: const ['Shopify', 'Supabase', 'Stream Chat', 'Vercel'],
      usageLevel: UsageLevel.scale,
      catalogue: kToolPriceCatalogue,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: StackDiagramScreen(
          diagram: diagram,
          usageLabel: diagram.estimate.usageAssumptionLabel,
          onShareMermaid: (_) async {},
          onTrack: () async {},
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final total = tester.renderObject<RenderParagraph>(
      find.byKey(const Key('diagram_total')),
    );
    expect(total.text.toPlainText(), r'$583/mo');
    expect(total.size.height, lessThan(40)); // one line, not wrapped
  });

  testWidgets('Export shares the diagram as a PNG image', (tester) async {
    final diagram = buildStackDiagram(
      appLabel: 'Nova Store',
      shortlist: _shortlist,
      chosenToolNames: const ['Shopify', 'Supabase'],
      usageLevel: UsageLevel.growth,
      catalogue: kToolPriceCatalogue,
    );
    Uint8List? shared;
    String? name;
    await tester.pumpWidget(
      MaterialApp(
        home: StackDiagramScreen(
          diagram: diagram,
          usageLabel: diagram.estimate.usageAssumptionLabel,
          onShareImage: (png, fileName) async {
            shared = png;
            name = fileName;
          },
        ),
      ),
    );
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('export_image_button')));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();
    expect(name, 'nova-store-stack.png');
    expect(shared, isNotNull);
    expect(shared!.sublist(1, 4), 'PNG'.codeUnits);
  });

  testWidgets('Subscriptions shows spend, a limit warning and renewals', (
    tester,
  ) async {
    final store = SubscriptionStore();
    await tester.runAsync(
      () => store.save(const [
        TrackedSubscription(
          id: '1',
          projectTitle: 'Support Bot',
          toolName: 'Vercel',
          planName: 'Pro',
          monthlyCost: 20,
          currency: 'USD',
          priceWhenTracked: 20,
          billingDay: 8,
        ),
        TrackedSubscription(
          id: '2',
          projectTitle: 'Nova Store',
          toolName: 'Shopify',
          monthlyCost: 39,
          currency: 'USD',
          priceWhenTracked: 39,
        ),
        TrackedSubscription(
          id: '3',
          projectTitle: 'Support Bot',
          toolName: 'Supabase',
          planName: 'Free',
          monthlyCost: 0,
          currency: 'USD',
          priceWhenTracked: 0,
          freeLimit: 500,
          freeLimitUnit: 'MB',
          usageAmount: 410,
        ),
      ]),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SubscriptionsScreen(
            store: store,
            catalogue: kToolPriceCatalogue,
            now: () => DateTime(2026, 12, 5),
          ),
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(const Key('monthly_spend_total'))).data,
      r'$59',
    );
    expect(find.text('Supabase is at 82% of its free plan'), findsOneWidget);
    expect(find.text('Renews in 3 days'), findsOneWidget);
  });

  testWidgets(
    'dismissing the edit sheet mid-typing does not crash; save works',
    (tester) async {
      final store = SubscriptionStore();
      await tester.runAsync(
        () => store.save(const [
          TrackedSubscription(
            id: '1',
            projectTitle: 'Support Bot',
            toolName: 'OpenRouter',
            monthlyCost: null,
            currency: 'USD',
            priceWhenTracked: null,
          ),
        ]),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SubscriptionsScreen(
              store: store,
              catalogue: kToolPriceCatalogue,
            ),
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();

      // Open, type, then swipe the sheet away (the bug Salim hit).
      await tester.tap(find.byKey(const Key('tracked_OpenRouter')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('edit_cost')), '5');
      await tester.fling(
        find.byKey(const Key('edit_cost')),
        const Offset(0, 600),
        2000,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('edit_cost')), findsNothing);

      // Open again and save a cost and billing day.
      await tester.tap(find.byKey(const Key('tracked_OpenRouter')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('edit_cost')), '5');
      await tester.enterText(find.byKey(const Key('edit_billing_day')), '12');
      await tester.tap(find.byKey(const Key('edit_save')));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final saved = await tester.runAsync(store.load);
      expect(saved!.single.monthlyCost, 5);
      expect(saved.single.billingDay, 12);
    },
  );

  testWidgets('Subscriptions explains how to start when empty', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SubscriptionsScreen())),
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('subscriptions_empty')), findsOneWidget);
  });
}
