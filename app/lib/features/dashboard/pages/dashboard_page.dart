import 'dart:io';

import 'package:flutter_application_embeddedsystems/app/language.dart';
import 'package:file_picker/file_picker.dart';

import '../../../core/repositories/project_repository.dart';

import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../../../app/app_palette.dart';
import '../../../app/community_notice.dart';
import '../../../app/lpc_help.dart';
import '../../../app/team_members.dart';
import '../../../app/user_settings.dart';
import '../../../core/backend/backend_controller.dart';
import '../../../app/app_dependencies.dart';
import '../../../core/models/project_model.dart';

import '../../simulator/pages/simulator_page.dart';
import '../../hardware/pages/hardware_page.dart';
import '../../cpu/pages/cpu_page.dart';
import '../../memory/pages/memory_page.dart';
import '../../logs/pages/logs_page.dart';
import '../../ide/pages/ide_workspace_page.dart';
import '../../projects/widgets/new_project_dialog.dart';

class DashboardPage extends StatefulWidget {
  final VoidCallback onThemeToggle;
  final TextEditingController simulatorSource;
  final bool isDarkMode;

  final AppPalette selectedPalette;
  final ValueChanged<AppPalette> onPaletteSelected;
  final double fontScale;
  final ValueChanged<double> onFontScale, onFontScaleSaved;

  final bool initialCollapsed;
  final ValueChanged<bool>? onCollapse;

  const DashboardPage({
    this.initialCollapsed = false,
    this.onCollapse,
    super.key,
    required this.onThemeToggle,
    required this.simulatorSource,
    required this.isDarkMode,
    required this.selectedPalette,
    required this.onPaletteSelected,
    required this.fontScale,
    required this.onFontScale,
    required this.onFontScaleSaved,
  });

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  int _selectedIndex =
      const {'1', 'eight'}.contains(Platform.environment['LPC_RUN_P129'])
      ? 5
      : 0;
  late bool _isNavigationCollapsed = widget.initialCollapsed;
  ProjectModel? _selectedProject;

  void _selectPage(int index) {
    setState(() => _selectedIndex = index);
  }

  Future<void> _openExisting() async {
    final repo = AppDependenciesScope.of(context).projectRepository;
    try {
      final path = await FilePicker.platform.getDirectoryPath(
        dialogTitle: tr(context, 'Open Existing Project'),
      );
      if (path == null || !mounted) return;
      final project = await openExistingProject(repo, path);
      if (mounted) _openProject(project);
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: UiText('Could not open project: $error')),
        );
    }
  }

  void _openProject(ProjectModel project) {
    LanguageScope.of(context).remember(project);
    setState(() {
      _selectedProject = project;
      _selectedIndex = 1;
    });
  }

  Future<void> _createNewProject() async {
    final repository = AppDependenciesScope.of(context).projectRepository;

    final project = await showDialog<ProjectModel>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => NewProjectDialog(repository: repository),
    );

    if (!mounted || project == null) return;
    _openProject(project);
  }

  void _toggleNavigation() {
    setState(() {
      _isNavigationCollapsed = !_isNavigationCollapsed;
      widget.onCollapse?.call(_isNavigationCollapsed);
    });
  }

  Widget _buildCurrentPage() {
    switch (_selectedIndex) {
      case 0:
        return _DashboardContent(
          onProjectSelected: _openProject,
          onCreateProject: _createNewProject,
          onExisting: _openExisting,
          onOpenWorkspace: () => _selectPage(1),
        );
      case 1:
        return _selectedProject == null
            ? Center(
                child: Wrap(
                  spacing: 12,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _openExisting,
                      icon: const Icon(Icons.folder_open),
                      label: const UiText('Open Existing Project'),
                    ),
                    FilledButton(
                      onPressed: _createNewProject,
                      child: const UiText('Create project'),
                    ),
                  ],
                ),
              )
            : IdeWorkspacePage(
                key: ValueKey(_selectedProject!.path),
                project: _selectedProject,
                onOpenFolder: _openExisting,
              );
      case 3:
        return const DefaultTabController(
          length: 2,
          child: Column(
            children: [
              TabBar(
                tabs: [
                  Tab(child: UiText('CPU')),
                  Tab(child: UiText('Memory')),
                ],
              ),
              Expanded(child: TabBarView(children: [CpuPage(), MemoryPage()])),
            ],
          ),
        );
      case 5:
        return const HardwarePage();
      case 6:
        return const LogsPage();
      case 7:
        return _SettingsPage(
          isDarkMode: widget.isDarkMode,
          selectedPalette: widget.selectedPalette,
          onThemeToggle: widget.onThemeToggle,
          onPaletteSelected: widget.onPaletteSelected,
          fontScale: widget.fontScale,
          onFontScale: widget.onFontScale,
          onFontScaleSaved: widget.onFontScaleSaved,
        );
      case 8:
        return const _AboutPage();
      default:
        return _DashboardContent(
          onProjectSelected: _openProject,
          onCreateProject: _createNewProject,
          onExisting: _openExisting,
          onOpenWorkspace: () => _selectPage(1),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, bounds) {
        final drawer = bounds.maxWidth < 680;
        Widget rail({
          required bool collapsed,
          required ValueChanged<int> select,
        }) => _NavigationRail(
          selectedIndex: _selectedIndex,
          onPageSelected: select,
          isCollapsed: collapsed,
          onToggleCollapse: drawer ? null : _toggleNavigation,
        );
        return Scaffold(
          appBar: drawer
              ? AppBar(
                  toolbarHeight: 44,
                  title: UiText(
                    _destinations
                        .firstWhere((item) => item.$1 == _selectedIndex)
                        .$3,
                  ),
                )
              : null,
          drawer: drawer
              ? Drawer(
                  width: 230,
                  child: Builder(
                    builder: (context) => rail(
                      collapsed: false,
                      select: (index) {
                        Navigator.of(context).pop();
                        _selectPage(index);
                      },
                    ),
                  ),
                )
              : null,
          body: Row(
            children: [
              if (!drawer)
                rail(
                  collapsed: _isNavigationCollapsed || bounds.maxWidth < 980,
                  select: _selectPage,
                ),
              Expanded(
                key: const ValueKey('active-page'),
                child: IndexedStack(
                  index: _selectedIndex == 2 ? 0 : 1,
                  children: [
                    SimulatorPage(sourceController: widget.simulatorSource),
                    if (_selectedIndex == 2)
                      const SizedBox.shrink()
                    else
                      _buildCurrentPage(),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

const _destinations = [
  (0, Icons.dashboard_rounded, 'Dashboard'),
  (1, Icons.code_rounded, 'IDE Workspace'),
  (5, Icons.developer_board_rounded, 'Hardware'),
  (2, Icons.play_circle_outline_rounded, 'Simulator'),
  (3, Icons.memory_rounded, 'CPU & Memory'),
  (6, Icons.terminal_rounded, 'Logs'),
  (7, Icons.settings_rounded, 'Settings'),
  (8, Icons.info_outline_rounded, 'About'),
];

class _NavigationRail extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onPageSelected;
  final bool isCollapsed;
  final VoidCallback? onToggleCollapse;

  const _NavigationRail({
    required this.selectedIndex,
    required this.onPageSelected,
    required this.isCollapsed,
    required this.onToggleCollapse,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final width = isCollapsed ? 76.0 : 230.0;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: width,
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        border: Border(right: BorderSide(color: theme.dividerColor)),
      ),
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              isCollapsed ? 14 : 20,
              20,
              isCollapsed ? 14 : 20,
              16,
            ),
            child: isCollapsed
                ? Center(
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: colorScheme.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: colorScheme.primary.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Icon(
                        Icons.memory_rounded,
                        color: colorScheme.primary,
                        size: 22,
                      ),
                    ),
                  )
                : Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: colorScheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: colorScheme.primary.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Icon(
                          Icons.memory_rounded,
                          color: colorScheme.primary,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            UiText(
                              'LPC1768',
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 2),
                            UiText(
                              'Simulator',
                              style: theme.textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),

          if (onToggleCollapse != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Tooltip(
                message: tr(
                  context,
                  isCollapsed ? 'Expand Navigation' : 'Collapse Navigation',
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: onToggleCollapse,
                    child: SizedBox(
                      height: 38,
                      child: Row(
                        mainAxisAlignment: isCollapsed
                            ? MainAxisAlignment.center
                            : MainAxisAlignment.start,
                        children: [
                          const SizedBox(width: 8),
                          Icon(
                            isCollapsed
                                ? Icons.keyboard_double_arrow_right_rounded
                                : Icons.keyboard_double_arrow_left_rounded,
                            size: 19,
                            color: colorScheme.primary,
                          ),
                          if (!isCollapsed) ...[
                            const SizedBox(width: 10),
                            UiText(
                              'Collapse',
                              style: theme.textTheme.bodyMedium,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

          const SizedBox(height: 8),

          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 10),
              children: [
                for (final (index, icon, label) in _destinations)
                  _NavItem(
                    icon: icon,
                    label: label,
                    selected: selectedIndex == index,
                    collapsed: isCollapsed,
                    onTap: () => onPageSelected(index),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final bool collapsed;
  final VoidCallback? onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    this.selected = false,
    this.collapsed = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final foregroundColor = selected
        ? colorScheme.primary
        : theme.textTheme.bodyMedium?.color;

    Widget item = Padding(
      padding: const EdgeInsets.only(left: 12, right: 12, bottom: 4),
      child: Material(
        color: selected
            ? colorScheme.primary.withValues(alpha: 0.10)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            height: 42,
            padding: EdgeInsets.symmetric(horizontal: collapsed ? 0 : 13),
            decoration: selected
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: colorScheme.primary.withValues(alpha: 0.15),
                    ),
                  )
                : null,
            child: Row(
              mainAxisAlignment: collapsed
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.start,
              children: [
                Icon(icon, size: 20, color: foregroundColor),
                if (!collapsed) ...[
                  const SizedBox(width: 13),
                  Expanded(
                    child: UiText(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: foregroundColor,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    if (collapsed) {
      return Tooltip(
        message: tr(context, label),
        waitDuration: const Duration(milliseconds: 250),
        child: item,
      );
    }

    return item;
  }
}

class _DashboardContent extends StatefulWidget {
  final ValueChanged<ProjectModel> onProjectSelected;
  final VoidCallback onCreateProject;
  final VoidCallback onExisting;
  final VoidCallback onOpenWorkspace;

  const _DashboardContent({
    required this.onProjectSelected,
    required this.onCreateProject,
    required this.onExisting,
    required this.onOpenWorkspace,
  });

  @override
  State<_DashboardContent> createState() => _DashboardContentState();
}

class _DashboardContentState extends State<_DashboardContent> {
  late Future<List<ProjectModel>> _projectsFuture;

  bool _isInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (!_isInitialized) {
      _projectsFuture = _loadProjects();
      _isInitialized = true;
    }
  }

  Future<List<ProjectModel>> _loadProjects() {
    final repository = AppDependenciesScope.of(context).projectRepository;

    return repository.getProjects();
  }

  void _reloadProjects() {
    setState(() {
      _projectsFuture = _loadProjects();
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final height = constraints.maxHeight;

          return _DashboardLayout(
            compact: width < 720,
            height: height,
            projectsFuture: _projectsFuture,
            onReloadProjects: _reloadProjects,
            onProjectSelected: widget.onProjectSelected,
            onCreateProject: widget.onCreateProject,
            onExisting: widget.onExisting,
            onOpenWorkspace: widget.onOpenWorkspace,
          );
        },
      ),
    );
  }
}

class _DashboardLayout extends StatelessWidget {
  final bool compact;
  final double height;

  final Future<List<ProjectModel>> projectsFuture;
  final VoidCallback onReloadProjects;
  final ValueChanged<ProjectModel> onProjectSelected;
  final VoidCallback onCreateProject;
  final VoidCallback onExisting;
  final VoidCallback onOpenWorkspace;

  const _DashboardLayout({
    required this.compact,
    required this.height,
    required this.projectsFuture,
    required this.onReloadProjects,
    required this.onProjectSelected,
    required this.onCreateProject,
    required this.onExisting,
    required this.onOpenWorkspace,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final horizontalPadding = compact ? 20.0 : 30.0;

    final verticalPadding = height < 620 ? 14.0 : 24.0;

    final actions = [
      _ActionCard(
        icon: Icons.add_circle_outline_rounded,
        title: 'New Project',
        subtitle: 'Create a new embedded project',
        onTap: onCreateProject,
      ),
      _ActionCard(
        icon: Icons.folder_open_rounded,
        title: 'Open Existing Project',
        subtitle: 'Choose a project folder',
        onTap: onExisting,
      ),
      _ActionCard(
        icon: Icons.open_in_new_rounded,
        title: 'Open Workspace',
        subtitle: 'Open the IDE workspace',
        onTap: onOpenWorkspace,
      ),
    ];
    final recent = _RecentSessionsCard(
      compact: compact,
      projectsFuture: projectsFuture,
      onReload: onReloadProjects,
      onProjectSelected: onProjectSelected,
    );
    final status = _SystemStatusCard(compact: compact);
    return ListView(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        verticalPadding,
        horizontalPadding,
        verticalPadding,
      ),
      children: [
        Row(
          children: [
            Expanded(
              child: UiText(
                'LPC1768 Simulator',
                style: theme.textTheme.headlineMedium,
              ),
            ),
            if (!compact) const _OnlineStatusBadge(),
          ],
        ),
        const SizedBox(height: 14),
        if (compact)
          for (final action in actions)
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 73),
              child: action,
            )
        else
          SizedBox(
            height: 100,
            child: Row(
              children: [
                for (final action in actions)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: action,
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        if (compact) ...[
          SizedBox(height: 235, child: status),
          SizedBox(height: 220, child: recent),
        ] else
          SizedBox(
            height: (height - 180).clamp(240, 460),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 4, child: recent),
                const SizedBox(width: 14),
                Expanded(flex: 6, child: status),
              ],
            ),
          ),
      ],
    );
  }
}

class _OnlineStatusBadge extends StatelessWidget {
  const _OnlineStatusBadge();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: colorScheme.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: colorScheme.primary.withValues(alpha: 0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: colorScheme.primary,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 7),
          UiText(
            'Desktop',
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  const _ActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: colorScheme.primary, size: 20),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    UiText(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    UiText(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 12,
                color: theme.textTheme.bodyMedium?.color,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentSessionsCard extends StatelessWidget {
  final bool compact;
  final Future<List<ProjectModel>> projectsFuture;
  final VoidCallback onReload;
  final ValueChanged<ProjectModel> onProjectSelected;

  const _RecentSessionsCard({
    required this.compact,
    required this.projectsFuture,
    required this.onReload,
    required this.onProjectSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: EdgeInsets.all(compact ? 14 : 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: UiText(
                    'Recent Projects',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                UiText(
                  'RECENT',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: tr(context, 'Refresh projects'),
                  onPressed: onReload,
                  icon: const Icon(Icons.refresh_rounded),
                  iconSize: 19,
                ),
              ],
            ),

            const SizedBox(height: 8),

            Expanded(
              child: FutureBuilder<List<ProjectModel>>(
                future: projectsFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  if (snapshot.hasError) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            color: colorScheme.error,
                            size: 30,
                          ),
                          const SizedBox(height: 8),
                          UiText(
                            'Could not load projects',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: onReload,
                            child: const UiText('Try Again'),
                          ),
                        ],
                      ),
                    );
                  }

                  final projects = snapshot.data ?? [];

                  if (projects.isEmpty) {
                    return const Center(
                      child: UiText(
                        'No recent projects',
                        textAlign: TextAlign.center,
                      ),
                    );
                  }
                  return ListView.separated(
                    itemCount: projects.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final project = projects[index];

                      return Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => onProjectSelected(project),
                          child: Container(
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: colorScheme.primary.withValues(
                                alpha: 0.045,
                              ),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: theme.dividerColor),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: colorScheme.primary.withValues(
                                      alpha: 0.10,
                                    ),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    Icons.folder_rounded,
                                    color: colorScheme.primary,
                                    size: 19,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        project.name,
                                        textDirection: TextDirection.ltr,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleSmall,
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        project.path,
                                        textDirection: TextDirection.ltr,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: colorScheme.primary,
                                  size: 20,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SystemStatusCard extends StatelessWidget {
  final bool compact;

  const _SystemStatusCard({required this.compact});

  @override
  Widget build(BuildContext context) {
    final backend = AppDependenciesScope.of(context).backend;
    return ListenableBuilder(
      listenable: backend,
      builder: (context, _) => _buildStatus(context, backend),
    );
  }

  Widget _buildStatus(BuildContext context, BackendController backend) {
    final theme = Theme.of(context);
    final board = backend.board;
    final ready = backend.isReady;

    final (simulation, simulationStatus) = switch (board.status) {
      'running' => ('Running', StatusType.success),
      'paused' => ('Paused', StatusType.warning),
      'error' => ('Error', StatusType.error),
      _ => (ready ? 'Stopped' : 'Unavailable', StatusType.warning),
    };

    final (firmware, firmwareStatus) = !ready
        ? ('Unavailable', StatusType.neutral)
        : board.loaded
        ? (board.firmwareName ?? 'Loaded', StatusType.success)
        : ('Not Loaded', StatusType.neutral);

    return Card(
      child: Padding(
        padding: EdgeInsets.all(compact ? 14 : 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            UiText('System Status', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Expanded(
              child: Column(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(
                          child: _StatusCard(
                            icon: Icons.memory_rounded,
                            title: 'CPU',
                            value: ready ? 'Ready' : 'Unavailable',
                            status: ready
                                ? StatusType.neutral
                                : StatusType.error,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _StatusCard(
                            icon: Icons.play_circle_outline_rounded,
                            title: 'Simulation',
                            value: simulation,
                            status: simulationStatus,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(
                          child: _StatusCard(
                            icon: Icons.description_outlined,
                            title: 'Firmware',
                            value: firmware,
                            status: firmwareStatus,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _StatusCard(
                            icon: Icons.developer_board_rounded,
                            title: 'Hardware',
                            value: ready
                                ? (board.boardModel?.toLowerCase() == 'om11043'
                                      ? 'NXP LPC1768'
                                      : board.boardModel?.toUpperCase() ??
                                            'Ready')
                                : 'Unavailable',
                            status: ready
                                ? StatusType.neutral
                                : StatusType.error,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum StatusType { neutral, success, warning, error }

class _StatusCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final StatusType status;

  const _StatusCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.status,
  });

  Color _statusColor(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    switch (status) {
      case StatusType.success:
        return const Color(0xFF22C55E);
      case StatusType.warning:
        return const Color(0xFFF59E0B);
      case StatusType.error:
        return colorScheme.error;
      case StatusType.neutral:
        return colorScheme.primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColor = _statusColor(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 17, color: statusColor),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  UiText(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 2),
                  UiText(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                ],
              ),
            ),
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: statusColor,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsPage extends StatelessWidget {
  const _SettingsPage({
    required this.isDarkMode,
    required this.selectedPalette,
    required this.onThemeToggle,
    required this.onPaletteSelected,
    required this.fontScale,
    required this.onFontScale,
    required this.onFontScaleSaved,
  });

  final bool isDarkMode;
  final AppPalette selectedPalette;
  final VoidCallback onThemeToggle;
  final ValueChanged<AppPalette> onPaletteSelected;
  final double fontScale;
  final ValueChanged<double> onFontScale, onFontScaleSaved;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Wrap(
          spacing: 16,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            UiText('Settings', style: theme.textTheme.headlineMedium),
            const LanguagePicker(),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                UiText('Appearance', style: theme.textTheme.titleLarge),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const UiText('Dark interface'),
                  value: isDarkMode,
                  onChanged: selectedPalette.fixedBrightness == null
                      ? (_) => onThemeToggle()
                      : null,
                ),
                UiText('Color Palette', style: theme.textTheme.titleMedium),
                const SizedBox(height: 6),
                if (MediaQuery.sizeOf(context).width < 680)
                  DropdownButton<AppPalette>(
                    key: const ValueKey('palette-picker'),
                    value: selectedPalette,
                    items: [
                      for (final palette in AppPalette.values)
                        DropdownMenuItem(
                          value: palette,
                          child: UiText(palette.label),
                        ),
                    ],
                    onChanged: (value) => onPaletteSelected(value!),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final palette in AppPalette.values)
                        ChoiceChip(
                          label: UiText(palette.label),
                          avatar: Icon(
                            palette.icon,
                            color: palette.fixedBrightness == null
                                ? palette.accent(isDarkMode)
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                          selected: selectedPalette == palette,
                          onSelected: (_) => onPaletteSelected(palette),
                        ),
                    ],
                  ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    UiText('Font size', style: theme.textTheme.titleMedium),
                    Text('${(fontScale * 100).round()}%'),
                    TextButton(
                      onPressed: fontScale == 1
                          ? null
                          : () {
                              onFontScale(1);
                              onFontScaleSaved(1);
                            },
                      child: const UiText('Reset font size'),
                    ),
                  ],
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Slider(
                    value: fontScale,
                    min: minFontScale,
                    max: maxFontScale,
                    divisions: 10,
                    label: '${(fontScale * 100).round()}%',
                    semanticFormatterCallback: (v) => '${(v * 100).round()}%',
                    onChanged: onFontScale,
                    onChangeEnd: onFontScaleSaved,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        LpcHelpCard(settings: AppDependenciesScope.of(context).settings),
      ],
    );
  }
}

class _AboutPage extends StatelessWidget {
  const _AboutPage();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, bounds) {
        final columns = bounds.maxWidth >= 900
            ? 3
            : bounds.maxWidth >= 540
            ? 2
            : 1;
        final cards = <Widget>[
          for (final member in teamMembers)
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    UiText(member.name, style: theme.textTheme.titleMedium),
                    UiText(member.role, style: theme.textTheme.titleSmall),
                    if (member.responsibilities.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      UiText(member.responsibilities),
                    ],
                    if (member.technologies.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final technology in member.technologies)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.secondaryContainer,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                technology,
                                textDirection: TextDirection.ltr,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSecondaryContainer,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 6),
                    if (member.email.isNotEmpty)
                      ContactLink(
                        label: member.email,
                        address: member.email,
                        url: Uri(scheme: 'mailto', path: member.email),
                        icon: FontAwesomeIcons.envelope,
                      ),
                    if (member.github.isNotEmpty)
                      ContactLink(
                        label: member.github,
                        address: Uri.https(
                          'github.com',
                          member.github,
                        ).toString(),
                        url: Uri.https('github.com', member.github),
                        icon: FontAwesomeIcons.github,
                      ),
                  ],
                ),
              ),
            ),
          const CommunityLinksCard(),
        ];
        return ListView(
          key: const ValueKey('about-content'),
          padding: const EdgeInsets.all(20),
          children: [
            UiText('About', style: theme.textTheme.headlineMedium),
            const SizedBox(height: 8),
            const UiText('LPC1768 Simulator'),
            const UiText('Offline ARM Cortex-M3 simulation environment'),
            const SizedBox(height: 8),
            const Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                UiText('Version 1.0.0'),
                UiText('Build season · Fall 2026'),
              ],
            ),
            const SizedBox(height: 18),
            UiText('Team', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Column(
              children: [
                for (var start = 0; start < cards.length; start += columns)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var column = 0; column < columns; column++) ...[
                            if (column > 0) const SizedBox(width: 10),
                            Expanded(
                              child: start + column < cards.length
                                  ? cards[start + column]
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}
