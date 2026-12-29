# RoomSync — Phase-by-Phase Prompts

Use one prompt at a time. Paste the relevant phase only after the previous phase has passed its acceptance checks.

## Phase 1 — Foundation

You are continuing the existing RoomSync repository. Read `AGENTS.md`, `PROJECT_STATUS.md` and the relevant code before making changes.

**Task:** Inspect the repository; establish Flutter and Laravel projects, Docker Compose, PostgreSQL, Redis, environment configuration, linting, tests, CI skeleton, architecture folders and PROJECT_STATUS.md. Do not implement product features yet.

Requirements:
- First inspect and explain the plan and affected files.
- Follow existing architecture and conventions.
- Implement only this phase; do not start later phases.
- Add migrations, validation, authorisation and tests where relevant.
- Run the relevant backend and Flutter checks; report exact commands and outcomes.
- Update `PROJECT_STATUS.md`.
- Explain manual test steps and any decisions or trade-offs.
- Stop and wait for my approval before proceeding.

**Acceptance:** The feature works end-to-end for the agreed scope, automated tests pass, error/loading/empty states are handled, security checks are in place, and documentation is updated.

## Phase 2 — Household and members

You are continuing the existing RoomSync repository. Read `AGENTS.md`, `PROJECT_STATUS.md` and the relevant code before making changes.

**Task:** Implement household creation, invitations, membership management, roles and permissions. Hash invitation tokens, enforce expiry and single-use acceptance, and use Laravel Policies to verify membership on every shared-resource request. Build corresponding Flutter flows and tests.

Requirements:
- First inspect and explain the plan and affected files.
- Follow existing architecture and conventions.
- Implement only this phase; do not start later phases.
- Add migrations, validation, authorisation and tests where relevant.
- Run the relevant backend and Flutter checks; report exact commands and outcomes.
- Update `PROJECT_STATUS.md`.
- Explain manual test steps and any decisions or trade-offs.
- Stop and wait for my approval before proceeding.

**Acceptance:** The feature works end-to-end for the agreed scope, automated tests pass, error/loading/empty states are handled, security checks are in place, and documentation is updated.

## Phase 3 — Expenses and splits

You are continuing the existing RoomSync repository. Read `AGENTS.md`, `PROJECT_STATUS.md` and the relevant code before making changes.

**Task:** Implement expense creation, editing and deletion with equal, custom and percentage splits. Validate that participants belong to the same household and split totals equal the expense total. Use integer cents, transactions, idempotency and comprehensive tests.

Requirements:
- First inspect and explain the plan and affected files.
- Follow existing architecture and conventions.
- Implement only this phase; do not start later phases.
- Add migrations, validation, authorisation and tests where relevant.
- Run the relevant backend and Flutter checks; report exact commands and outcomes.
- Update `PROJECT_STATUS.md`.
- Explain manual test steps and any decisions or trade-offs.
- Stop and wait for my approval before proceeding.

**Acceptance:** The feature works end-to-end for the agreed scope, automated tests pass, error/loading/empty states are handled, security checks are in place, and documentation is updated.

## Phase 4 — Balances and settlements

You are continuing the existing RoomSync repository. Read `AGENTS.md`, `PROJECT_STATUS.md` and the relevant code before making changes.

**Task:** Calculate net balances from persisted expenses and splits. Implement deterministic debt simplification and suggested settlements. Allow members to record a settlement as paid/confirmed without implying a bank transfer. Test rounding and edge cases.

Requirements:
- First inspect and explain the plan and affected files.
- Follow existing architecture and conventions.
- Implement only this phase; do not start later phases.
- Add migrations, validation, authorisation and tests where relevant.
- Run the relevant backend and Flutter checks; report exact commands and outcomes.
- Update `PROJECT_STATUS.md`.
- Explain manual test steps and any decisions or trade-offs.
- Stop and wait for my approval before proceeding.

**Acceptance:** The feature works end-to-end for the agreed scope, automated tests pass, error/loading/empty states are handled, security checks are in place, and documentation is updated.

## Phase 5 — Chores

You are continuing the existing RoomSync repository. Read `AGENTS.md`, `PROJECT_STATUS.md` and the relevant code before making changes.

**Task:** Implement chore creation, assignment, due dates, completion, recurrence rules and activity events. Validate household membership and permissions. Build Flutter views, filters and tests.

Requirements:
- First inspect and explain the plan and affected files.
- Follow existing architecture and conventions.
- Implement only this phase; do not start later phases.
- Add migrations, validation, authorisation and tests where relevant.
- Run the relevant backend and Flutter checks; report exact commands and outcomes.
- Update `PROJECT_STATUS.md`.
- Explain manual test steps and any decisions or trade-offs.
- Stop and wait for my approval before proceeding.

**Acceptance:** The feature works end-to-end for the agreed scope, automated tests pass, error/loading/empty states are handled, security checks are in place, and documentation is updated.

## Phase 6 — Shopping and bills

You are continuing the existing RoomSync repository. Read `AGENTS.md`, `PROJECT_STATUS.md` and the relevant code before making changes.

**Task:** Implement shared shopping lists and items, recurring bills, due-date reminders and status tracking. Add authorisation, validation, Flutter screens and backend/mobile tests.

Requirements:
- First inspect and explain the plan and affected files.
- Follow existing architecture and conventions.
- Implement only this phase; do not start later phases.
- Add migrations, validation, authorisation and tests where relevant.
- Run the relevant backend and Flutter checks; report exact commands and outcomes.
- Update `PROJECT_STATUS.md`.
- Explain manual test steps and any decisions or trade-offs.
- Stop and wait for my approval before proceeding.

**Acceptance:** The feature works end-to-end for the agreed scope, automated tests pass, error/loading/empty states are handled, security checks are in place, and documentation is updated.

## Phase 7 — Real-time and offline

You are continuing the existing RoomSync repository. Read `AGENTS.md`, `PROJECT_STATUS.md` and the relevant code before making changes.

**Task:** Implement Laravel Reverb private household channels with membership authorisation. Broadcast after database commit and keep payloads minimal. Add Flutter event handling and API resynchronisation. Implement Drift cache, pending operations, retry and explicit conflict handling.

Requirements:
- First inspect and explain the plan and affected files.
- Follow existing architecture and conventions.
- Implement only this phase; do not start later phases.
- Add migrations, validation, authorisation and tests where relevant.
- Run the relevant backend and Flutter checks; report exact commands and outcomes.
- Update `PROJECT_STATUS.md`.
- Explain manual test steps and any decisions or trade-offs.
- Stop and wait for my approval before proceeding.

**Acceptance:** The feature works end-to-end for the agreed scope, automated tests pass, error/loading/empty states are handled, security checks are in place, and documentation is updated.

## Phase 8 — Release

You are continuing the existing RoomSync repository. Read `AGENTS.md`, `PROJECT_STATUS.md` and the relevant code before making changes.

**Task:** Complete unit, widget, integration and backend feature tests; security and performance review; accessibility and UX polish; deployment configuration; logging; README; architecture documentation; demo data and release checklist.

Requirements:
- First inspect and explain the plan and affected files.
- Follow existing architecture and conventions.
- Implement only this phase; do not start later phases.
- Add migrations, validation, authorisation and tests where relevant.
- Run the relevant backend and Flutter checks; report exact commands and outcomes.
- Update `PROJECT_STATUS.md`.
- Explain manual test steps and any decisions or trade-offs.
- Stop and wait for my approval before proceeding.

**Acceptance:** The feature works end-to-end for the agreed scope, automated tests pass, error/loading/empty states are handled, security checks are in place, and documentation is updated.

