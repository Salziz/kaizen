# Kaizen

Pick the right tools for your next build — before you write a line of code.

## What it does

Starting a new project usually means guessing your way through a stack: which framework, which backend, which services, and what it's all going to cost before you've shipped anything. Kaizen turns that guesswork into a short conversation.

Describe your app — by typing or by voice — and Kaizen recommends the tools best suited to build it, at the lowest realistic cost, with a clear breakdown of why each one made the list.

[![Kaizen demo: describe an app, tick tools, see the total, the diagram and the subscriptions tab](docs/demo/kaizen-demo-poster.jpg)](docs/demo/kaizen-demo.mp4)

**[Watch the 60-second demo](docs/demo/kaizen-demo.mp4)**, recorded on a Galaxy A17 with a live Groq key: one prompt, an AI-picked shortlist, a $3.30/month estimate, the stack diagram and the Subscriptions tab.

| Projects | Shortlist | Estimate | Stack diagram | Subscriptions |
| --- | --- | --- | --- | --- |
| ![Projects](docs/screenshots/projects.png) | ![Shortlist](docs/screenshots/shortlist.png) | ![Estimate](docs/screenshots/estimate.png) | ![Stack diagram](docs/screenshots/diagram.png) | ![Subscriptions](docs/screenshots/subscriptions.png) |

The projects and subscriptions shown are sample data. These screenshots were taken in offline mode (no Groq key).

## Features

- **Voice or text input.** Tap the mic and describe your project. The words appear in the composer so you can correct them before sending. Uses the platform's speech recogniser (Android, iOS, and Chrome on the web).
- **AI-picked shortlist.** With a Groq key, the AI reads your prompt and picks three to six tools from a catalogue of 37 (databases, auth, hosting, mobile builds, payments including Paystack, email, analytics, search, maps, AI and more), explaining why each fits your project and its main downside. It can only pick tools in the catalogue, and Kaizen adds the prices itself, so the AI never makes up a number. If its answer doesn't check out, Kaizen falls back to its built-in rules, and a label under the shortlist always says whether the AI or the rules picked it.
- **Upfront cost estimate.** Mark the tools you want and move along a fixed usage ladder (1k, 10k, 100k requests a month). Each tool's price comes from its real plans, so moving up the ladder switches, for example, Supabase from Free to Pro ($25). Unknown prices read "Unknown" and never become a made-up total.
- **Per-sale fees worked out.** For payment tools like Stripe (2.9% + $0.30 per sale), enter your expected sales a month and average sale, and Kaizen calculates the fee exactly.
- **Live AI model prices.** For AI projects Kaizen suggests OpenRouter and lets you pick from its live model list (read from OpenRouter's free public API, no key needed). The cost is worked out per token, assuming about 1,000 input and 300 output tokens per request. If the list can't be loaded, the cost stays "Unknown" rather than showing old numbers.
- **Prices you can update without a release.** The price catalogue is hosted in this repo at [`catalogue/tool_prices.json`](catalogue/tool_prices.json). The app downloads it at launch, caches it for offline use, and falls back to the copy built into the app.
- **Stack diagram.** Tap **See diagram** to see your app with each chosen tool branching off it, grouped into hosting, AI, data, users and payments, messaging and monitoring, with each tool's plan and monthly cost and the total. **Export** shares it as [Mermaid](https://mermaid.js.org) text, which GitHub, Notion and most diagram tools draw for free.
- **Subscription tracking.** Tap **Track tools** and they move to the **Subscriptions** tab, which shows what you spend a month across all projects, plans renewing in the next two weeks, free plans you are close to outgrowing (enter your usage and the limit), and any tool whose price changed in the hosted catalogue since you started tracking it. Everything stays on the phone.
- **Shareable stack summary.** One tap sends a plain-text summary of the chosen stack, costs, usage assumption and price-check dates to any app through the share sheet.
- **Projects.** Each project keeps its own conversation, recommended tools and status.
- **Works without a key.** With no Groq key, Kaizen shows an "Offline mode" notice and uses simple built-in rules, so the app still runs offline or in a demo. Add a key in the app (key icon or **Add key**) or at build time for AI-picked shortlists.
- **Honest failure.** When the phone cannot reach the service it says so and lets you retry without retyping.

## Core feature: Tool & Cost Recommendation

1. **Describe your project.** Use the chat interface or voice input to explain what you're building — the kind of app, the core features, your constraints (budget, timeline, team size).
2. **Get a tailored tool shortlist.** Kaizen uses only the facts you stated, asks for a project type and one constraint (budget, platform or a feature) if either is missing, and returns three to six tools with why each fits and its main downside. Each tool says whether it fits your budget. The detailed rules are in [docs/budget-rules.md](docs/budget-rules.md).
3. **Refine it.** Add more detail in the chat (another feature, a different budget) and Kaizen rebuilds the shortlist from everything you've said so far.
4. **Select and estimate.** Mark the tools you want to move forward with and see the estimate at your expected usage. Figures come from a reviewed price catalogue, not live quotes; review provider pricing before committing to a budget.
5. **See it, share it, track it.** See the stack as a diagram, share the summary, and track the tools so Kaizen watches their cost after you start building.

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

- **Real follow-up answers.** Ask "why Supabase over Firebase?" and get an explanation instead of a new shortlist.
- **Shared key.** A small server holds the Groq key so nobody needs their own.
- **Renewal reminders.** Phone notifications a few days before a plan renews.
- **Prices in naira** using a live exchange rate.

Fonts: [Space Grotesk](https://github.com/floriankarsten/space-grotesk) and [Inter](https://github.com/rsms/inter), both under the SIL Open Font License (see `assets/fonts/`).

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
