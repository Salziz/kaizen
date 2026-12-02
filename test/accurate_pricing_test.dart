import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kaizen/models/project_state.dart';
import 'package:kaizen/models/usage_level.dart';
import 'package:kaizen/services/ai_model_prices.dart';
import 'package:kaizen/services/catalogue_repository.dart';
import 'package:kaizen/services/project_estimate.dart';
import 'package:kaizen/services/shortlist_generator.dart';
import 'package:kaizen/services/tool_price_catalogue.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// Shaped like OpenRouter's GET /api/v1/models response (prices are USD per
/// token, as strings). Model names here are made up for the test.
const _openRouterSample = '''
{"data": [
  {"id": "test/big-model", "name": "Big Model",
   "pricing": {"prompt": "0.000003", "completion": "0.000015"}},
  {"id": "test/small-model", "name": "Small Model",
   "pricing": {"prompt": "0.0000001", "completion": "0.0000004"}},
  {"id": "test/free-model", "name": "Free Model",
   "pricing": {"prompt": "0", "completion": "0"}},
  {"id": "test/router", "name": "Auto Router",
   "pricing": {"prompt": "-1", "completion": "-1"}},
  {"id": "test/broken", "pricing": {"prompt": "n/a"}}
]}
''';

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  group('Plans follow usage', () {
    test('Supabase is Free at 10k requests and Pro at 100k', () {
      final supabase = kToolPriceCatalogue['Supabase']!;
      expect(supabase.planAt(10000)!.name, 'Free');
      expect(supabase.costAtRequests(10000), 0);
      expect(supabase.planAt(100000)!.name, 'Pro');
      expect(supabase.costAtRequests(100000), 25);
    });

    test('a rung no plan covers reads as unknown', () {
      const capped = ToolPriceEstimate(
        monthlyAmount: 0,
        currency: 'USD',
        basis: 'Free only',
        sourceUrl: 'https://example.com',
        lastChecked: '2026-12-02',
        plans: [
          PricePlan(
              name: 'Free', monthlyAmount: 0, includes: '', maxRequests: 1000),
        ],
      );
      expect(capped.costAtRequests(1000), 0);
      expect(capped.costAtRequests(10000), isNull);
    });

    test('the estimate names the plan for each tool', () {
      final estimate = buildProjectEstimate(
        chosenToolNames: const ['Supabase', 'Vercel', 'Stream Chat'],
        usageLevel: UsageLevel.scale,
        catalogue: kToolPriceCatalogue,
      );
      final plans = {
        for (final c in estimate.contributions) c.toolName: c.planName,
      };
      expect(plans, {'Supabase': 'Pro', 'Vercel': 'Pro', 'Stream Chat': 'Start'});
      expect(estimate.total, 25 + 20 + 499);
    });
  });

  group('Stripe with stated sales', () {
    test('is unknown until sales are given, then exact', () {
      final stripe = kToolPriceCatalogue['Stripe']!;
      expect(stripe.costAtRequests(10000), isNull);

      const sales = SalesVolume(salesPerMonth: 500, averageSale: 20);
      // 2.9% of $10,000 = $290, plus 500 × $0.30 = $150.
      expect(stripe.costAtRequests(10000, sales: sales), closeTo(440, 1e-9));
    });

    test('a shop with known sales gets a real total', () {
      final estimate = buildProjectEstimate(
        chosenToolNames: const ['Supabase', 'Shopify', 'Stripe'],
        usageLevel: UsageLevel.scale,
        catalogue: kToolPriceCatalogue,
        sales: const SalesVolume(salesPerMonth: 500, averageSale: 20),
      );
      final stripe =
          estimate.contributions.singleWhere((c) => c.toolName == 'Stripe');
      expect(stripe.knownLimitation, isNull);
      expect(stripe.costBasis, r'500 sales × $20 at 2.9% + $0.30 per sale');
      // Supabase Pro 25 + Shopify Basic 39 + Stripe 440
      expect(estimate.total, closeTo(504, 1e-9));
    });

    test('budget checks still call Stripe a variable charge', () {
      final result = generateShortlist(
        const ProjectState(
          projectType: 'online store',
          budget: Budget(
            amount: 0,
            currency: 'USD',
            hard: true,
            period: BudgetPeriod.monthly,
          ),
        ),
        priceEstimates: kToolPriceCatalogue,
      );
      final stripe =
          result.recommendations.singleWhere((r) => r.name == 'Stripe');
      expect(stripe.budgetAssessment, contains('2.9% + \$0.30 per sale'));
      expect(stripe.budgetAssessment, contains('exceeds'));
    });
  });

  group('AI model prices from OpenRouter', () {
    test('parses prices, skips variable and broken entries, sorts by cost', () {
      final models = parseOpenRouterModels(_openRouterSample);
      expect(models.map((m) => m.id), [
        'test/free-model',
        'test/small-model',
        'test/big-model',
      ]);
      final big = models.last;
      expect(big.inputPerMillion, closeTo(3, 1e-9));
      expect(big.outputPerMillion, closeTo(15, 1e-9));
      // 1,000 × $0.000003 + 300 × $0.000015 = $0.0075 per request
      expect(big.costPerRequest(), closeTo(0.0075, 1e-12));
    });

    test('OpenRouter cost is unknown until a model is picked', () {
      final big = parseOpenRouterModels(_openRouterSample).last;
      final withoutModel = buildProjectEstimate(
        chosenToolNames: const ['OpenRouter'],
        usageLevel: UsageLevel.growth,
        catalogue: kToolPriceCatalogue,
      );
      expect(withoutModel.total, isNull);

      final withModel = buildProjectEstimate(
        chosenToolNames: const ['OpenRouter'],
        usageLevel: UsageLevel.growth,
        catalogue: kToolPriceCatalogue,
        aiModel: big,
      );
      // 10,000 requests × $0.0075
      expect(withModel.total, closeTo(75, 1e-9));
      expect(withModel.contributions.single.costBasis, contains('Big Model'));
    });

    test('the service fetches once and reports failures', () async {
      var calls = 0;
      final service = AiModelPriceService(
        client: MockClient((request) async {
          calls++;
          expect(request.url.toString(), kOpenRouterModelsUrl);
          return http.Response(_openRouterSample, 200);
        }),
      );
      expect(await service.models(), hasLength(3));
      await service.models();
      expect(calls, 1);

      final failing = AiModelPriceService(
        client: MockClient((_) async => http.Response('busy', 503)),
      );
      expect(failing.models(), throwsStateError);
    });

    test('AI projects get OpenRouter on the shortlist; others do not', () {
      final ai = generateShortlist(
        const ProjectState(
          projectType: 'customer support chatbot',
          platforms: ['web'],
        ),
        priceEstimates: kToolPriceCatalogue,
      );
      expect(ai.recommendations.map((r) => r.name), contains('OpenRouter'));

      final plain = generateShortlist(
        const ProjectState(
          projectType: 'email newsletter tool',
          platforms: ['web'],
        ),
        priceEstimates: kToolPriceCatalogue,
      );
      expect(
          plain.recommendations.map((r) => r.name), isNot(contains('OpenRouter')));
    });
  });

  group('Hosted catalogue', () {
    test('the committed JSON file matches the built-in catalogue', () {
      final file = File('catalogue/tool_prices.json').readAsStringSync();
      final hosted = parseCatalogueJson(file);
      expect(hosted.keys, kToolPriceCatalogue.keys);
      for (final name in kToolPriceCatalogue.keys) {
        expect(hosted[name]!.toJson(), kToolPriceCatalogue[name]!.toJson(),
            reason: '$name differs: run dart run tool/export_catalogue.dart');
      }
    });

    test('rejects malformed files instead of replacing good prices', () {
      expect(() => parseCatalogueJson('{}'), throwsFormatException);
      expect(() => parseCatalogueJson('{"tools": {}}'), throwsFormatException);
      expect(
        () => parseCatalogueJson('{"tools": {"X": {"monthlyAmount": "free"}}}'),
        throwsFormatException,
      );
    });

    test('uses downloaded prices, caches them, and survives going offline',
        () async {
      final updated = Map.of(kToolPriceCatalogue)
        ..['Shopify'] = const ToolPriceEstimate(
          monthlyAmount: 45,
          currency: 'USD',
          basis: 'Basic, new price',
          sourceUrl: 'https://www.shopify.com/pricing',
          lastChecked: '2027-01-15',
        );
      final body = encodeCatalogueJson(updated, reviewed: '2027-01-15');

      final online = CatalogueRepository(
        client: MockClient((_) async => http.Response(body, 200)),
      );
      expect(online.source, CatalogueSource.builtIn);
      await online.refresh();
      expect(online.source, CatalogueSource.hosted);
      expect(online.catalogue['Shopify']!.monthlyAmount, 45);

      // A later launch with no network falls back to the cached download.
      final offline = CatalogueRepository(
        client: MockClient((_) async => throw const SocketException('down')),
      );
      await offline.refresh();
      expect(offline.source, CatalogueSource.cached);
      expect(offline.catalogue['Shopify']!.monthlyAmount, 45);
    });

    test('a broken download keeps the built-in prices', () async {
      final repo = CatalogueRepository(
        client: MockClient((_) async => http.Response('<html>oops', 200)),
      );
      await repo.refresh();
      expect(repo.source, CatalogueSource.builtIn);
      expect(repo.catalogue, same(kToolPriceCatalogue));
    });
  });
}
