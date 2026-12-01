# Database–Backend Integration Contract

**Status:** Proposed — not approved for implementation  
**Owners:** M3 (Desktop Backend) and M7 (Database / Persistence)  
**Applies to:** `apps/desktop_backend/` and the shared `protocol/`  
**Baseline inspected:** `main` branch, 2026-12-01

This document records the existing backend behavior and the decisions M3 and M7 must approve before either member implements the integration. It is not permission to change public API or protocol contracts.

## 1. Purpose and ownership

The database is a persistence subsystem, not a replacement backend.

| Area | Owner | Responsibility |
|---|---|---|
| REST API and WebSocket transport | M3 | Routes, HTTP responses, WebSocket delivery |
| Runtime orchestration | M3 | SimulationService, runtime objects, process/engine lifecycle |
| In-memory live state | M3 | Active runtime state and transient CPU/hardware state |
| Persistence package | M7 | SQLAlchemy models, repositories, migrations, backup/recovery |
| Shared public protocol | Affected owners, reviewed together | Versioned schemas, command/event catalogs and examples |
| Integration wiring | M3, using M7's approved interfaces | Connect runtime lifecycle to persistence |
| Persistence tests | M7 | Isolated repository/model/migration tests |
| End-to-end integration tests | M3 + M7 | Prove API/runtime/persistence behavior together |

M7 must not create a second SessionManager, EventManager, SimulationService, FastAPI router, or WebSocket broadcaster.

## 2. Existing implementation that must be preserved

The current backend already contains:

- `app/sessions/session_manager.py`: in-memory SessionManager.
- `app/services/event_manager.py`: in-memory EventManager.
- `app/services/simulation_service.py`: simulation orchestration.
- `app/api/sessions.py` and `app/api/simulation.py`: existing REST routes.
- `app/websocket/`: WebSocket delivery.
- `app/processes/qemu_process_manager.py`: QEMU process lifecycle foundation on the reviewed integration baseline.

The current SessionManager generates a UUID string with `str(uuid4())`, records UTC ISO-8601 timestamps, and stores runtime session dictionaries in memory. Its protocol session includes:

- `schema_version` = `1.0.0`
- `session_id`
- `status`
- `created_at`
- `updated_at`
- `target` = `LPC1768`
- optional `firmware`

The currently accepted session statuses are exactly:

- `created`
- `ready`
- `running`
- `paused`
- `stopped`
- `error`

The SessionManager also has internal `config` and `events` fields. These are not automatically public protocol fields.

The current EventManager creates an event envelope with:

- `schema_version`
- `type`
- `event_id` (UUID string)
- `session_id`
- `timestamp` (UTC ISO-8601)
- `payload` (object)

It accepts the legacy `data` argument as an input alias for `payload`. The persisted/canonical representation must use `payload`; do not introduce a second event envelope.

The current firmware upload route accepts ELF files only, stores the file on the filesystem under the backend upload root, and returns firmware metadata through the session protocol. Do not silently add BIN/HEX support as part of the MVP database task.

## 3. Authoritative public contracts

The `protocol/` directory is authoritative for cross-module contracts. M7 must inspect and follow at least:

- `protocol/README.md`
- `protocol/schemas/session.schema.json`
- `protocol/schemas/firmware.schema.json`
- `protocol/schemas/event.schema.json`
- `protocol/commands/commands.json`
- `protocol/events/events.json`
- canonical examples under `protocol/examples/`

Rules:

1. Database rows may have internal columns not exposed by the public protocol.
2. Mapping between database records and protocol payloads must be explicit.
3. Do not rename, remove, or change the type/meaning of existing public fields.
4. Do not create a competing event envelope or status vocabulary.
5. Do not add a public API route or event as a database implementation shortcut.
6. If a protocol change is truly necessary, submit a separate version-compatible proposal and update schemas, catalogs, examples, fixtures and tests together. Obtain review from affected owners before relying on it.
7. The existing EventManager permits `session_id=None` in its Python signature, while the event JSON Schema requires a non-empty string. Treat this as an existing contract discrepancy to report to M3; M7 must not solve it by changing the schema or inventing a value.

## 4. MVP persistence scope

M7's first delivery is deliberately limited to:

### 4.1 Simulation session records

Persist the durable historical representation of sessions, using the existing UUID string as the stable identifier.

Required behavior:

- Create a durable record when M3 confirms session creation.
- Update the durable status and `updated_at` on accepted lifecycle transitions.
- Retrieve historical sessions after backend restart.
- List sessions with bounded pagination.
- Preserve the existing public session representation when mapped back to the protocol.
- Do not claim that a previously running session is still running after process restart.

The database record is historical metadata; it is not a serialized live QEMU process.

### 4.2 Firmware metadata

Persist metadata for firmware associated with a session.

Requirements:

- Preserve current ELF-only MVP behavior.
- Preserve the existing firmware schema semantics: `filename`, `format`, `architecture`, optional `entry_point`, optional `load_status`, optional `sha256`.
- Store the binary on the filesystem, not as a SQLite BLOB by default.
- Store a safe managed-storage reference and checksum in the database.
- Do not expose host absolute paths in public API responses.
- Do not delete a firmware artifact merely because a database row is deleted unless M3/M7 have explicitly agreed on the ownership and cleanup policy.

### 4.3 Selected historical events

Persist selected durable events using the existing event envelope and original `event_id`.

Requirements:

- Preserve `schema_version`, `type`, `event_id`, `session_id`, `timestamp`, and `payload`.
- Support retrieval by session with bounded pagination and deterministic ordering.
- Add indexes for session ID and timestamp, and other indexes only when justified by actual queries.
- Do not persist every CPU instruction, register refresh, or high-frequency live telemetry event by default.
- WebSocket broadcasting remains M3's responsibility; database persistence must not become a broadcasting mechanism.
- M3 owns the policy/hook that decides which runtime events are durable. M7 provides the persistence interface and documents supported filters/batching.

## 5. Runtime and persistence separation

The runtime remains authoritative for what is happening now.

- CPU registers, active process handles, live peripheral state, WebSocket connections and transient execution state remain in memory/runtime components.
- SQLite stores durable historical records and selected event history.
- Database latency or unavailability must not be allowed to block every simulated instruction.
- No synchronous write per CPU instruction or register update.
- Persistence writes should occur at controlled lifecycle/event boundaries, with bounded batching where needed.
- Define and test failure behavior: a failed persistence write must be surfaced/logged and must not silently corrupt or fabricate runtime state.
- On backend restart, sessions previously marked `running` or `paused` must be reconciled to a documented interrupted/unknown policy. Do not invent a new public status without a protocol review. M3 and M7 must agree how this is represented while preserving the existing schema.

## 6. Proposed package boundary

M7 owns only this new package:

```text
apps/desktop_backend/app/persistence/
├── __init__.py
├── config.py
├── database.py
├── models/
├── repositories/
├── migrations/
├── backup/
└── exceptions.py
```

M7 owns isolated persistence tests under:

```text
apps/desktop_backend/tests/persistence/
```

This is a package boundary, not permission to move existing M3 files.

M7 must not independently edit or replace:

- `app/api/**`
- `app/services/simulation_service.py`
- `app/services/event_manager.py`
- `app/sessions/session_manager.py`
- `app/main.py`
- `app/adapters/**`
- `app/processes/**`
- `app/websocket/**`

If integration requires a change to an M3-owned file, M7 documents the exact required hook/signature and opens a focused proposal. M3 implements the runtime/API wiring. Shared dependency files may be changed only through a minimal coordinated commit/PR.

## 7. Decisions requiring explicit M3 + M7 approval

The following are intentionally **not pre-decided** because the current backend has mixed synchronous and asynchronous call paths. M3 and M7 must settle them in the contract before repository implementation:

| Decision | Required agreement |
|---|---|
| SQLAlchemy mode | Sync or async engine/session strategy, justified against existing FastAPI/service call paths |
| Session lifecycle | Who creates, commits, rolls back and closes DB sessions; no global shared Session object |
| Repository API | Exact method names, parameters, return types and error behavior |
| Transaction boundaries | Which lifecycle operation is atomic and who owns the transaction |
| Dependency injection | How M3 obtains repositories/services without import cycles |
| ID mapping | Preserve current UUID string externally; choose DB column representation without changing API |
| Event persistence | Event allowlist/filter, batching, ordering, retention and failure policy |
| Firmware storage | Managed path convention, relocation behavior, checksum verification and deletion ownership |
| Startup/recovery | Migration execution policy and handling of interrupted sessions |
| Dependency ownership | Where SQLAlchemy/Alembic dependencies are declared and who reviews shared dependency-file edits |

The agreement must include actual Python signatures and a minimal runnable example. General statements such as "provide a repository interface" are not sufficient.

## 8. Required minimal integration spike

Before full implementation, M7 and M3 must prove the agreed boundary with a small vertical slice:

1. M3 creates a session through the existing SessionManager.
2. M3 calls the approved M7 persistence interface to store the protocol session metadata.
3. M3 updates the session status through the existing runtime flow and persists the update.
4. M3 persists firmware metadata after the existing ELF upload/load flow succeeds.
5. M3 submits one canonical event envelope to persistence.
6. The test closes/reopens the database connection and reads the records back.
7. Existing REST response shapes and WebSocket event delivery remain unchanged.
8. Existing backend tests continue to pass.

M7 may implement the isolated persistence package and its tests; M3 owns wiring the package into runtime/API lifecycle. The vertical slice is jointly reviewed.

## 9. Migration and compatibility rules

- Use Alembic for schema versioning.
- A fresh database must be creatable from migrations.
- Never require destructive table recreation to upgrade normal development data.
- Do not run schema migrations independently from multiple worker processes without a documented safe startup strategy.
- Database model changes must not implicitly change public protocol schemas.
- Keep migrations and repository tests in M7's owned package.
- Test backup/restore using SQLite-supported backup facilities.

## 10. Branch and repository safety

The reviewed repository has an important branch-state issue:

- `main` contains the current FastAPI backend and continuation documentation.
- `develop` is not a clean fast-forward ancestor of `main`; the branches have diverged.
- Repository contribution guidance says feature PRs target `develop`.
- Therefore, do not assume that a normal PR from a branch based on `main` to `develop` is safe.

Before M7 starts:

1. The project owner must identify the agreed backend integration baseline.
2. M3/M7 must work from that same baseline.
3. The owner must resolve the `main`/`develop` divergence through an explicit reviewed integration decision.
4. M7 must not merge, rebase, force-push, or rewrite shared branches to fix this independently.
5. If M7's assigned branch lacks the current backend files, stop and request the correct base branch.

Do not submit a PR that accidentally includes unrelated branch history or the entire backend delta.

## 11. Acceptance criteria

M7's isolated deliverable is accepted when:

- The persistence package is independent and does not replace M3 components.
- Session, ELF firmware metadata and selected events can be stored and queried.
- Existing IDs, status values, timestamps and protocol envelope semantics are preserved.
- Migrations work on a fresh database and an upgraded test database.
- Repository methods and failure behavior are documented.
- Pagination, indexes and retention/batching behavior are tested.
- Backup/restore and integrity checks are tested.
- No M3-owned files were overwritten.
- The integration contract has explicit M3 and M7 approval.
- The minimal vertical integration slice passes with existing backend tests.

Project Management and Hardware Configuration persistence are **out of the first MVP slice**. They may be designed after the first three persistence capabilities have integrated successfully.

## 12. Approval record

- M3 approval: **Pending**
- M7 approval: **Pending**
- Project owner approval: **Pending**
- Approved SQLAlchemy strategy: **Pending**
- Approved repository signatures: **Pending**
- Approved event persistence policy: **Pending**
- Approved interrupted-session policy: **Pending**
