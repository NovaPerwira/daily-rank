> **STALE (2026-10-23).** This verification record describes an earlier code layout (`lib/features/...`) and tests (`test/risk_profile_test.dart`, `test/finance_database_test.mjs`, ...) that are not in the repository any more, so its results cannot be reproduced and must not be cited as current. Current verified results: `implementation/FEATURE_STATUS.md`; reproduce with `bash tools/check_all.sh`.

# Finance P0 — implementation and local verification

Scope: continue the existing dirty worktree; do not reset, clean, commit, deploy SQL, or add subscriptions/investment recommendations. Approval is `finance-product-blueprint.md`, not the later scoring/paywall proposal. This is a verified local increment, **not full P0/release acceptance**.

## Changes in this increment

- `lib/features/onboarding/assessment.dart`: replace numerical investment scores, conservative/aggressive classification and locked risk potential with deterministic educational tracks, explicit insufficient/preliminary status, separate comfort/style/tempo, stabilization priority, explainable reasons. Add pain-point, self-reported literacy and reminder-preference questions; investment prompts are educational rather than buy-more prompts.
- `lib/features/onboarding/onboarding_page.dart`: conditionally skip investment questions for other goals, use branch-aware step count/progress, remove welcome claims of measuring investment risk.
- `lib/features/onboarding/assessment_result_page.dart`: remove financial-capacity/risk score bars and investment unlock CTA; explain tempo, track and reasons; explicit delete-draft action.
- `lib/features/onboarding/flow_guard.dart`, `lib/core/router/app_router.dart`: setup checkpoint for new finance-onboarding accounts; recovery/setup paths do not loop; legacy accounts remain neutral. Backend failure directs new accounts to the setup retry surface rather than assuming completion.
- `lib/features/finance/finance_page.dart`: repair the failing setup integration by creating the account-scoped `finance-primary` transaction wallet after successful plan persistence; verify the local wallet result and reject account changes.
- `lib/features/finance/personal_plan_card.dart`: dashboard explains insufficient data and prioritization, without a risk classification.
- `lib/features/quests/pages/quests_page.dart`: use the existing server-validated learning/review activities, not legacy client XP, random multipliers or AI-generated quests.
- `lib/features/auth/pages/login_page.dart`, `lib/features/auth/pages/register_page.dart`: apply nine analyzer-reported braces fixes only.
- `android/build.gradle.kts`, `android/coinbase-consumer-rules.pro`: project-owned fallback for the consumer ProGuard file absent from the published Coinbase plugin archive. No global Pub-cache edits, dependency-validation bypass or global shrinking disablement.
- Tests: modified `test/risk_profile_test.dart`, `test/onboarding_widget_test.dart`, `test/personal_plan_card_test.dart`, `test/auth_flow_test.dart`; added `test/quests_page_test.dart`. The existing failing `test/finance_page_test.dart` now passes unchanged.

## Executed verification

Flutter binary: `C:/Users/novap/develop/flutter/bin/flutter`.

| Command | Actual final result | Saved output |
| --- | --- | --- |
| `flutter test` | exit 0, 47 tests passed | `build/verification/flutter-test.log` |
| `flutter analyze` | exit 0, No issues found | `build/verification/flutter-analyze.log` |
| `node test/finance_database_test.mjs` | exit 0, plan persistence/conflict, ownership RLS, forbidden direct writes, knowledge checks, review deduplication, server-only XP checks passed | `build/verification/finance-database.log` |
| `flutter build apk --debug` | exit 0, APK built | `build/verification/flutter-build-apk.log` |
| `git diff --check` | exit 0; existing Windows line-ending warnings only | terminal output |

Artifact: `build/app/outputs/flutter-apk/app-debug.apk`.

Observed RED→GREEN behavior: missing setup wallet; unknown risk classification and stabilization rules; score/unlock result presentation; non-investment branching; deterministic quests; dashboard explanation; approved question inventory; new-account setup guard; explicit draft deletion. Existing tests that demanded aggressive risk classifications were replaced because they contradicted the approved blueprint, not weakened to accept a failing implementation.

The first APK build failed on `coinbase_wallet_sdk:mergeDebugConsumerProguardFiles` because its declared `consumer-rules.pro` did not exist. The project-local fallback repaired that exact failure. Final build still warns about future Kotlin/Flutter plugin migration; debug build success does not validate minified release builds.

## Backend requirements — not applied remotely

Existing additive migration: `supabase/migrations/202610060001_finance_p0.sql`.

Requires the existing Supabase `auth.users`, `auth.uid()` and `public.user_stats(user_id, financial_xp)` schema. Creates `finance_plans`, `finance_reward_events`, `finance_reward_rules`, owner-select policies, `save_finance_plan`, `complete_finance_activity`, and the financial-XP protection trigger. Existing financial XP/history is preserved. Client access depends on this migration; failures are not replaced by demo money.

The SQL test executes this migration in PGlite with real PostgreSQL role/RLS checks and a minimal test auth schema. It is **not** a live Supabase Auth/PostgREST test or a two-device concurrency proof. The current test script imports PGlite from a machine-specific scratch tooling directory; that dependency must be installed/configured on another machine before reproducing it. Staging migration/rollback review, production authorization and actual deployment remain required.

## Explicit remaining scope / release blockers

- Live signup with confirmation on/off, email callbacks on real Android/iOS devices, password recovery, expired sessions, remote retry/draft merge and verification on another device remain unverified. No production backend writes were made.
- Assessment is closer to the blueprint but not an exact finished questionnaire: optional investment-interest branch after literacy is not implemented, the retained priority question is extra, and collected pain-point/literacy/reminder preferences are not all applied to mission ordering/reminder setup. Rule/profile version reconciliation with previously saved v2 profiles still needs migration review.
- Wallet integration is device-local. Unknown opening balance remains explicit in the finance plan/setup/Home card, but the legacy WalletPocket model still uses numeric zero internally; transaction-wallet views need full unknown-state propagation and cross-device wallet restoration. Setup does not provide a full multi-step checkpoint wizard.
- Full transaction transfer/refund/edit/delete reconciliation, source-linked goal allocations and undo, multiple goals, goal feasibility guidance, actual-budget spending UI, and timezone-aware budget/report periods are not finished by this increment.
- Learning/quest P0 uses three deterministic lessons plus daily/weekly reviews and a server-owned deduplicated ledger. It does not yet have personalized lesson ordering, full quest assignments/evidence, streak pauses, reward reversal events or all milestone rewards. Legacy XP write paths outside the new flow still need a complete audit. History-load failure can still leave the learning XP display at its initial zero; do not interpret that as verified no activity.
- Full account-cache race isolation, privacy export/account deletion, notification opt-in device behavior, accessibility/text-scale/small-screen matrix, offline handling, feature flags, migration rollback and release APK/iOS verification remain open.
- No premium/paywall, investment allocation, public competition, gacha, bank transaction execution or investment product recommendation was added.
