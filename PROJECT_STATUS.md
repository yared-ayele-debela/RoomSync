# RoomSync — Project Status

## Current state
- Current phase: Phase 8 — Release
- Status: Complete (MVP release-ready across all 8 phases)
- Last updated: 2026-12-29

## Milestones
- [x] Phase 1 — Foundation
- [x] Phase 2 — Household and members
- [x] Phase 3 — Expenses and splits
- [x] Phase 4 — Balances and settlements
- [x] Phase 5 — Chores
- [x] Phase 6 — Shopping and bills
- [x] Phase 7 — Real-time and offline
- [x] Phase 8 — Release

## Architecture decisions
- Mobile: Flutter 3.35.7 / Dart 3.9.2, Riverpod 3 (`Notifier` / `AsyncNotifier`), GoRouter, Dio, `flutter_secure_storage`, Drift (`AppDatabase` SQLite cache & pending-operations outbox), `connectivity_plus`, `web_socket_channel`, `uuid`, `freezed` / `json_serializable`.
- Backend: Laravel 13.49 REST API, Sanctum 4.5 (`SANCTUM_TOKEN_EXPIRATION_MINUTES`, `rs_` token prefix), Laravel Reverb 1.15, MySQL/MariaDB (local XAMPP `10.4.32-MariaDB` via `/opt/lampp/var/mysql/mysql.sock` — no Docker Compose; MySQL 8 in CI), Redis 7.0 (local service via `phpredis`).
- Architecture: Laravel modular monolith (`backend/`) + Flutter feature-first Clean Architecture (`mobile/`).
- Security & observability: `RequestContextMiddleware` (`X-Request-Id`, `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Log::shareContext`), global `throttle:api` (120/min) + auth/invite `throttle:10,1`, structured `json` log channel, Laravel Policies + `scopeBindings()`, and Flutter logout SQLite cache clearing (`clearAllCache()`).
- Financial integrity: `BIGINT UNSIGNED` cents everywhere; basis-points percentage splits + Largest Remainder Method; SQL-aggregated net balances + deterministic `DebtSimplifier`; manual settlements strictly separated from suggested settlements and bank transfers.
- Realtime & offline: Private household Reverb channels (`POST /api/v1/broadcasting/auth`), after-commit minimal `HouseholdUpdated` broadcasts, REST API refetch on event & reconnect, Drift read cache + FIFO idempotent outbox with explicit `conflict` handling.

## Completed work
- **Phase 1 — Foundation:** Repo init, Laravel 13 + Sanctum + Pint + Larastan, Flutter 3.35 Clean Architecture scaffold, CI workflow, local setup docs.
- **Phase 2 — Household and members:** Auth + households + memberships + roles + hashed single-use invitations on Laravel and Flutter with full tests.
- **Phase 3 — Expenses and splits:** Integer-cent expenses with equal/custom/percentage splits, idempotency, transactions, and Flutter UI + tests.
- **Phase 4 — Balances and settlements:** Net balance calculation, deterministic debt simplification, manual settlements, and Flutter UI + tests.
- **Phase 5 — Chores:** Chore creation, assignment, due dates, recurring completion, household activity feed, and Flutter UI + tests.
- **Phase 6 — Shopping and bills:** Shared shopping lists/items, recurring bills, daily scheduled due-date reminders, and Flutter UI + tests.
- **Phase 7 — Real-time and offline:** Laravel Reverb private household channels, after-commit minimal events, Flutter `ReverbChannelClient`, Drift cache & outbox `SyncEngine`, and `SyncStatusScreen`.
- **Phase 8 — Release:**
  - Hardened Sanctum token expiration & `rs_` prefix, added `RequestContextMiddleware` (`X-Request-Id`, security headers), global `api` rate limiter, `json` structured logging channel, and Flutter logout SQLite cache clearing.
  - Added production-guarded `DemoDataSeeder` and `EndToEndHouseholdJourneyTest` (full lifecycle E2E test + seeder zero-sum verification).
  - Wrote `docs/ARCHITECTURE.md`, `docs/DEPLOYMENT.md` (with Go/No-Go release checklist), and finalized `README.md`.
- **UI Theme Refresh ("Indigo Home"):** Updated Flutter Material 3 seed to `#4F5BA6`, added `AppStatusColors` `ThemeExtension` (light/dark success & warning tokens), configured selected chips (`secondaryContainer`) and `>= 48x48` button targets, refreshed `HouseholdDetailScreen` (tagline, `primaryContainer` radius-16 balance card, 3-column outlined-icon nav grid with radius 12, full-width `"Add expense"` CTA), and updated status colours across balances, bills, sync, expenses, and chores without changing business logic, API calls, state management, routing, or sync.
- **Settings (Theme Mode, Profile & Password):** Added authenticated Laravel endpoints `PATCH /api/v1/auth/profile` and `PATCH /api/v1/auth/password` (throttled `10/min`, verifies current password, revokes other Sanctum tokens while keeping current session active), persisted Flutter `ThemeModeController` (`System` / `Light` / `Dark`), and `SettingsScreen` reachable from both Households and Household Detail app bars.
- **App Logo & Platform Icons:** Bundled `mobile/assets/images/roomsync_logo.png`, generated all Android, iOS, Web (favicon + PWA + `#4F5BA6` manifest), macOS, and Windows app icons, and added `AppLogo` to Splash, Login, Register, and Households screens.

## Verification
- Migrations:
  - `cd backend && php artisan migrate` — Passed (all 15 migrations on XAMPP `roomsync`)
- Tests run:
  - `cd backend && php artisan test` — Passed (54 tests, 423 assertions on XAMPP `roomsync_test`)
  - `cd mobile && flutter test --timeout=30s` — Passed (30 tests)
- Static analysis:
  - `cd backend && ./vendor/bin/phpstan analyse --memory-limit=512M` — Passed (0 errors, level 6)
  - `cd mobile && flutter analyze` — Passed (No issues found)
- Formatting:
  - `cd backend && ./vendor/bin/pint --test` — Passed
  - `cd mobile && dart format --output=none --set-exit-if-changed .` — Passed (79 files, 0 changed)
- Secrets hygiene:
  - `git check-ignore -v backend/.env mobile/.env` — Verified both ignored.

## Known issues and risks
- Local machine runs both Ubuntu system MySQL (on TCP `127.0.0.1:3306`) and XAMPP MariaDB (on `/opt/lampp/var/mysql/mysql.sock`); `backend/.env` uses `DB_SOCKET` so Laravel reliably connects to XAMPP.
- Flutter `drift` is pinned to `>=2.28.0 <2.30.0` (`json_annotation ^4.9.0`) to stay compatible with Dart 3.9.2 / Flutter 3.35.7.

## Next task
- Ready for your final manual walkthrough, Git commit, and release deployment!
