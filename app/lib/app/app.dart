import 'dart:convert';
import 'dart:io';

import 'package:flutter_localizations/flutter_localizations.dart';

import 'dart:ui' show AppExitResponse;

import '../core/models/project_model.dart';
import 'language.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import 'app_palette.dart';
import 'community_notice.dart';
import 'lpc_help.dart';
import 'user_settings.dart';
import 'app_dependencies.dart';
import 'theme/app_theme.dart';
import '../core/backend/backend_controller.dart';
import '../features/dashboard/pages/dashboard_page.dart';

class LPC1768SimulatorApp extends StatefulWidget {
  const LPC1768SimulatorApp({
    super.key,
    this.persistSettings = false,
    this.settingsPath,
  });

  final bool persistSettings;
  final String? settingsPath;

  @override
  State<LPC1768SimulatorApp> createState() => _LPC1768SimulatorAppState();
}

class _LPC1768SimulatorAppState extends State<LPC1768SimulatorApp> {
  final BackendController _backend = BackendController();

  late final AppDependencies _dependencies = AppDependencies.live(
    _backend,
    settings: _settings,
  );
  final _simulatorSource = TextEditingController();
  Timer? _draftSave;
  late final AppLifecycleListener _lifecycle;

  UserSettings? _settings;
  final _navigator = GlobalKey<NavigatorState>();
  bool _welcomeScheduled = false;

  void _scheduleCommunityWelcome() {
    if (_welcomeScheduled ||
        _language == null ||
        _settings?.communityWelcomePending != true) {
      return;
    }
    _welcomeScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final context = _navigator.currentState?.overlay?.context;
      if (!mounted || context == null) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const UiText('Welcome'),
          content: SizedBox(width: 440, child: const CommunityNoticeContent()),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const UiText('Continue'),
            ),
          ],
        ),
      );
      if (!mounted || !context.mounted) return;
      _save((settings) => settings.markCommunityWelcomeShown());
      if (_settings?.tutorial.state == TutorialState.pending) {
        await showLpcTutorial(context, settings: _settings);
      }
    });
  }

  String? _language = 'en';
  void _switchLanguage(String code) {
    setState(() => _language = code);
    _save((s) => s.setLanguage(code));
    _scheduleCommunityWelcome();
  }

  void _remember(ProjectModel item) {
    AppDependencies.projects.touch(item);
    _save(
      (s) => s.remember(
        Platform.isWindows ? item.path.toLowerCase() : item.path,
        jsonEncode(item.toJson()),
      ),
    );
  }

  bool _collapsed = false;
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  void _reportStorageError(Object error) {
    debugPrint('Settings storage: $error');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _messenger.currentState?.showSnackBar(
        const SnackBar(
          content: UiText(
            'Settings could not be saved. Changes may be lost on exit.',
          ),
        ),
      );
    });
  }

  void _save(void Function(UserSettings) update) {
    try {
      if (_settings != null) update(_settings!);
    } catch (error) {
      _reportStorageError(error);
    }
  }

  ThemeMode _themeMode = ThemeMode.dark;

  double _fontScale = 1;
  AppPalette _selectedPalette = AppPalette.midnight;

  @override
  void initState() {
    super.initState();

    if (widget.persistSettings) {
      try {
        final settings = _settings = UserSettings.open(widget.settingsPath);
        _themeMode = settings.dark ? ThemeMode.dark : ThemeMode.light;
        _selectedPalette = settings.palette;
        _fontScale = settings.fontScale;
        _simulatorSource.text = settings.simulatorSource;
        _lastSavedDraft = _simulatorSource.text;
        _collapsed = settings.collapsed;
        _language = settings.language;
        AppDependencies.projects.restore(
          settings.recentProjects.map(
            (v) => ProjectModel.fromJson(jsonDecode(v)),
          ),
        );
      } catch (error) {
        _reportStorageError(error);
      }
    }
    _simulatorSource.addListener(_scheduleDraftSave);
    _lifecycle = AppLifecycleListener(
      onExitRequested: () async {
        _flushDraft();
        try {
          await _backend.stop().timeout(const Duration(seconds: 7));
        } catch (error) {
          debugPrint('Backend shutdown: $error');
        }
        return AppExitResponse.exit;
      },
    );
    _backend.start();
    _scheduleCommunityWelcome();
  }

  String? _lastSavedDraft;
  void _scheduleDraftSave() {
    if (_settings == null || _lastSavedDraft == _simulatorSource.text) return;
    _draftSave?.cancel();
    _draftSave = Timer(const Duration(milliseconds: 350), _flushDraft);
  }

  void _flushDraft() {
    _draftSave?.cancel();
    final source = _simulatorSource.text;
    if (source == _lastSavedDraft || _settings == null) return;
    _save((settings) {
      settings.setSimulatorSource(source);
      _lastSavedDraft = source;
    });
  }

  @override
  void dispose() {
    _flushDraft();
    _lifecycle.dispose();
    _simulatorSource.dispose();
    _settings?.close();
    _backend.dispose();
    super.dispose();
  }

  void _toggleTheme() {
    setState(() {
      _themeMode = _themeMode == ThemeMode.dark
          ? ThemeMode.light
          : ThemeMode.dark;
      _save((s) => s.setDark(_themeMode == ThemeMode.dark));
    });
  }

  void _setFontScale(double value) {
    setState(() => _fontScale = value);
  }

  void _saveFontScale(double value) => _save((s) => s.setFontScale(value));

  void _selectPalette(AppPalette palette) {
    setState(() {
      _selectedPalette = palette;
      _save((s) => s.setPalette(palette));
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark =
        _selectedPalette.fixedBrightness == Brightness.dark ||
        (_selectedPalette.fixedBrightness == null &&
            _themeMode == ThemeMode.dark);

    return AppDependenciesScope(
      dependencies: _dependencies,
      child: MaterialApp(
        title: 'LPC1768 Simulator',
        navigatorKey: _navigator,
        locale: Locale(_language ?? 'en'),
        supportedLocales: const [Locale('en'), Locale('fa')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) {
          final media = MediaQuery.of(context);
          return MediaQuery(
            data: media.copyWith(
              textScaler: TextScaler.linear(media.textScaler.scale(_fontScale)),
            ),
            child: LanguageScope(
              change: _switchLanguage,
              remember: _remember,
              child: child!,
            ),
          );
        },
        scaffoldMessengerKey: _messenger,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.buildTheme(palette: _selectedPalette, dark: false),
        darkTheme: AppTheme.buildTheme(palette: _selectedPalette, dark: true),
        themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
        home: _language == null
            ? const LanguageChoice()
            : _BackendShell(
                backend: _backend,
                simulatorSource: _simulatorSource,
                collapsed: _collapsed,
                onCollapse: (value) {
                  _collapsed = value;
                  _save((s) => s.setCollapsed(value));
                },
                onThemeToggle: _toggleTheme,
                isDarkMode: isDark,
                selectedPalette: _selectedPalette,
                onPaletteSelected: _selectPalette,
                fontScale: _fontScale,
                onFontScale: _setFontScale,
                onFontScaleSaved: _saveFontScale,
              ),
      ),
    );
  }
}

class _BackendShell extends StatelessWidget {
  const _BackendShell({
    required this.backend,
    required this.simulatorSource,
    required this.collapsed,
    required this.onCollapse,
    required this.onThemeToggle,
    required this.isDarkMode,
    required this.selectedPalette,
    required this.onPaletteSelected,
    required this.fontScale,
    required this.onFontScale,
    required this.onFontScaleSaved,
  });

  final bool collapsed;
  final ValueChanged<bool> onCollapse;
  final BackendController backend;
  final TextEditingController simulatorSource;

  final VoidCallback onThemeToggle;

  final bool isDarkMode;

  final AppPalette selectedPalette;

  final ValueChanged<AppPalette> onPaletteSelected;
  final double fontScale;
  final ValueChanged<double> onFontScale, onFontScaleSaved;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ListenableBuilder(
          listenable: backend,
          builder: (context, _) => _BackendBanner(backend: backend),
        ),
        Expanded(
          child: DashboardPage(
            initialCollapsed: collapsed,
            onCollapse: onCollapse,
            simulatorSource: simulatorSource,
            onThemeToggle: onThemeToggle,
            isDarkMode: isDarkMode,
            selectedPalette: selectedPalette,
            onPaletteSelected: onPaletteSelected,
            fontScale: fontScale,
            onFontScale: onFontScale,
            onFontScaleSaved: onFontScaleSaved,
          ),
        ),
      ],
    );
  }
}

class _BackendBanner extends StatelessWidget {
  const _BackendBanner({required this.backend});

  final BackendController backend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (backend.isReady) return const SizedBox.shrink();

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
        title: UiText(label),
        subtitle:
            backend.status == BackendStatus.error &&
                backend.processLogs.trim().isNotEmpty
            ? UiText(
                backend.processLogs.trim(),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              )
            : null,
        trailing: TextButton(
          onPressed: backend.isBusy ? null : () => unawaited(backend.start()),
          child: const UiText('Retry'),
        ),
      ),
    );
  }
}
