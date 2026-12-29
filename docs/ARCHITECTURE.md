# RoomSync — System Architecture

## 1. High-Level Overview
RoomSync is a monorepo with two decoupled applications communicating over a versioned REST API (`/api/v1`) and private Laravel Reverb WebSocket channels:

- **`backend/` — Laravel 13 Modular Monolith**
  - REST API with Sanctum personal access tokens (`rs_` prefix, configurable expiration).
  - Relational storage in MySQL 8 / MariaDB (InnoDB, `utf8mb4_unicode_ci`, strict SQL mode).
  - Redis 7 for cache, rate limiting, and background queues.
  - Laravel Reverb for private household WebSocket notifications.
  - Laravel Scheduler for daily bill due-date reminders (`bills:send-reminders`).
- **`mobile/` — Flutter 3.35 Feature-First Clean Architecture**
  - State & DI: Riverpod 3 (`Notifier` / `AsyncNotifier` / `FutureProvider`).
  - Navigation: Auth-guarded `GoRouter`.
  - Networking: `Dio` with Bearer-token `AuthInterceptor`, `Idempotency-Key` headers, and unified `ApiException` mapping.
  - Persistence & Offline: `flutter_secure_storage` for tokens (wiped on logout) + Drift SQLite (`AppDatabase`) for JSON read caches (`CachedPayloads`) and FIFO offline mutation outbox (`PendingOperations`).

---

## 2. Backend Layering & Security Model
```text
HTTP Request
  -> RequestContextMiddleware (X-Request-Id, security headers, Log::shareContext)
  -> Rate Limiter (throttle:api 120/min; throttle:10,1 on auth & invite accept)
  -> Sanctum auth:sanctum
  -> Route Model Binding (UUID keys + scopeBindings() on nested resources)
  -> Form Request (strict input validation)
  -> Policy Authorization (HouseholdPolicy, ExpensePolicy, SettlementPolicy, ChorePolicy, ShoppingListPolicy, BillPolicy)
  -> Domain Service (DB::transaction + lockForUpdate + invariants)
  -> ActivityService / HouseholdUpdated::dispatchAfterCommit()
  -> JSON Resource (explicit allowlist of serialized fields)
```

### Core Security Invariants
1. **No client-supplied `household_id` trust:** Every shared resource is scoped under `/api/v1/households/{household}/...` with Laravel `scopeBindings()` and verified by a Policy checking `$household->hasMember($user)`.
2. **Hashed single-use invitations:** 256-bit random tokens (`bin2hex(random_bytes(32))`) are returned once on creation and persisted solely as SHA-256 `token_hash`. Acceptance locks the row (`lockForUpdate()`), checks revocation, expiry, and `hash_equals` email match.
3. **Last-owner protection:** Role demotion and member removal lock owner rows inside `DB::transaction()` so a household can never be left without an owner.
4. **Private Reverb channel auth:** `POST /api/v1/broadcasting/auth` requires `auth:sanctum` and checks `Household::hasMember($user)` for `private-household.{uuid}`.

---

## 3. Financial & Domain Invariants
- **Integer minor units only (`BIGINT UNSIGNED`):** Every monetary value (`expenses.amount_cents`, `expense_splits.amount_cents`, `settlements.amount_cents`, `bills.amount_cents`) is stored and computed in integer cents. Neither Laravel nor Flutter uses `float`/`double` for money.
- **Deterministic split arithmetic (`SplitCalculator` & `MoneyUtils`):**
  - **Equal:** `intdiv(total, n)` + `+1` cent remainder distributed by `user_id ASC`.
  - **Custom:** Strictly requires `sum(amount_cents) === expense.amount_cents`.
  - **Percentage:** Stored as integer basis points (`100.00% = 10000`) and converted via the **Largest Remainder Method (Hamilton method)** in pure integer math.
- **Net balances & debt simplification (`BalanceService` & `DebtSimplifier`):**
  - Computed via SQL `SUM()` aggregates over non-deleted expenses, splits, and confirmed settlements:
    `net = (paid - owed) + (settlements_paid - settlements_received)`.
  - Zero-sum invariant (`SUM(net) === 0`) is enforced on every run.
  - Suggested settlements are computed on read and **strictly separated** from confirmed manual settlement records. RoomSync never initiates or implies bank transfers.
- **Idempotency:** `POST /expenses` and `POST /settlements` accept an `Idempotency-Key` header and store a canonical SHA-256 `request_hash`. Identical replays return `200` with `X-Idempotent-Replay: true`; payload mismatches return `409 CONFLICT`.

---

## 4. Realtime & Offline Synchronization
- **After-commit minimal broadcasts:** `HouseholdUpdated` implements `ShouldBroadcast` with `$afterCommit = true` and `DB::afterCommit(...)`. Payloads contain only `household_id`, `domain`, `action`, `subject_id`, and `occurred_at`.
- **Resync on event & reconnect:** `ReverbChannelClient` treats socket events strictly as invalidation notifications and refetches authorized data via REST API on events and after reconnecting.
- **Drift cache & outbox (`AppDatabase` & `SyncEngine`):**
  - Online reads cache JSON snapshots for offline browsing; logout clears local cache (`clearAllCache()`) to prevent cross-account leakage on shared devices.
  - Queued offline mutations carry client-generated UUIDs as `Idempotency-Key`. Transient network/5xx errors mark `failed` (retriable); semantic errors (`409`, `422`, `403`, `404`) mark `conflict` for explicit user **Retry** or **Discard** in `SyncStatusScreen`.

---

## 5. API Endpoint Reference (`/api/v1`)
- **Health:** `GET /health`
- **Auth:** `POST /auth/register`, `POST /auth/login`, `POST /auth/logout`, `GET /auth/me`
- **Households & Members:** `GET/POST /households`, `GET/PATCH /households/{household}`, `GET /households/{household}/members`, `PATCH/DELETE /households/{household}/members/{member}`
- **Invitations:** `GET/POST /households/{household}/invitations`, `DELETE /households/{household}/invitations/{invitation}`, `POST /invitations/accept`
- **Expenses:** `GET/POST /households/{household}/expenses`, `GET/PATCH/DELETE /households/{household}/expenses/{expense}`
- **Balances & Settlements:** `GET /households/{household}/balances`, `GET/POST /households/{household}/settlements`, `DELETE /households/{household}/settlements/{settlement}`
- **Chores & Activity:** `GET/POST /households/{household}/chores`, `GET/PATCH/DELETE /households/{household}/chores/{chore}`, `POST .../complete`, `POST .../reopen`, `GET /households/{household}/activity`
- **Shopping:** `GET/POST /households/{household}/shopping-lists`, `GET/PATCH/DELETE /households/{household}/shopping-lists/{shoppingList}`, `POST .../items`, `PATCH/DELETE .../items/{item}`
- **Bills:** `GET/POST /households/{household}/bills`, `GET/PATCH/DELETE /households/{household}/bills/{bill}`, `POST .../pay`, `POST .../reopen`
- **Realtime Auth:** `POST /broadcasting/auth`
