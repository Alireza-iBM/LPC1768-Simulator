# M7 Database & Persistence — Implementation Scope

**Owner:** M7  
**Integration partner:** M3 (Desktop Backend)  
**Status:** Approved project direction; detailed backend contract pending M3/M7 sign-off  
**Authoritative integration rules:** [DATABASE_BACKEND_CONTRACT.md](../integration/DATABASE_BACKEND_CONTRACT.md)

## Mission

Build the persistence subsystem for the existing LPC1768 Simulator desktop backend. Extend the existing FastAPI backend; do not recreate it.

M7 owns database architecture and implementation. M3 continues to own API routes, runtime orchestration, in-memory session management, event generation/broadcasting and integration wiring.

## Delivery order

### Phase 0 — Baseline and contract (blocking)

1. Inspect the actual branch and read the backend source, tests and `protocol/`.
2. Confirm M3 and M7 are working from the same agreed backend baseline.
3. Read and jointly approve `docs/integration/DATABASE_BACKEND_CONTRACT.md`.
4. Agree on SQLAlchemy sync/async mode, session lifecycle, repository signatures, transaction boundaries, dependency injection, event persistence policy, firmware artifact ownership and interrupted-session recovery.
5. Produce a minimal integration example with real method signatures.

**Do not start full repository/model implementation until Phase 0 is approved.** You may prepare a design proposal and isolated spike, but do not freeze interfaces independently.

### Phase 1 — MVP persistence

Implement only these three capabilities:

1. **Simulation Session Persistence**
   - Preserve current UUID string session IDs.
   - Preserve the protocol status values: `created`, `ready`, `running`, `paused`, `stopped`, `error`.
   - Persist historical metadata and lifecycle timestamps.
   - Support retrieval and bounded pagination.
   - Do not restore an old running session as a live QEMU process after restart.

2. **Firmware Metadata Persistence**
   - Preserve current ELF-only upload behavior.
   - Store firmware metadata and a managed filesystem reference.
   - Keep firmware binary content outside SQLite by default.
   - Preserve the public firmware schema and do not expose host absolute paths.
   - Implement checksum verification and missing-artifact reporting.

3. **Selected Event Persistence**
   - Persist the existing canonical event envelope without changing field names or semantics.
   - Preserve original event IDs and timestamps.
   - Support per-session retrieval, ordering and bounded pagination.
   - Use a jointly approved allowlist/batching/retention policy.
   - Never persist every instruction or high-frequency CPU register refresh by default.
   - Do not replace EventManager or WebSocket broadcasting.

### Phase 2 — Joint integration with M3 (blocking acceptance gate)

M3 wires persistence into existing session, firmware and event lifecycle paths. M7 supports the agreed repository interface and fixes persistence-side defects.

Acceptance requires:

- Session create/update/retrieve survives DB reconnection.
- Firmware metadata is associated with the correct session and artifact.
- Selected events can be retrieved after reconnection.
- Existing API response shapes and WebSocket delivery remain unchanged.
- Existing backend tests still pass.
- New end-to-end integration tests pass.
- Failure and restart/recovery behavior is documented and tested.

**Do not start Project Management or Hardware Configuration persistence before this gate passes.**

### Phase 3 — Future expansion (not MVP)

Only after Phase 2 is accepted, propose and plan:

- Project metadata and project settings.
- Hardware configuration and pin mapping persistence.
- GPIO/peripheral configuration profiles.
- More advanced debugging checkpoints or trace metadata, if required.

These features require their own schema review and M3 integration agreement. They are not implied permission to store live register state or every peripheral transition.

## Technology baseline

Preferred initial stack:

- SQLite for local persistence.
- SQLAlchemy 2.x for ORM and repository implementation.
- Alembic for schema migrations.
- Pydantic 2.x only where mapping/validation is useful and consistent with existing backend dependencies.
- pytest for automated tests.

M3 and M7 must explicitly approve SQLAlchemy synchronous vs asynchronous operation before implementation because the existing backend contains both sync and async call paths. Do not add dependencies or edit shared requirement files unilaterally.

PostgreSQL compatibility is a future design consideration, not an MVP requirement. Do not add a database server to local setup.

## Package and file ownership

M7 owns the new package:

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

M7 must not independently rewrite, move or replace M3-owned files:

- `app/api/**`
- `app/services/simulation_service.py`
- `app/services/event_manager.py`
- `app/sessions/session_manager.py`
- `app/main.py`
- `app/adapters/**`
- `app/processes/**`
- `app/websocket/**`

M3 implements integration wiring in those areas. M7 provides approved interfaces and a focused change proposal when an integration hook is needed.

## Required tests

M7 owns isolated tests for:

- Model constraints and relationships.
- Repository create/read/update/list behavior.
- UUID and status preservation.
- Protocol mapping.
- Firmware metadata, checksum and missing file handling.
- Event envelope round-trip and ordering.
- Pagination and index-backed queries.
- Transaction rollback and database failure behavior.
- Fresh database migration and upgrade.
- SQLite backup, restore and integrity validation.

M3 + M7 jointly own integration tests proving existing API/runtime behavior remains compatible.

## Documentation deliverables

- `docs/integration/DATABASE_BACKEND_CONTRACT.md`
- Database schema and ERD after Phase 0 approval.
- Migration and backup/recovery guide.
- Repository/API usage guide with actual signatures.
- Test report and integration handoff.

Do not publish speculative repository signatures as approved API.

## Git workflow

- Use the project-approved task branch only after the owner confirms the correct base.
- Never commit directly to `main` or `develop`.
- Never merge/rebase/force-push shared branches to resolve the current divergence.
- Keep M7 changes limited to the persistence package, its tests and approved documentation/dependency changes.
- Submit a focused PR; do not include unrelated backend history.
- Record exact commands and actual test results in the handoff.

## Definition of done

M7's MVP is done when Phases 0–2 are complete, the three persistence capabilities work, the integration contract is approved by M3 and M7, existing backend tests pass, new persistence/integration tests pass, and the reviewed PR is ready for merge.

M7 must report incomplete items honestly. A working isolated SQLite repository alone is not proof of successful backend integration.
