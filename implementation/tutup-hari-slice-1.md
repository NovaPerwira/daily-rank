# Tutup Hari and navigation v5: slice 1 (2026-11-01)

What was actually built from the design (`blueprint/08`–`10`, `ux/design-v2/`), what differs from it, and what is still missing.
Status: **built and unit/widget-tested; screens rendered to PNG and compared with the design (see Visual check); not run on a device or emulator; not committed.**

## What exists now

| Area | Code | Behaviour |
|---|---|---|
| Closed-day rules | `lib/feature/closeday/close_day_logic.dart` | Week (Mon–Sun) progress against a 5-of-7 goal; total closed days (never decreases); `CloseKind` (`confirmed`, `empty`) |
| Controller | `close_day_controller.dart` | Loads waiting Inbox rows; confirm one or all; closes the day only through an explicit action; pays the existing `daily:<date>:checkin` XP once; all I/O behind `CloseDayPorts` so it is testable with fakes |
| Tutup Hari screen | `close_day_screen.dart` (`/close-day`, full screen) | Waiting rows with Betul / Ubah, "Betul semua", "Tidak ada transaksi hari ini" (only when nothing is waiting and nothing was recorded), already-closed view |
| Celebration | `day_closed_screen.dart` (`/day-closed`) | Total closed days, XP actually paid (or an honest "already claimed"), streak, week strip, rank progress |
| Beranda card | `close_day_card.dart` | Close CTA or "already closed", waiting count, week strip |
| Kind per day | `close_kind_store.dart` | Device-local `{date: kind}` per account |
| Shared confirm | `lib/feature/importer/inbox_commit.dart` | The Inbox's import logic extracted; Inbox screen and Tutup Hari confirm a row the same way |
| Bottom bar | `lib/core/nav/bottom_bar.dart` | Four tabs + Catat: Hari ini, Catatan, Jalur, Capaian; active tab in a pill; contrast raised (`navInactive`) |
| Sub-navigation | `lib/core/ui/subnav.dart` | Catatan: Transaksi · Perlu ditinjau (with count) · Rekening |
| Profil entry | `lib/core/nav/profile_button.dart` | Avatar button at the top right of tab pages (Profil is no longer a tab) |
| Capaian hub | `lib/feature/capaian/capaian_screen.dart` (`/capaian`) | Rank HUD, week card, active missions, tiles to existing features only (no dead ends; a test checks every tile route is registered) |

The old "Catatan hari ini lengkap?" dialog in `QuestCard` now opens Tutup Hari, so a day has one way to be closed.

## Decisions that shaped it

- **Built on what existed.** The app already had check-ins (`JourneyStore.checkIns`), a streak with a monthly shield, the check-in quest XP and the Inbox. Tutup Hari reuses all of them instead of adding a second streak/XP system.
- **Local-first.** Closed days and kinds live on the device (and `checkIns` already syncs through `JourneySync.checkInOp` when signed in). No new Supabase table or migration was added.
- **Manual records count.** Transactions recorded by hand never pass through the Inbox, so a day with records can close as `confirmed` even when the Inbox is empty; "nothing to record" is refused when something was recorded or is waiting.

## Differences from the design

| Design | Built |
|---|---|
| +25 XP with combo, Peti Harian, level ring, Cerita Uangku, Liga, Teman streak, share cards | **Not built.** Only the existing check-in XP (+10) is paid; rank progress uses the existing rank ladder |
| Cek saldo 10 detik (balance close) | **Not built** (`CloseKind.balance` is not defined yet) |
| Streak weekly 5/7 with auto freezes and a recovery flow | Weekly 5/7 progress is shown; the streak itself is still the existing daily streak with one shield per month; no recovery screen |
| Jalur: Peta, Tujuan, Anggaran, Utang, Kekayaan | The existing Goals page under the label "Jalur"; no map |
| Catatan header with sub-navigation on Transaksi, Perlu ditinjau, Rekening | Built; Rekening and Inbox pages show the same header, accounts tests unchanged |
| Notification capture items in Tutup Hari | Only Inbox rows (imports) appear; capture ledger rows are a separate store and are not yet listed |
| Reminder at the chosen time | Not changed; existing reminder settings apply |

## Visual check (added after the first review said "belum mirip")

The first version was built from existing components without ever being rendered, and it did not look like the design. A render tool now exists: `RENDER=1 flutter test test/visual_qa/render_screens_test.dart` writes PNGs (real Poppins and icon fonts, both themes) to `build/visual_qa/`; copies of the latest are in `ux/design-v2/flutter-render/`. Comparing them with the FigCraft frames led to:

- card shadows: the app's old lavender 30 px shadow replaced by the design's two neutral layers (`softShadow()` in `lib/core/ui/shapes.dart`, app-wide);
- Beranda top rebuilt after the design: avatar in a rank-progress ring, greeting with the rank, streak pill, blue Tutup Hari hero (flame badge, button, rank XP bar), separate "Minggu ini" card, and a quiet white Saldo card (the old blue Saldo hero and rank HUD moved out of the way);
- Tutup Hari: round back button, smaller Ubah/Betul, confirmed rows stay as cards with a green check, "Betul semua (n tersisa)" with a check icon, outlined "Tidak ada transaksi lain".

Rendered and compared: Tutup Hari, Hari tertutup and the Beranda top, light and dark. **Not rendered or compared:** the full Beranda with real data, Catatan, Jalur and Capaian pages, the sub-navigation in place, and the glass effect of the bar (the bar is solid, not translucent).

Still different from the design on purpose or by omission: the lower Beranda sections (Misi hari ini, Peti Mingguan, Liga, Jalur Kebebasan as designed) are the app's existing cards; Hari tertutup lacks the XP breakdown, mission list and chest; icons are Material/Cupertino, not the Lucide set of the design; the bar has no blur.

## Verified

`flutter test`: 302 passed, 7 failed. The 7 are the `test/accounts/accounts_screen_test.dart` failures that already existed before this work (255 passed at the baseline; 47 new tests pass). The bar passes the tap-target and labelled-target guidelines.
`flutter analyze lib`: no errors; the remaining hints are the project's existing ones (route builders use `__`, as before).

## Not verified

A physical device or emulator, real Supabase, the visual result in both themes, and the sync of closed days across devices.

## Next slices (suggested order)

1. Cek saldo 10 detik and `CloseKind.balance`.
2. List notification-capture rows in Tutup Hari; reminder at the chosen time.
3. Streak recovery and automatic freezes; weekly streak.
4. Peti and level rewards, only after the daily loop is measured.
5. Onboarding v4 (alasan masuk) and the share features (cards, invite, Cerita Uangku), after review of the privacy and legal points in `blueprint/10` §9.

## Slice 2 (2026-11-02): Cek saldo, Peti Harian, Mode tenang

| Design | Code | Notes |
|---|---|---|
| V3-07 Cek saldo 10 detik | `closeday/balance_check.dart`, `balance_check_screen.dart` (`/balance-check`) | Compares the **total** balance the user types with the books (last reading + recorded income and spending since). Result is labelled Perkiraan; no transaction is created. First check only stores a baseline. Closes the day as `CloseKind.balance` (+5 XP once a day) and only when no Inbox row waits. Entry: link at the bottom of Tutup Hari. **Not per account**: transactions are not linked to accounts yet (C-07), so the design's GoPay/BCA/Tunai tabs and the "Tandai sebagai Tunai" action are not built |
| Q-01 Peti Harian | `closeday/daily_chest.dart`, `chest_screen.dart` (`/daily-chest`) | Three missions (Tutup Hari, Cek saldo, Antrean bersih), reward fixed and shown before opening: +50 XP, paid once per day through `JourneyStore.claim`. The design's streak freeze and cosmetic frame are **not built** (no inventory exists and the streak code would not use a freeze) |
| Mode tenang | `closeday/calm_mode.dart`, Capaian | Switch on Capaian. Hides rank hero, chest row, and game tiles there. Other screens (Beranda cards, leaderboard route, XP toast) still show game elements |

Not built because of a conflict with existing decisions: **Q-04 Naik level** (a second level ladder with 300+25(L-1) XP; `journey.dart` says levels are the rank ladder, never a second one). Rank-up already has its own sheet.
Note: `lib/feature/journey/freedom_map.dart` already draws the six-stage Jalur map, so the "no map" row above is out of date.

Still missing (need a backend or product decisions): Liga mingguan (Q-03), Teman streak (Q-05), Bagikan kartu / Ajak teman / Cerita (W-01..W-03), Komunitas, Template, Tanya jawab (W-04..W-07), the six "Alasan masuk" onboarding screens (R-01..R-06), Mode tenang on Beranda, Rekonsiliasi (S-17), widgets and reminders (V3-11/12).
Tests: `test/closeday/balance_and_chest_test.dart`; full suite 324 passed, 18 skipped.
