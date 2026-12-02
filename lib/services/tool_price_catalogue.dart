import 'shortlist_generator.dart';
import '../models/variable_rate.dart';

/// Built-in price catalogue, reviewed against each provider's pricing page
/// on 2026-12-02. Amounts are USD at monthly billing (annual discounts are
/// noted in `basis`). They are not quotes.
///
/// This is the fallback copy. The app first loads the hosted copy at
/// `catalogue/tool_prices.json` in the GitHub repo (see
/// `catalogue_repository.dart`), so prices can be updated without a new
/// release. A test keeps the two identical.
///
/// HOW PLANS MAP TO THE USAGE LADDER
/// Providers meter in their own units (users, errors, runs, bandwidth), while
/// Kaizen's ladder counts requests a month. Each plan's `maxRequests` is the
/// highest ladder rung Kaizen assumes it covers, and `basis` states why.
/// A rung no plan covers reads as unknown.
///
/// STRIPE
/// Stripe has no monthly fee; it charges 2.9% + $0.30 per successful US card
/// payment. The cost is unknown until the user says how many sales they
/// expect and their average value, then it is exact arithmetic.
const Map<String, ToolPriceEstimate> kToolPriceCatalogue = {
  'Supabase': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis: 'Free up to 10,000 requests a month; above that Kaizen assumes '
        'Pro, since Free projects pause after a week without activity and '
        'cap the database at 500 MB.',
    sourceUrl: 'https://supabase.com/pricing',
    lastChecked: '2026-12-02',
    plans: [
      PricePlan(
        name: 'Free',
        monthlyAmount: 0,
        includes: '500 MB database, 50,000 monthly active users, 5 GB egress; '
            'pauses after 1 week inactive',
        maxRequests: 10000,
      ),
      PricePlan(
        name: 'Pro',
        monthlyAmount: 25,
        includes: '8 GB disk, 100,000 monthly active users, 250 GB egress; '
            'usage beyond that is billed',
      ),
    ],
  ),
  'Firebase': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis: 'Spark (no-cost) plan. Its Firestore quota of 50,000 reads a day '
        '(about 1.5 million a month) covers every rung of the ladder.',
    sourceUrl: 'https://firebase.google.com/pricing',
    lastChecked: '2026-12-02',
    plans: [
      PricePlan(
        name: 'Spark',
        monthlyAmount: 0,
        includes: '50,000 reads and 20,000 writes a day, 1 GiB stored, '
            '50,000 monthly active users for auth',
      ),
    ],
  ),
  'Vercel': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis: 'Hobby is free but for non-commercial use only. Kaizen assumes a '
        'project at 100,000 requests a month is commercial, so it uses Pro.',
    sourceUrl: 'https://vercel.com/pricing',
    lastChecked: '2026-12-02',
    plans: [
      PricePlan(
        name: 'Hobby',
        monthlyAmount: 0,
        includes: '1M function invocations a month; non-commercial use only',
        maxRequests: 10000,
      ),
      PricePlan(
        name: 'Pro',
        monthlyAmount: 20,
        includes: r'$20 of usage credit a month, then pay as you go',
      ),
    ],
  ),
  'Stripe': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis: r'No monthly fee. US online card payments cost 2.9% + $0.30 each '
        '(international cards add 1.5%).',
    sourceUrl: 'https://stripe.com/pricing',
    lastChecked: '2026-12-02',
    variableRate: VariableRate(
      freeAllowanceRequests: 0,
      ratePerRequest: 0.30,
      maxKnownRequests: null,
    ),
    isRecurring: true,
    transactionFee: TransactionFee(percent: 0.029, fixedPerSale: 0.30),
    knownLimitation: 'Depends on your sales: add how many sales you expect '
        'and their average value to work it out.',
  ),
  'Shopify': ToolPriceEstimate(
    monthlyAmount: 39,
    currency: 'USD',
    basis: r'Basic plan at monthly billing ($29 a month if billed yearly). '
        'Card payments through Shopify Payments are 2.9% + 30¢ on top.',
    sourceUrl: 'https://www.shopify.com/pricing',
    lastChecked: '2026-12-02',
  ),
  'Sentry': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis: 'Developer plan (1 user, 5,000 errors a month). Kaizen assumes '
        'fewer than 1 error per 20 requests, so it covers every rung. A team '
        r'of more than one needs Team at $29 a month.',
    sourceUrl: 'https://sentry.io/pricing/',
    lastChecked: '2026-12-02',
    plans: [
      PricePlan(
        name: 'Developer',
        monthlyAmount: 0,
        includes: '1 user, 5,000 errors, 5M spans, 50 replays a month',
      ),
    ],
  ),
  'Unity Gaming Services': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis: 'Free tier: analytics up to 50,000 monthly active users, 1M Cloud '
        'Code invocations and 1M Cloud Save writes a month.',
    sourceUrl: 'https://unity.com/products/gaming-services/pricing',
    lastChecked: '2026-12-02',
    plans: [
      PricePlan(
        name: 'Free',
        monthlyAmount: 0,
        includes: '50,000 monthly active users, 1M Cloud Code invocations',
      ),
    ],
  ),
  'Stream Chat': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis: 'Maker is free up to 1,000 monthly active users for small teams '
        r'(under 5 people and $10K monthly revenue). Kaizen assumes more '
        r'than 10,000 requests a month needs Start, at $499 monthly '
        r'($399 if billed yearly).',
    sourceUrl: 'https://getstream.io/chat/pricing/',
    lastChecked: '2026-12-02',
    plans: [
      PricePlan(
        name: 'Maker',
        monthlyAmount: 0,
        includes: '1,000 monthly active users, 100 concurrent connections',
        maxRequests: 10000,
      ),
      PricePlan(
        name: 'Start',
        monthlyAmount: 499,
        includes: '10,000 monthly active users, 2M API calls a month',
      ),
    ],
  ),
  'Trigger.dev': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis: r'Free includes $5 of usage credit a month. Kaizen assumes more '
        r'than 10,000 requests a month needs Hobby ($10 credit). Heavy '
        'compute beyond the credit is billed per second.',
    sourceUrl: 'https://trigger.dev/pricing',
    lastChecked: '2026-12-02',
    plans: [
      PricePlan(
        name: 'Free',
        monthlyAmount: 0,
        includes: r'$5 usage credit, 20 concurrent runs, 10 schedules',
        maxRequests: 10000,
      ),
      PricePlan(
        name: 'Hobby',
        monthlyAmount: 10,
        includes: r'$10 usage credit, 50 concurrent runs, 100 schedules',
      ),
    ],
  ),
  'OpenRouter': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis: 'No monthly fee; you pay per token for the AI model you choose. '
        'Kaizen reads live model prices from OpenRouter and assumes '
        'about 1,000 input and 300 output tokens per request.',
    sourceUrl: 'https://openrouter.ai/models',
    lastChecked: '2026-12-02',
    tokenPriced: true,
    knownLimitation: 'Pick a model to work out the cost.',
  ),
};
