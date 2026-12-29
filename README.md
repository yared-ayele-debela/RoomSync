<p align="center">
  <img src="mobile/assets/images/roomsync_logo.png" alt="RoomSync logo" width="96" height="96" />
</p>

<h1 align="center">RoomSync</h1>

<p align="center">
  <strong>Shared home, clear balances.</strong>
</p>

<p align="center">
  A production-grade shared-household mobile application for roommates and families to manage shared expenses, splits, net balances, manual settlements, recurring chores, shared shopping lists, recurring bills, due-date reminders, real-time updates, and offline synchronization.
</p>

---

## Core Features

- **Households & Roles:** Create households, manage Owner/Member roles, and invite roommates with single-use hashed invitation tokens.
- **Shared Expenses & Splits:** Record expenses in integer minor units (cents) with equal, custom, and basis-point percentage splits.
- **Balances & Settlements:** Automatic net-balance calculation, deterministic suggested settlements (clearly marked unconfirmed; RoomSync does not move money or process bank transfers), and confirmed manual settlement history.
- **Chores & Activity Feed:** Assign chores, track due dates and recurrence (daily, weekly, biweekly, monthly), and view household activity.
- **Shopping Lists & Recurring Bills:** Shared shopping lists and recurring bills with `Due soon`, `Overdue`, `Upcoming`, and `Paid` status badges plus daily scheduled reminders.
- **Real-Time & Offline Sync:** Private household Laravel Reverb WebSocket notifications with REST refetches, Drift (SQLite) offline cache, idempotent outbox queue, and explicit conflict handling.
- **Settings & Indigo Home Theme:** Material 3 Light, Dark, and System theme modes with persisted preferences, profile updates, and password management.

---

## App Screenshots

<table align="center">
  <tr>
    <td align="center">
      <img src="docs/screenshots/login.jpg" alt="RoomSync Sign In screen" width="185" /><br />
      <strong>Sign In</strong>
    </td>
    <td align="center">
      <img src="docs/screenshots/households.jpg" alt="Households list screen" width="185" /><br />
      <strong>Households</strong>
    </td>
    <td align="center">
      <img src="docs/screenshots/household-overview.jpg" alt="Household overview screen" width="185" /><br />
      <strong>Overview</strong>
    </td>
    <td align="center">
      <img src="docs/screenshots/expenses.jpg" alt="Shared expenses screen" width="185" /><br />
      <strong>Expenses</strong>
    </td>
  </tr>
</table>

<table align="center">
  <tr>
    <td align="center">
      <img src="docs/screenshots/balances-settlements.jpg" alt="Balances and settlements screen" width="160" /><br />
      <strong>Balances</strong>
    </td>
    <td align="center">
      <img src="docs/screenshots/record-settlement.jpg" alt="Record manual settlement dialog" width="160" /><br />
      <strong>Settlement</strong>
    </td>
    <td align="center">
      <img src="docs/screenshots/chores.jpg" alt="Chores screen" width="160" /><br />
      <strong>Chores</strong>
    </td>
    <td align="center">
      <img src="docs/screenshots/bills.jpg" alt="Bills and reminders screen" width="160" /><br />
      <strong>Bills</strong>
    </td>
    <td align="center">
      <img src="docs/screenshots/settings.jpg" alt="Settings screen" width="160" /><br />
      <strong>Settings</strong>
    </td>
  </tr>
</table>

---

## Architecture & Repository Layout

```text
RoomSync/
├── backend/              # Laravel 13 REST API (modular monolith, /api/v1, Reverb, Scheduler)
├── mobile/               # Flutter 3.35 app (feature-first Clean Architecture, Riverpod, Drift)
├── docs/
│   ├── ARCHITECTURE.md   # System design, financial invariants, realtime & offline sync, API map
│   ├── DEPLOYMENT.md     # Production env, process supervision, backup/rollback, Go/No-Go checklist
│   └── screenshots/      # Curated mobile UI screenshots used in this README
├── .github/workflows/    # CI checks (Laravel + MySQL 8 + Redis, Flutter)
├── AGENTS.md             # Repository engineering rules
└── PROJECT_STATUS.md     # Completed milestones, decisions, and verification log
```

- **Backend stack:** Laravel 13, Sanctum, Laravel Reverb, MySQL 8 / XAMPP MariaDB (local service, no Docker Compose), Redis 7 (local service), Pint, Larastan (level 6), PHPUnit.
- **Mobile stack:** Flutter 3.35 / Dart 3.9, Riverpod 3, GoRouter, Dio, Drift (SQLite), `flutter_secure_storage`, `connectivity_plus`, `web_socket_channel`, `uuid`.

---

## Local Development Setup (No Docker Compose)

### Prerequisites
- PHP 8.4+ (`pdo_mysql`, `redis`, `mbstring`, `xml`, `curl`, `bcmath`, `intl`) & Composer 2
- MySQL 8.0+ or XAMPP MariaDB running locally
- Redis 7+ running locally on `127.0.0.1:6379`
- Flutter 3.35+ & Dart 3.9+

### 1. Create Local MySQL Databases & User
Run once as a MySQL admin (e.g. `sudo mysql`, or `/opt/lampp/bin/mysql -u root --socket=/opt/lampp/var/mysql/mysql.sock` when using XAMPP on Linux):

```sql
CREATE DATABASE IF NOT EXISTS roomsync CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE DATABASE IF NOT EXISTS roomsync_test CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

CREATE USER IF NOT EXISTS 'roomsync'@'127.0.0.1' IDENTIFIED BY 'change_me_locally';
GRANT ALL PRIVILEGES ON roomsync.* TO 'roomsync'@'127.0.0.1';
GRANT ALL PRIVILEGES ON roomsync_test.* TO 'roomsync'@'127.0.0.1';
FLUSH PRIVILEGES;
```

> **XAMPP note:** If system MySQL is also listening on `127.0.0.1:3306`, set `DB_SOCKET=/opt/lampp/var/mysql/mysql.sock` in `backend/.env` so Laravel connects directly to XAMPP's MariaDB/MySQL instance.

Verify Redis is running:
```bash
redis-cli ping
# Expected: PONG
```

### 2. Backend Setup (`backend/`)
```bash
cd backend
composer install
cp .env.example .env
php artisan key:generate
```

Configure `DB_USERNAME`, `DB_PASSWORD` (and optional `DB_SOCKET` / `REVERB_APP_SECRET`) in `backend/.env` (never commit `.env`), then migrate and run:
```bash
php artisan migrate
# Optional local demo data (3 roommates, household, expenses, settlement, chores, shopping, bills):
php artisan db:seed --class=DemoDataSeeder

php artisan serve --host=127.0.0.1 --port=8000
# Optional realtime WebSockets & queue worker in separate terminals:
php artisan reverb:start --host=127.0.0.1 --port=8080
php artisan queue:work
```

Demo accounts seeded by `DemoDataSeeder` (local dev only; blocked in `production`):
- `alice@roomsync.local`, `bob@roomsync.local`, `carol@roomsync.local` — password: `Password123!`

Backend quality checks:
```bash
cd backend
./vendor/bin/pint --test
./vendor/bin/phpstan analyse --memory-limit=512M
php artisan test
```

### 3. Mobile Setup (`mobile/`)
```bash
cd mobile
flutter pub get
```

Run against the local API (use `10.0.2.2` on Android emulator; `127.0.0.1` on iOS simulator):
```bash
cp .env.example .env
flutter run --dart-define-from-file=.env
```

Mobile quality checks:
```bash
cd mobile
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
```

---

## Documentation
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) — Architecture, security model, financial invariants, realtime & offline sync, API reference.
- [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md) — Production config, supervision, backup/rollback, and Go/No-Go release checklist.
- [PROJECT_STATUS.md](PROJECT_STATUS.md) — Live milestone & verification log.
- [AGENTS.md](AGENTS.md) — Repository engineering rules and scope guard.
