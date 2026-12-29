# RoomSync — Deployment, Operations & Release Checklist

## 1. Production Environment Configuration

### Backend (`backend/.env` — never commit real secrets)
```dotenv
APP_NAME=RoomSync
APP_ENV=production
APP_DEBUG=false
APP_KEY=base64:<generated-with-php-artisan-key:generate>
APP_URL=https://api.yourdomain.com

LOG_CHANNEL=json
LOG_LEVEL=info

DB_CONNECTION=mysql
DB_HOST=127.0.0.1
DB_PORT=3306
DB_DATABASE=roomsync_prod
DB_USERNAME=roomsync_app
DB_PASSWORD=<strong-unique-password>

REDIS_CLIENT=phpredis
REDIS_HOST=127.0.0.1
REDIS_PORT=6379
REDIS_PASSWORD=<strong-redis-password>
CACHE_STORE=redis
QUEUE_CONNECTION=redis
SESSION_DRIVER=redis

SANCTUM_TOKEN_EXPIRATION_MINUTES=43200
SANCTUM_TOKEN_PREFIX=rs_

BROADCAST_CONNECTION=reverb
REVERB_APP_ID=<unique-app-id>
REVERB_APP_KEY=<public-reverb-key>
REVERB_APP_SECRET=<strong-reverb-secret>
REVERB_HOST=ws.yourdomain.com
REVERB_PORT=443
REVERB_SCHEME=https
```

### Mobile Build Defines (no secrets)
```bash
cd mobile
flutter build appbundle --release \
  --dart-define=APP_ENV=production \
  --dart-define=API_BASE_URL=https://api.yourdomain.com/api/v1 \
  --dart-define=REVERB_HOST=ws.yourdomain.com \
  --dart-define=REVERB_PORT=443 \
  --dart-define=REVERB_SCHEME=wss \
  --dart-define=REVERB_APP_KEY=<public-reverb-key>
```

---

## 2. Production Services & Process Supervision
Run these long-lived services under `systemd` or `supervisor` behind a TLS-terminating reverse proxy (Nginx/Caddy):

1. **PHP-FPM + Nginx/Caddy** serving `backend/public` over HTTPS.
2. **Queue worker** (for Reverb broadcasts and scheduled reminder jobs):
   ```bash
   php artisan queue:work redis --sleep=3 --tries=3 --max-time=3600
   ```
3. **Laravel Reverb WebSocket server** (proxied on `/app` over WSS):
   ```bash
   php artisan reverb:start --host=127.0.0.1 --port=8080
   ```
4. **Laravel Scheduler** (cron entry every minute, triggers `bills:send-reminders` daily at 09:00):
   ```cron
   * * * * * cd /srv/roomsync/backend && php artisan schedule:run >> /dev/null 2>&1
   ```

---

## 3. Deploy, Backup & Rollback Procedure

### Pre-deploy Database Backup (MySQL)
```bash
mysqldump --single-transaction --routines --triggers -u roomsync_app -p roomsync_prod \
  | gzip > /var/backups/roomsync/roomsync_$(date +%Y%m%d_%H%M%S).sql.gz
```

### Standard Release Steps
```bash
cd /srv/roomsync/backend
composer install --no-dev --optimize-autoloader --no-interaction
php artisan migrate --force
php artisan config:cache
php artisan route:cache
php artisan event:cache
php artisan queue:restart
```

### Rollback Steps
1. Switch application symlink/release back to the previous verified commit.
2. Rebuild Laravel caches (`config:cache`, `route:cache`, `event:cache`) and run `php artisan queue:restart`.
3. Only run `php artisan migrate:rollback --step=1 --force` if the latest migration is backward-incompatible (and restore from the pre-deploy `mysqldump` snapshot if any destructive schema change occurred).

---

## 4. Go / No-Go Release Checklist

| Category | Check | Status / Evidence |
|---|---|---|
| **Secrets & Env** | `.env` files ignored by Git; `.env.example` contains safe placeholders only; no secrets in Flutter bundle | Verified via `git check-ignore -v backend/.env mobile/.env` and `.env.example` audit |
| **Auth & Tokens** | Sanctum token expiry (`SANCTUM_TOKEN_EXPIRATION_MINUTES`) & `rs_` token prefix configured; login/register/invite-accept throttled (`10/min`); global API rate limit (`120/min`) | Verified in `config/sanctum.php`, `routes/api.php`, `AppServiceProvider.php` |
| **Authorization** | All household resources protected by Laravel Policies + `scopeBindings()`; private Reverb channels verify `Household::hasMember()` | Verified across `HouseholdTest`, `ExpenseTest`, `BalanceAndSettlementTest`, `ChoreTest`, `ShoppingTest`, `BillTest`, `RealtimeBroadcastTest` |
| **Financial Integrity** | All amounts use `BIGINT UNSIGNED` cents; zero floating-point math; split totals validated; zero-sum net balance invariant verified; manual settlements distinct from bank transfers | Verified in `SplitCalculatorTest`, `DebtSimplifierTest`, `MoneyUtils` tests, `EndToEndHouseholdJourneyTest` |
| **Offline & Privacy** | Drift SQLite cache & outbox with `Idempotency-Key` and explicit `conflict` handling; local SQLite cache cleared on logout | Verified in `sync_engine_test.dart`, `sync_status_screen_test.dart`, `DioAuthRepository` |
| **Observability** | Structured JSON logging channel (`LOG_CHANNEL=json`), `X-Request-Id` correlation header, `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY` | Verified in `config/logging.php`, `RequestContextMiddleware`, `EndToEndHouseholdJourneyTest` |
| **Quality Gates** | Pint, Larastan (level 6), PHPUnit, `dart format`, `flutter analyze`, `flutter test`, and `.github/workflows/ci.yml` passing | Verified locally before release |
| **Production Guard** | `DemoDataSeeder` throws if invoked in `production` | Verified in `DemoDataSeeder.php` |
