
import 'dart:async';

import 'package:flutter/material.dart';

import 'app_palette.dart';
import 'app_dependencies.dart';
import 'theme/app_theme.dart';
import '../core/backend/backend_controller.dart';
import '../features/dashboard/pages/dashboard_page.dart';

class LPC1768SimulatorApp extends StatefulWidget {
  const LPC1768SimulatorApp({
    super.key,
  });

  @override
  State<LPC1768SimulatorApp> createState() =>
      _LPC1768SimulatorAppState();
}

class _LPC1768SimulatorAppState
    extends State<LPC1768SimulatorApp> {

  // The backend is authoritative; the app starts it as a child process
  // bound to loopback and switches repositories once it reports ready.
  final BackendController _backend = BackendController();

  late AppDependencies _dependencies =
      AppDependencies.offline(_backend);

  ThemeMode _themeMode = ThemeMode.dark;

  AppPalette _selectedPalette =
      AppPalette.midnight;

  @override
  void initState() {
    super.initState();

    _backend.addListener(_onBackendChanged);
    _backend.start();
  }

  void _onBackendChanged() {
    if (!mounted) {
      return;
    }

    setState(() {
      _dependencies = _backend.isReady
          ? AppDependencies.live(_backend)
          : AppDependencies.offline(_backend);
    });
  }

  @override
  void dispose() {
    _backend.removeListener(_onBackendChanged);
    _backend.dispose();
    super.dispose();
  }

  void _toggleTheme() {
    setState(() {
      _themeMode =
          _themeMode == ThemeMode.dark
              ? ThemeMode.light
              : ThemeMode.dark;
    });
  }

  void _selectPalette(
    AppPalette palette,
  ) {
    setState(() {
      _selectedPalette = palette;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark =
        _themeMode == ThemeMode.dark;

    return AppDependenciesScope(
      dependencies: _dependencies,

      child: MaterialApp(
        title: 'LPC1768 Simulator',

        debugShowCheckedModeBanner: false,

        theme: AppTheme.buildTheme(
          palette: _selectedPalette,
          dark: false,
        ),

        darkTheme: AppTheme.buildTheme(
          palette: _selectedPalette,
          dark: true,
        ),

        themeMode: _themeMode,

        home: _BackendShell(
          backend: _backend,
          onThemeToggle: _toggleTheme,
          isDarkMode: isDark,
          selectedPalette: _selectedPalette,
          onPaletteSelected: _selectPalette,
        ),
      ),
    );
  }
}

class _BackendShell extends StatelessWidget {
  const _BackendShell({
    required this.backend,
    required this.onThemeToggle,
    required this.isDarkMode,
    required this.selectedPalette,
    required this.onPaletteSelected,
  });

  final BackendController backend;

  final VoidCallback onThemeToggle;

  final bool isDarkMode;

  final AppPalette selectedPalette;

  final ValueChanged<AppPalette> onPaletteSelected;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: backend,
      builder: (context, child) {
        return Column(
          children: [
            _BackendBanner(backend: backend),
            Expanded(
              child: DashboardPage(
                onThemeToggle: onThemeToggle,
                isDarkMode: isDarkMode,
                selectedPalette: selectedPalette,
                onPaletteSelected: onPaletteSelected,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Narrow status strip distinguishing disconnected / starting / ready /
/// error, with a retry action and diagnostics on failure.
class _BackendBanner extends StatelessWidget {
  const _BackendBanner({required this.backend});

  final BackendController backend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (backend.isReady) {
      final board = backend.boardName ?? 'LPC1768';
      final model = backend.boardModel ?? '';

      return Material(
        color: theme.colorScheme.primary.withValues(alpha: 0.12),
        child: ListTile(
          dense: true,
          visualDensity: VisualDensity.compact,
          leading: Icon(
            Icons.check_circle,
            color: theme.colorScheme.primary,
          ),
          title: Text(
            'Backend ready — $board '
            '${model.isEmpty ? '' : '($model) '}on 127.0.0.1:'
            '${backend.port}',
          ),
          subtitle: backend.backendDescription == null
              ? null
              : Text(
                  backend.backendDescription!,
                  style: theme.textTheme.bodySmall,
                ),
        ),
      );
    }

    final (icon, color, label) = switch (backend.status) {
      BackendStatus.starting => (
        Icons.sync,
        theme.colorScheme.secondary,
        'Starting the backend…',
      ),
      BackendStatus.idle => (
        Icons.power,
        theme.colorScheme.onSurfaceVariant,
        'Backend not started.',
      ),
      _ => (
        Icons.error,
        theme.colorScheme.error,
        'Backend error: ${backend.lastError ?? 'unknown'}',
      ),
    };

    return Material(
      color: backend.status == BackendStatus.error
          ? theme.colorScheme.errorContainer.withValues(alpha: 0.35)
          : theme.colorScheme.surfaceContainerHighest,
      child: ListTile(
        dense: true,
        visualDensity: VisualDensity.compact,
        leading: Icon(icon, color: color),
        title: Text(label),
        subtitle: backend.status == BackendStatus.error &&
                backend.processLogs.trim().isNotEmpty
            ? Text(
                backend.processLogs.trim(),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              )
            : null,
        trailing: TextButton(
          onPressed:
              backend.isBusy ? null : () => unawaited(backend.start()),
          child: const Text('Retry'),
        ),
      ),
    );
  }
}
