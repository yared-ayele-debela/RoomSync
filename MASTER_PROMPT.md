# RoomSync — Master Implementation Prompt

Act as the lead engineer for this repository. Build the application described below in small, verifiable increments. I am a software engineer and want to understand the implementation, not merely receive generated code.

## Product brief
Build RoomSync, a production-quality shared-household mobile application for roommates and families to manage shared expenses, split costs, track balances, record settlements, coordinate chores, maintain shopping lists and track recurring bills.

Core MVP:
- Authentication and household creation
- Invitations, membership, roles and permissions
- Shared expenses with equal, custom and percentage splits
- Balance calculation and suggested settlements
- Settlement recording
- Chores, assignments, due dates and recurrence
- Shared shopping lists
- Bills and reminders
- Activity feed and real-time updates
- Offline cache and controlled synchronisation

## Technology and architecture
Mobile: Flutter + Dart, Riverpod, GoRouter, Dio, Drift/SQLite, flutter_secure_storage, flutter_local_notifications, connectivity_plus, uuid, freezed/json_serializable.

Backend: Laravel REST API, Sanctum, PostgreSQL, Redis queues/cache, Laravel Reverb, Laravel Scheduler and private S3-compatible storage if attachments are added. Use a modular monolith, not microservices.

Flutter structure: feature-first Clean Architecture with presentation/, domain/ and data/ per feature. Laravel structure: Controllers, Form Requests, Resources, Models, Services, Jobs, Policies, Events and Listeners.

Important data rules:
- Store money as BIGINT integer minor units (cents); never use float/double for money.
- Validate split totals and ensure every participant belongs to the same household.
- Enforce household membership and role permissions on the backend, never trust client-supplied household_id.
- Use transactions for expense/split and settlement writes.
- Realtime events are notifications, not the source of truth; refetch authorised data after reconnect.
- Authorise private Reverb channels by household membership.
- Keep settlement suggestions separate from confirmed settlement records.
- Use UUID client identifiers, idempotency keys and explicit offline conflict handling.

## Product boundaries
Do not implement actual bank transfers, banking integrations, social networking, complex accounting, multi-currency conversion or advanced analytics unless explicitly requested. A suggested settlement is not a payment. Never claim money was transferred unless a payment provider confirms it. Financial amounts must use integer minor units (for example cents), never floating-point arithmetic.

## Required implementation method
- Start by inspecting the repository, tool versions, existing code and git status.
- Do not assume the repository is empty. Do not overwrite existing work.
- Create or update `AGENTS.md` using the companion instructions in this prompt pack.
- Propose a repository structure and explain why it fits.
- Create `PROJECT_STATUS.md` with milestones, current phase, decisions, completed tasks, known issues and next task.
- Establish local development, Docker Compose, `.env.example`, formatting, linting, tests and CI before product features.
- Keep the backend a Laravel modular monolith and the mobile app feature-first Clean Architecture.
- Use API versioning (`/api/v1`) and consistent JSON error responses.
- Add database indexes and foreign keys intentionally; use migrations and transactions.
- Add tests with each feature, not at the end.
- Never put secrets in source control.
- Use small commits with clear messages after verified milestones.

## Phase plan
1. **Phase 1 — Foundation:** Inspect the repository; establish Flutter and Laravel projects, Docker Compose, PostgreSQL, Redis, environment configuration, linting, tests, CI skeleton, architecture folders and PROJECT_STATUS.md. Do not implement product features yet.
2. **Phase 2 — Household and members:** Implement household creation, invitations, membership management, roles and permissions. Hash invitation tokens, enforce expiry and single-use acceptance, and use Laravel Policies to verify membership on every shared-resource request. Build corresponding Flutter flows and tests.
3. **Phase 3 — Expenses and splits:** Implement expense creation, editing and deletion with equal, custom and percentage splits. Validate that participants belong to the same household and split totals equal the expense total. Use integer cents, transactions, idempotency and comprehensive tests.
4. **Phase 4 — Balances and settlements:** Calculate net balances from persisted expenses and splits. Implement deterministic debt simplification and suggested settlements. Allow members to record a settlement as paid/confirmed without implying a bank transfer. Test rounding and edge cases.
5. **Phase 5 — Chores:** Implement chore creation, assignment, due dates, completion, recurrence rules and activity events. Validate household membership and permissions. Build Flutter views, filters and tests.
6. **Phase 6 — Shopping and bills:** Implement shared shopping lists and items, recurring bills, due-date reminders and status tracking. Add authorisation, validation, Flutter screens and backend/mobile tests.
7. **Phase 7 — Real-time and offline:** Implement Laravel Reverb private household channels with membership authorisation. Broadcast after database commit and keep payloads minimal. Add Flutter event handling and API resynchronisation. Implement Drift cache, pending operations, retry and explicit conflict handling.
8. **Phase 8 — Release:** Complete unit, widget, integration and backend feature tests; security and performance review; accessibility and UX polish; deployment configuration; logging; README; architecture documentation; demo data and release checklist.

## First task — do this now
Only perform Phase 1 foundation planning and setup. First inspect the repository and report:
1. Existing files and project state.
2. Installed tool versions and missing prerequisites.
3. Proposed directory structure.
4. Docker services and port choices.
5. Environment variables required.
6. Initial dependencies and why each is needed.
7. Tests and quality checks to establish.

Then implement only the agreed foundation. Do not begin authentication or other product features until I approve Phase 1.

## Definition of done
A task is done only when the implementation exists, relevant tests pass, static checks pass or known failures are clearly reported, documentation is updated, and I can reproduce the verification steps.
