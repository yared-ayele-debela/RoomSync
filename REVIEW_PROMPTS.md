# RoomSync — Review and Debugging Prompts

Use these prompts after a feature is implemented. Ask the agent to inspect the actual repository and provide evidence; do not accept generic assurances.

## Senior engineering review
Review the current changes as a senior engineer. Inspect the diff and relevant surrounding code. Identify correctness bugs, architectural problems, duplicated logic, unsafe assumptions, missing validation, poor error handling and maintainability risks. Rank findings by severity and file/line. Fix only confirmed issues after explaining the plan, then rerun tests.

## Security review
Review authentication, authorisation, input validation, mass assignment, IDOR, file uploads, secrets, rate limiting, SQL access, logging and data exposure. For every finding, show a realistic abuse scenario, severity, affected code and a concrete fix. Add regression tests. Do not claim the app is secure merely because tests pass.

## Database review
Review schema, foreign keys, indexes, nullability, uniqueness, transactions, query patterns and migration safety. Identify N+1 queries and race conditions. Recommend only changes justified by current requirements.

## Flutter review
Review widget composition, Riverpod provider lifecycles, navigation, state/error/loading/empty states, accessibility, responsive layouts, Drift schema and offline behaviour. Check that UI does not contain business rules that belong in the domain or backend.

## API contract review
Compare Flutter request/response models with Laravel routes, Form Requests and Resources. Check pagination, validation errors, auth failures, date/time formats, nullable fields and API versioning. Add contract/integration tests where practical.

## Test-gap review
List critical user journeys and map each to existing tests. Identify untested edge cases, failure paths and concurrency issues. Add the highest-value missing tests first.

## Debugging prompt
Investigate this issue without guessing: [PASTE ERROR AND REPRODUCTION STEPS]. Reproduce it if possible, inspect logs and relevant code, identify the root cause, explain why it occurs, implement the smallest safe fix, add a regression test and report verification results.

## Release-readiness review
Check clean installation, environment configuration, migrations, backup/restore, secrets, logging, monitoring, rate limits, privacy, accessibility, performance, CI and deployment rollback. Produce a go/no-go checklist with evidence for each item.
