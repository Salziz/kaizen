# Kaizen

Pick the right tools for your next build — before you write a line of code.

## What it does

Starting a new project usually means guessing your way through a stack: which framework, which backend, which services, and what it's all going to cost before you've shipped anything. Kaizen turns that guesswork into a short conversation.

Describe your app — by typing or by voice — and Kaizen recommends the tools best suited to build it, at the lowest realistic cost, with a clear breakdown of why each one made the list.

| Onboarding | Projects | Chat with voice input | Estimate with sales | Share |
| --- | --- | --- | --- | --- |
| ![Onboarding](docs/screenshots/onboarding.png) | ![Projects](docs/screenshots/projects.png) | ![Chat](docs/screenshots/chat-voice.png) | ![Estimate](docs/screenshots/estimate-sales.png) | ![Share](docs/screenshots/estimate-share.png) |

The projects shown in the screenshots are the sample workspaces the app seeds on first launch.

## Features

- **Voice or text input.** Tap the mic and describe your project. The words appear in the composer so you can correct them before sending. Uses the platform's speech recogniser (Android, iOS, and Chrome on the web).
- **AI-picked shortlist.** With a Groq key, the AI reads your prompt and picks three to six tools from a catalogue of 37 (databases, auth, hosting, mobile builds, payments including Paystack, email, analytics, search, maps, AI and more), explaining why each fits your project and its main downside. It can only pick tools in the catalogue, and Kaizen adds the prices itself, so the AI never makes up a number. If its answer doesn't check out, Kaizen falls back to its built-in rules.
- **Upfront cost estimate.** Mark the tools you want and move along a fixed usage ladder (1k, 10k, 100k requests a month). Each tool's price comes from its real plans, so moving up the ladder switches, for example, Supabase from Free to Pro ($25). Unknown prices read "Unknown" and never become a made-up total.
- **Per-sale fees worked out.** For payment tools like Stripe (2.9% + $0.30 per sale), enter your expected sales a month and average sale, and Kaizen calculates the fee exactly.
- **Live AI model prices.** For AI projects Kaizen suggests OpenRouter and lets you pick from its live model list (read from OpenRouter's free public API, no key needed). The cost is worked out per token, assuming about 1,000 input and 300 output tokens per request. If the list can't be loaded, the cost stays "Unknown" rather than showing old numbers.
- **Prices you can update without a release.** The price catalogue is hosted in this repo at [`catalogue/tool_prices.json`](catalogue/tool_prices.json). The app downloads it at launch, caches it for offline use, and falls back to the copy built into the app.
- **Shareable stack summary.** One tap sends a plain-text summary of the chosen stack, costs, usage assumption and price-check dates to any app through the share sheet.
- **Projects.** Each project keeps its own conversation, recommended tools and status.
- **Works without a key.** With no Groq key, Kaizen shows an "Offline mode" notice and uses simple built-in rules, so the app still runs offline or in a demo. Add a key in the app (key icon or **Add key**) or at build time for AI-picked shortlists.
- **Honest failure.** When the phone cannot reach the service it says so and lets you retry without retyping.

## Core feature: Tool & Cost Recommendation

1. **Describe your project.** Use the chat interface or voice input to explain what you're building — the kind of app, the core features, your constraints (budget, timeline, team size).
2. **Get a tailored tool shortlist.** Kaizen extracts only stated project facts, asks for a project type and at least one constraint (budget, platform, or feature) when either is missing, then returns three to six options with project-specific fit and tradeoffs. Budget comparisons include their provider source and catalogue review date. Recurring estimates are compared with an explicitly monthly budget; total budgets are compared only when even one month of an individual tool or the listed options together proves a break, or when the recurring price is zero. Otherwise project duration is needed. When complete estimates are available, the shortlist shows the cost of using all listed options together and notes that some may be alternatives. Catalogue figures are USD. A budget in another currency still gets fit/break language when no rate is needed (a listed cost of zero, or a zero cap against a strictly positive listed cost or fee); other cross-currency comparisons stay unknown, with no conversion. Variable fees are unknown unless the cap itself settles them (a zero cap is broken by any positive charge). Catalogue amounts are estimates, not live quotes; verify provider pricing before committing to a budget.
3. **Ask follow-up questions.** Not sure why a tool was recommended, or how it stacks up against an alternative for your specific use case? Ask directly inside the flow — Kaizen explains what makes each option particularly suited (or unsuited) to what you're trying to build.
4. **Select and estimate.** Mark the tools you want to move forward with and see the estimate at your expected usage. Figures come from a reviewed price catalogue, not live quotes; review provider pricing before committing to a budget.
5. **Share and go.** Tap **Share this stack** to send the summary to a teammate, a client or your notes.

The goal is simple: walk in with an idea, walk out with a tailored starter stack and a clear next step on costs.

## Running it

```powershell
flutter pub get
flutter test
flutter run
```

Voice input needs microphone permission (Android `RECORD_AUDIO`, iOS microphone and speech recognition). If recognition is unavailable, Kaizen says so and you can type instead.

## Updating prices

All plan prices were checked against each provider's pricing page in December 2026; each tool records its own check date. To update them:

1. Edit `lib/services/tool_price_catalogue.dart` (each tool lists its plans, what they include, and the source URL).
2. Run `dart run tool/export_catalogue.dart` to regenerate `catalogue/tool_prices.json`.
3. Run `flutter test` (a test checks the two match) and push to `main`. Installed apps pick up the new prices on their next launch.

## Local Groq configuration

The chat uses Groq's OpenAI-compatible API. Keep the API key out of source
control and inject it at build time:

```powershell
$env:GROQ_API_KEY = "your-groq-api-key"
flutter run -d <device-id> `
  --dart-define=GROQ_API_KEY=$env:GROQ_API_KEY
```

The default model is `openai/gpt-oss-120b`. Groq retired the Llama 3.x models for free and developer keys on 16 August 2026.
Override it when needed with:

```powershell
$env:GROQ_MODEL = "openai/gpt-oss-20b"
```

The key is embedded in a development mobile build, so this approach is for
local testing only. Production builds should call a backend that keeps the
Groq key server-side.

## Roadmap

Tool selection is the first step — what happens *after* you commit to a stack is next on the list.

---

## Android release signing

`flutter build apk --release` uses a production signing key when all four
signing values are supplied. Never commit a keystore or `android/key.properties`.

For local development, generate and securely back up a key:

```powershell
keytool -genkeypair -v -keystore "$env:USERPROFILE\kaizen-release.keystore" -alias kaizen -keyalg RSA -keysize 2048 -validity 10000
```

Create the ignored `android/key.properties` file:

```properties
storePassword=your-store-password
keyPassword=your-key-password
keyAlias=kaizen
storeFile=C:/Users/your-user/kaizen-release.keystore
```

CI can provide the same values without a file through `KAIZEN_STORE_PASSWORD`,
`KAIZEN_KEY_PASSWORD`, `KAIZEN_KEY_ALIAS`, and `KAIZEN_STORE_FILE` environment
variables. The ordinary debug build remains available on a fresh checkout and
does not require signing configuration:

```powershell
flutter run
flutter build apk --debug
```

The `release` build type fails clearly when production signing is not configured;
it never silently falls back to the debug key. For a local, non-distributable
release-mode inspection build only, explicitly opt in:

```powershell
$env:KAIZEN_ALLOW_DEBUG_RELEASE_SIGNING = "true"
flutter build apk --release
```

That APK is not suitable for distribution or updates to production installs.
Unset the opt-in and configure one of the production signing methods above before
publishing.

Verify a production artifact with Android SDK Build Tools:

```powershell
& "C:\Users\your-user\AppData\Local\Android\Sdk\build-tools\<version>\apksigner.bat" verify --print-certs .\build\app\outputs\flutter-apk\app-release.apk
```

*Kaizen — know your stack, know your cost, before you start.*
