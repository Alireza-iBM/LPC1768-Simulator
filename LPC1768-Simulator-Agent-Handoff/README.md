# LPC1768 Simulator — Agent Handoff

This package is a handoff bundle for continuing the LPC1768 Simulator project.

## Important architecture decision

The project uses the existing Unicorn-based Python backend and Flask API.
The frontend must be Flutter.

Do not use the reference repository's Flask web UI as the final application.
Do not implement a second CPU emulator, GPIO engine, or peripheral engine.

## Backend source

Upstream repository:
https://github.com/h4rshupadhyay/LPC1768_simulator.git

Required base commit:
`b242e4afbc1c94dd463054126e8b73b57cdc90b2`

This package contains:
- A patch for modifications to tracked backend files.
- Three new OM11043-specific backend files.
- The Flutter application source and assets.
- Hardware documentation and Agent instructions.

The complete upstream backend source is intentionally not included.

## Reconstructing the backend working tree

Clone the upstream repository and check out the exact base commit:

```bash
git clone https://github.com/h4rshupadhyay/LPC1768_simulator.git
cd LPC1768_simulator
git checkout b242e4afbc1c94dd463054126e8b73b57cdc90b2
```

Apply the tracked-file patch:

```bash
git apply --check /path/to/patches/lpc1768-om11043.patch
git apply /path/to/patches/lpc1768-om11043.patch
```

Copy the three new files from this package into the corresponding locations:

- backend/board/mbed_om11043_mapping.json -> board/mbed_om11043_mapping.json
- backend/simulator/mbed_board.py -> simulator/mbed_board.py
- backend/tests/test_om11043.py -> tests/test_om11043.py

Then follow AGENT_INSTRUCTIONS.md.

## Current board target

mbed NXP LPC1768 OM11043.

Do not confuse it with the ALS-SDA-ARMCTXM3-01 board used by the upstream simulator.

## Licensing note

The upstream repository did not contain a root-level LICENSE file when this handoff was prepared.
The presence of toolchain/LICENSE does not establish a license for the whole repository.
Verify upstream licensing or obtain the author's permission before redistributing upstream source or derivative work.

## Test status

See reports/TEST_STATUS.md.
