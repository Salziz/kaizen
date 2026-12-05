import 'shortlist_generator.dart';
import '../models/variable_rate.dart';

/// Built-in price catalogue: 37 tools, each reviewed against its provider's
/// pricing page (the first 10 on 2026-12-02, the rest on 2026-12-05; each
/// entry's `lastChecked` says which). Amounts are USD at monthly billing
/// (annual discounts are noted in `basis`). They are not quotes.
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
    category: r'Database and backend',
    summary:
        r'Postgres database with auth, storage, edge functions and realtime.',
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        'Free up to 10,000 requests a month; above that Kaizen assumes '
        'Pro, since Free projects pause after a week without activity and '
        'cap the database at 500 MB.',
    sourceUrl: 'https://supabase.com/pricing',
    lastChecked: '2026-12-02',
    plans: [
      PricePlan(
        name: 'Free',
        monthlyAmount: 0,
        includes:
            '500 MB database, 50,000 monthly active users, 5 GB egress; '
            'pauses after 1 week inactive',
        maxRequests: 10000,
      ),
      PricePlan(
        name: 'Pro',
        monthlyAmount: 25,
        includes:
            '8 GB disk, 100,000 monthly active users, 250 GB egress; '
            'usage beyond that is billed',
      ),
    ],
  ),
  'Firebase': ToolPriceEstimate(
    category: r'Database and backend',
    summary:
        r"Google's app backend: document database, auth, hosting, push messaging.",
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        'Spark (no-cost) plan. Its Firestore quota of 50,000 reads a day '
        '(about 1.5 million a month) covers every rung of the ladder.',
    sourceUrl: 'https://firebase.google.com/pricing',
    lastChecked: '2026-12-02',
    plans: [
      PricePlan(
        name: 'Spark',
        monthlyAmount: 0,
        includes:
            '50,000 reads and 20,000 writes a day, 1 GiB stored, '
            '50,000 monthly active users for auth',
      ),
    ],
  ),
  'Vercel': ToolPriceEstimate(
    category: r'Web hosting',
    summary:
        r'Hosting for web front ends and serverless functions, best with Next.js.',
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        'Hobby is free but for non-commercial use only. Kaizen assumes a '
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
    category: r'Payments',
    summary:
        r'Card payments and subscriptions worldwide (not available to Nigerian businesses directly).',
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'No monthly fee. US online card payments cost 2.9% + $0.30 each '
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
    knownLimitation:
        'Depends on your sales: add how many sales you expect '
        'and their average value to work it out.',
  ),
  'Shopify': ToolPriceEstimate(
    category: r'Storefront',
    summary: r'Hosted online store with products, cart, checkout and admin.',
    monthlyAmount: 39,
    currency: 'USD',
    basis:
        r'Basic plan at monthly billing ($29 a month if billed yearly). '
        'Card payments through Shopify Payments are 2.9% + 30¢ on top.',
    sourceUrl: 'https://www.shopify.com/pricing',
    lastChecked: '2026-12-02',
  ),
  'Sentry': ToolPriceEstimate(
    category: r'Error monitoring',
    summary: r'Crash reports, error tracking and performance traces.',
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        'Developer plan (1 user, 5,000 errors a month). Kaizen assumes '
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
    category: r'Game backend',
    summary:
        r'Game analytics, cloud save, cloud code and multiplayer services.',
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        'Free tier: analytics up to 50,000 monthly active users, 1M Cloud '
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
    category: r'Chat',
    summary: r'Ready-made in-app chat with channels, threads and moderation.',
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        'Maker is free up to 1,000 monthly active users for small teams '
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
    category: r'Background jobs',
    summary: r'Background jobs, schedules and long-running workflows.',
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'Free includes $5 of usage credit a month. Kaizen assumes more '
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
    category: r'AI model API',
    summary: r'One API for hundreds of language models, billed per token.',
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        'No monthly fee; you pay per token for the AI model you choose. '
        'Kaizen reads live model prices from OpenRouter and assumes '
        'about 1,000 input and 300 output tokens per request.',
    sourceUrl: 'https://openrouter.ai/models',
    lastChecked: '2026-12-02',
    tokenPriced: true,
    knownLimitation: 'Pick a model to work out the cost.',
  ),
  r'Neon': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'Free plan (100 compute-hours, 1 GB per project). Kaizen assumes it covers up to 10,000 requests a month; above that Neon bills by usage, so the cost reads as unknown.',
    sourceUrl: r'https://neon.com/pricing',
    lastChecked: '2026-12-05',
    category: r'Database',
    summary:
        r'Serverless Postgres that scales to zero, with database branching.',
    plans: [
      PricePlan(
        name: r'Free',
        monthlyAmount: 0,
        includes: r'100 compute-hours, 1 GB storage, 5 GB egress per project',
        maxRequests: 10000,
      ),
    ],
  ),
  r'MongoDB Atlas': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'Free M0 cluster (512 MB) up to 10,000 requests a month; above that Flex, which is usage-based and capped at $30 a month, taken at its cap.',
    sourceUrl: r'https://www.mongodb.com/pricing',
    lastChecked: '2026-12-05',
    category: r'Database',
    summary: r'Hosted MongoDB document database.',
    plans: [
      PricePlan(
        name: r'Free (M0)',
        monthlyAmount: 0,
        includes: r'512 MB storage',
        maxRequests: 10000,
      ),
      PricePlan(
        name: r'Flex',
        monthlyAmount: 30,
        includes: r'5 GB storage; usage-based, capped at $30 a month',
      ),
    ],
  ),
  r'Convex': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'Free & Starter includes 1M function calls a month; Kaizen assumes at most 10 calls per request, so it covers every rung.',
    sourceUrl: r'https://www.convex.dev/pricing',
    lastChecked: '2026-12-05',
    category: r'Database and backend',
    summary:
        r'Reactive TypeScript backend: database, functions and realtime sync.',
    plans: [
      PricePlan(
        name: r'Free & Starter',
        monthlyAmount: 0,
        includes: r'1M function calls, 0.5 GB database, 1 GB files',
      ),
    ],
  ),
  r'Turso': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'Free plan: 500M rows read and 10M written a month, which covers every rung.',
    sourceUrl: r'https://turso.tech/pricing',
    lastChecked: '2026-12-05',
    category: r'Database',
    summary:
        r'Hosted SQLite (libSQL) with embedded replicas for mobile and edge.',
    plans: [
      PricePlan(
        name: r'Free',
        monthlyAmount: 0,
        includes: r'5 GB storage, 500M rows read, 10M rows written a month',
      ),
    ],
  ),
  r'Clerk': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'Hobby is free up to 50,000 monthly retained users per app, which covers every rung.',
    sourceUrl: r'https://clerk.com/pricing',
    lastChecked: '2026-12-05',
    category: r'Authentication',
    summary: r'Drop-in sign-up, login and user management with prebuilt UI.',
    plans: [
      PricePlan(
        name: r'Hobby',
        monthlyAmount: 0,
        includes: r'50,000 monthly retained users; no MFA or passkeys',
      ),
    ],
  ),
  r'Auth0': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'Free plan up to 25,000 monthly active users, which covers every rung.',
    sourceUrl: r'https://auth0.com/pricing',
    lastChecked: '2026-12-05',
    category: r'Authentication',
    summary: r'Enterprise-grade login, social sign-in and single sign-on.',
    plans: [
      PricePlan(
        name: r'Free',
        monthlyAmount: 0,
        includes: r'25,000 monthly active users, 1 custom domain',
      ),
    ],
  ),
  r'Netlify': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'Free (300 usage credits) up to 10,000 requests a month; Kaizen assumes 100,000 needs Personal at $9 a month.',
    sourceUrl: r'https://www.netlify.com/pricing/',
    lastChecked: '2026-12-05',
    category: r'Web hosting',
    summary: r'Hosting for static sites and web apps with forms and functions.',
    plans: [
      PricePlan(
        name: r'Free',
        monthlyAmount: 0,
        includes: r'300 usage credits a month; site pauses at the limit',
        maxRequests: 10000,
      ),
      PricePlan(
        name: r'Personal',
        monthlyAmount: 9,
        includes: r'1,000 usage credits a month',
      ),
    ],
  ),
  r'Render': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'Hobby workspace is free, plus compute: one 1 CPU / 2 GB instance is $25 a month.',
    sourceUrl: r'https://render.com/pricing',
    lastChecked: '2026-12-05',
    category: r'App hosting',
    summary: r'Hosting for backend services, workers and Postgres.',
    plans: [
      PricePlan(
        name: r'Hobby + 1 CPU instance',
        monthlyAmount: 25,
        includes: r'1 CPU / 2 GB service, 5 GB bandwidth',
      ),
    ],
  ),
  r'Railway': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'Free ($5 credit, services sleep) up to 1,000 requests a month, Hobby ($5 minimum) up to 10,000. Above that it is billed by usage, so the cost reads as unknown.',
    sourceUrl: r'https://railway.com/pricing',
    lastChecked: '2026-12-05',
    category: r'App hosting',
    summary: r'Deploy backends and databases from a repo, billed by usage.',
    plans: [
      PricePlan(
        name: r'Free',
        monthlyAmount: 0,
        includes: r'$5 usage credit; services sleep when idle',
        maxRequests: 1000,
      ),
      PricePlan(
        name: r'Hobby',
        monthlyAmount: 5,
        includes: r'$5 minimum usage, includes $5 credit',
        maxRequests: 10000,
      ),
    ],
  ),
  r'Fly.io': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'Free includes $5 of usage a month; Kaizen assumes that covers up to 10,000 requests. Above that it is pay as you go, so the cost reads as unknown.',
    sourceUrl: r'https://fly.io/pricing/',
    lastChecked: '2026-12-05',
    category: r'App hosting',
    summary: r'Run app servers close to users worldwide, billed by usage.',
    plans: [
      PricePlan(
        name: r'Free',
        monthlyAmount: 0,
        includes: r'$5 of usage a month, up to 3 machines',
        maxRequests: 10000,
      ),
    ],
  ),
  r'Expo': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'Free (15 Android and 15 iOS builds, 1,000 update users a month) up to 10,000 requests; Starter at $19 a month above that.',
    sourceUrl: r'https://expo.dev/pricing',
    lastChecked: '2026-12-05',
    category: r'Mobile builds',
    summary: r'Build, submit and update React Native apps in the cloud (EAS).',
    plans: [
      PricePlan(
        name: r'Free',
        monthlyAmount: 0,
        includes: r'15 Android + 15 iOS builds, 1,000 MAU updates',
        maxRequests: 10000,
      ),
      PricePlan(
        name: r'Starter',
        monthlyAmount: 19,
        includes: r'$45 build credit, 3,000 MAU updates',
      ),
    ],
  ),
  r'Codemagic': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'Free: 500 macOS build minutes a month, enough for a small team at every rung.',
    sourceUrl: r'https://codemagic.io/pricing/',
    lastChecked: '2026-12-05',
    category: r'Mobile builds',
    summary: r'CI/CD for Flutter and native apps, with macOS build machines.',
    plans: [
      PricePlan(
        name: r'Free',
        monthlyAmount: 0,
        includes: r'500 macOS M2 minutes a month, 1 parallel build',
      ),
    ],
  ),
  r'RevenueCat': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'Free until $2,500 of monthly tracked revenue, then 1% of all tracked revenue.',
    sourceUrl: r'https://www.revenuecat.com/pricing/',
    lastChecked: '2026-12-05',
    category: r'In-app subscriptions',
    summary: r'In-app purchases and subscriptions across iOS and Android.',
    isPriceUnknown: true,
    knownLimitation:
        r'Depends on your in-app revenue: free under $2,500 a month, then 1% of it.',
  ),
  r'OneSignal': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'Free: unlimited push for up to 1,000 monthly active users; Kaizen assumes that covers up to 10,000 requests. Above that Growth is $19 plus per-user fees, so it reads as unknown.',
    sourceUrl: r'https://onesignal.com/pricing',
    lastChecked: '2026-12-05',
    category: r'Push notifications',
    summary: r'Push notifications, in-app messages and email for apps.',
    plans: [
      PricePlan(
        name: r'Free',
        monthlyAmount: 0,
        includes: r'Push for 1,000 monthly active users, 10,000 emails',
        maxRequests: 10000,
      ),
    ],
  ),
  r'Paystack': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'No monthly fee. Local payments cost 1.5% + NGN 100 (NGN 100 waived under NGN 2,500, fee capped at NGN 2,000); international cards 3.9% + NGN 100.',
    sourceUrl: r'https://paystack.com/pricing',
    lastChecked: '2026-12-05',
    category: r'Payments',
    summary: r'Card, bank and USSD payments for Nigeria and Africa, in naira.',
    isPriceUnknown: true,
    knownLimitation:
        r'Fees are in naira (1.5% + NGN 100 per local sale, capped at NGN 2,000), so Kaizen does not add them to a USD total.',
  ),
  r'Paddle': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis: r'No monthly fee; 5% + $0.50 per checkout transaction.',
    sourceUrl: r'https://www.paddle.com/pricing',
    lastChecked: '2026-12-05',
    category: r'Payments',
    summary:
        r'Merchant of record: handles payments, sales tax and invoicing for software.',
    transactionFee: TransactionFee(percent: 0.05, fixedPerSale: 0.5),
    knownLimitation:
        'Depends on your sales: add how many sales you expect and their average value to work it out.',
  ),
  r'Resend': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'Free (3,000 emails a month). Kaizen assumes 1 email per 10 requests, so Free covers up to 10,000 requests and 100,000 needs Pro.',
    sourceUrl: r'https://resend.com/pricing',
    lastChecked: '2026-12-05',
    category: r'Email',
    summary:
        r'Developer email API for sign-up, receipt and notification emails.',
    plans: [
      PricePlan(
        name: r'Free',
        monthlyAmount: 0,
        includes: r'3,000 emails a month, 100 a day',
        maxRequests: 10000,
      ),
      PricePlan(
        name: r'Pro',
        monthlyAmount: 20,
        includes: r'50,000 emails a month',
      ),
    ],
  ),
  r'Postmark': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'Free is 100 emails a month. Kaizen assumes 1 email per 10 requests, so Free covers 1,000 requests and Basic covers the rest.',
    sourceUrl: r'https://postmarkapp.com/pricing',
    lastChecked: '2026-12-05',
    category: r'Email',
    summary: r'Transactional email known for fast, reliable delivery.',
    plans: [
      PricePlan(
        name: r'Free',
        monthlyAmount: 0,
        includes: r'100 emails a month',
        maxRequests: 1000,
      ),
      PricePlan(
        name: r'Basic',
        monthlyAmount: 15,
        includes: r'10,000 emails a month',
      ),
    ],
  ),
  r'PostHog': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'Free: 1M events and 5,000 session replays a month, which covers every rung.',
    sourceUrl: r'https://posthog.com/pricing',
    lastChecked: '2026-12-05',
    category: r'Product analytics',
    summary: r'Product analytics, session replay, feature flags and A/B tests.',
    plans: [
      PricePlan(
        name: r'Free',
        monthlyAmount: 0,
        includes: r'1M events, 5,000 recordings, 1M feature flag requests',
      ),
    ],
  ),
  r'Mixpanel': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis: r'Free: up to 1M events a month, which covers every rung.',
    sourceUrl: r'https://mixpanel.com/pricing/',
    lastChecked: '2026-12-05',
    category: r'Product analytics',
    summary: r'Event analytics with funnels, retention and cohorts.',
    plans: [
      PricePlan(
        name: r'Free',
        monthlyAmount: 0,
        includes: r'1M events, 10,000 session replays a month',
      ),
    ],
  ),
  r'Algolia': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'Free up to 10,000 searches a month, then $0.50 per 1,000 on Grow. Kaizen assumes 1 search per request.',
    sourceUrl: r'https://www.algolia.com/pricing/',
    lastChecked: '2026-12-05',
    category: r'Search',
    summary: r'Hosted instant search with typo tolerance and ranking.',
    variableRate: VariableRate(
      freeAllowanceRequests: 10000,
      ratePerRequest: 0.0005,
      maxKnownRequests: null,
    ),
  ),
  r'Cloudinary': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'Free (25 credits a month) up to 10,000 requests; Kaizen assumes 100,000 needs Plus ($99 a month, $89 billed yearly).',
    sourceUrl: r'https://cloudinary.com/pricing',
    lastChecked: '2026-12-05',
    category: r'Images and video',
    summary: r'Image and video upload, transformation and delivery.',
    plans: [
      PricePlan(
        name: r'Free',
        monthlyAmount: 0,
        includes: r'25 monthly credits',
        maxRequests: 10000,
      ),
      PricePlan(
        name: r'Plus',
        monthlyAmount: 99,
        includes: r'225 monthly credits',
      ),
    ],
  ),
  r'UploadThing': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'Free (2 GB) up to 10,000 requests; Kaizen assumes 100,000 needs the 100 GB plan.',
    sourceUrl: r'https://uploadthing.com/pricing',
    lastChecked: '2026-12-05',
    category: r'File uploads',
    summary: r'File uploads and storage for TypeScript apps.',
    plans: [
      PricePlan(
        name: r'2GB App',
        monthlyAmount: 0,
        includes: r'2 GB storage, unlimited uploads',
        maxRequests: 10000,
      ),
      PricePlan(
        name: r'100GB App',
        monthlyAmount: 10,
        includes: r'100 GB storage, private files',
      ),
    ],
  ),
  r'Pusher': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'Sandbox is free: 200,000 messages a day and 100 concurrent connections, which covers every rung for a small app.',
    sourceUrl: r'https://pusher.com/channels/pricing/',
    lastChecked: '2026-12-05',
    category: r'Realtime',
    summary: r'Hosted WebSocket channels for live updates and presence.',
    plans: [
      PricePlan(
        name: r'Sandbox',
        monthlyAmount: 0,
        includes: r'200,000 messages a day, 100 concurrent connections',
      ),
    ],
  ),
  r'Pinecone': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'Starter (free, 2 GB) up to 10,000 requests; Kaizen assumes 100,000 needs Builder.',
    sourceUrl: r'https://www.pinecone.io/pricing/',
    lastChecked: '2026-12-05',
    category: r'Vector database',
    summary: r'Vector database for AI search, RAG and recommendations.',
    plans: [
      PricePlan(
        name: r'Starter',
        monthlyAmount: 0,
        includes: r'2 GB storage, 1M read units a month',
        maxRequests: 10000,
      ),
      PricePlan(
        name: r'Builder',
        monthlyAmount: 20,
        includes: r'10 GB storage, 2M read units a month',
      ),
    ],
  ),
  r'Sanity': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'Free: 20 seats, 10,000 documents and 250,000 API requests a month, which covers every rung.',
    sourceUrl: r'https://www.sanity.io/pricing',
    lastChecked: '2026-12-05',
    category: r'Content management',
    summary: r'Headless CMS with a customizable editing studio.',
    plans: [
      PricePlan(
        name: r'Free',
        monthlyAmount: 0,
        includes: r'10,000 documents, 1M CDN and 250,000 API requests a month',
      ),
    ],
  ),
  r'Mapbox': ToolPriceEstimate(
    monthlyAmount: 0,
    currency: 'USD',
    basis:
        r'50,000 web map loads a month free, then $5 per 1,000. Kaizen assumes 1 map load per request; above 100,000 the rate drops and is not modelled.',
    sourceUrl: r'https://www.mapbox.com/pricing',
    lastChecked: '2026-12-05',
    category: r'Maps',
    summary: r'Custom maps, directions and geocoding for web and mobile.',
    variableRate: VariableRate(
      freeAllowanceRequests: 50000,
      ratePerRequest: 0.005,
      maxKnownRequests: 100000,
    ),
  ),
};
