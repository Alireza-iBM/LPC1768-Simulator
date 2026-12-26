# LPC1768 Simulator — Flutter desktop app

Desktop front end for the mbed NXP LPC1768 (OM11043) student lab simulator.

The app starts the Python backend (`../backend`) on loopback, waits for it to
become ready, and renders the board state the backend reports. It keeps no
hardware state of its own.

```bash
flutter pub get
flutter run -d linux      # or -d windows
flutter analyze
flutter test
```

Set `LPC_BACKEND_DIR` to point at another backend checkout, or start the
backend yourself (`python -m simulator.server` in `../backend`) before
launching the app.

See `docs/hardware/` for the board pin mappings and the visualization notes.
