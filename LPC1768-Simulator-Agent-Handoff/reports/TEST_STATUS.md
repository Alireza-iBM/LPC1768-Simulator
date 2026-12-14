# Test Status

## Backend — GitHub Actions (ubuntu-latest, Python 3.12, LPC_COMPILER=zig)

- Full pytest run on commit `1d93dfb`: **1182 passed, 2 skipped, 1 deselected** (112 s).
  Run: https://github.com/eliasad711-pixel/LPC1768-OM11043-Simulator/actions/runs/49394237795
- OM11043-specific tests (13, including the UART1 round-trip, FIFO capacity
  and ALS-rejection cases): all passed.
- Skipped:
  - `test_curricular.py:63` — prebuilt Keil image is not bundled; requires `CURRICULAR_ES`.
  - `test_portability_matrix.py:68` — cross-compiler comparison needs two installed portable backends.
- Backend API covered by tests: `/api/info`, `/api/state`, `/api/compile`,
  `/api/firmware`, `/api/control`, `/api/physical` (ALS-only), `/api/check`
  (ALS-only), `/api/uart/receive`, `/api/uart/transmit/read`.
- Note: the original handoff ran 1195 tests against the upstream base commit
  `b242e4af…`; that commit no longer exists upstream (history rewritten), so
  this repository is reconstructed from upstream `b48c67a…` plus the OM11043
  changes. The UART peripheral was absent at that commit and was reimplemented
  here (`simulator/uart.py`, minimal polling model).

## Flutter — GitHub Actions (ubuntu-latest, Flutter stable)

- `flutter analyze --no-fatal-infos`: no errors/warnings; 18 info-level
  messages remain (pre-existing `deprecated_member_use` notices from the
  Flutter 3.47+ material deprecations, plus a few pre-existing underscore
  lints).
- `flutter test`: passed (1 widget smoke test).
- Run: same CI workflow, job `flutter`.

## Not verified in CI

- No interactive desktop session: the full manual workflow (Flutter starts
  the backend child process, loads firmware, run/pause/reset, LED/UART
  visualization) was not exercised in CI; the backend API surface it uses is
  covered by the pytest suite above.
