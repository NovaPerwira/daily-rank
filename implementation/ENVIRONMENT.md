# Environment, secrets and local tooling

Status: **Phase 6 / M0 DRAFT**. Facts below were read from `.env.example`, `lib/core/services/prefs.dart` and
`supabase/functions/**` on 2026-10-23. Nothing here was verified against a deployed project.

## 1. Client configuration (`.env`, bundled into the app as an asset)

`.env` is git-ignored; copy `.env.example` and fill it in. Everything in it ships inside the app, so **it must contain
public identifiers only**. A value that would be harmful if a user extracted it from the APK does not belong here.

| Key | Used by | Public? | Notes |
|---|---|---|---|
| `SUPABASE_URL` | app | yes | Project URL |
| `SUPABASE_ANON_KEY` | app | yes (designed to be public) | Safe only because RLS is the boundary; never use the service-role key here |
| `REOWN_PROJECT_ID` | app | yes | Wallet-connect project id |
| `WEB3_APP_URL` | app | yes | |
| `MEMBERSHIP_PRODUCT_ID`, `MEMBERSHIP_MONTHLY_BASE_PLAN`, `MEMBERSHIP_YEARLY_BASE_PLAN` | app | yes | Play Billing product ids |
| `AI_PROVIDER`, `OPENROUTER_MODEL` | app | yes | Selection only |
| `GEMINI_API_KEY`, `OPENROUTER_API_KEY` | app, **debug builds only** | **no** | The app ignores them in release builds (`kReleaseMode`) and uses the `ai-proxy` Edge Function instead. Do not put a real key here for anything you share |

Note: the example file contains a JWT-shaped `SUPABASE_ANON_KEY` placeholder. It differs from the local project's key, but
replace it with an obvious placeholder (`YOUR_ANON_KEY_HERE`) to avoid confusion.

## 2. Server secrets (Supabase Edge Function secrets; never in the repository or the app)

| Secret | Function | Purpose |
|---|---|---|
| `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY` | all | Provided by the platform to functions; service role is used only for cross-user system work (quota counters, scheduled jobs) |
| `GEMINI_API_KEY`, `OPENROUTER_API_KEY`, `AI_PROVIDER`, `OPENROUTER_MODEL`, `AI_FREE_DAILY_LIMIT`, `AI_PENDAMPING_DAILY_LIMIT`, `MAX_TOKENS`, `MAX_TOKEN_CHARS` | `ai-proxy` | AI provider keys and limits |
| `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON`, `PLAY_PACKAGE_NAME`, `MEMBERSHIP_*` | `membership` | Google Play validation |
| `ETHERSCAN_API_KEY`, `COINGECKO_API_KEY`, `WEB3_SYNC_CRON_SECRET` | `web3-sync` | Chain data and cron authentication |

Rules: rotate any secret that has ever been pasted into a chat, ticket or commit; never log secret values; scheduled jobs
authenticate with their own secret, not a user token.

## 3. Local tooling used by the checks

| Tool | Version seen | Needed for |
|---|---|---|
| Flutter / Dart | 3.47.2 / 3.13.2 | app, Dart tests |
| JDK | 21 (CI uses 17) | Gradle |
| Android SDK + Gradle wrapper | AGP 9.0.1, Kotlin 2.2.20, Gradle 9.1.0, compile/target 36, min 24 | Android build and JVM tests |
| Node | 26 locally (CI uses 22) | SQL tests |
| `@electric-sql/pglite` | 0.3.0 | disposable in-memory Postgres for migration/RLS tests (`supabase/tests`) |
| Docker | installed, daemon was not running | optional; not required by the checks |
| Supabase CLI | not installed | needed later to apply migrations to a real project |

## 4. Run everything

```bash
bash tools/check_all.sh            # format, analyze, Flutter tests, Android JVM tests, database tests
SKIP_GRADLE=1 bash tools/check_all.sh   # skip the slow Android step
```
It prints PASS/FAIL per check and exits non-zero on any failure. CI (`.github/workflows/ci.yml`) mirrors it; the workflow has
**not been executed on GitHub yet**.

Never point the database tests, or any experiment, at the project in `.env`. The harness creates an in-memory database and
replaces `auth`/`storage` with minimal stand-ins.
