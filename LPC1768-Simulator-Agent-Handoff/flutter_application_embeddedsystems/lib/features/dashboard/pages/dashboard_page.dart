
import 'package:flutter/material.dart';

import '../../../app/app_palette.dart';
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
  final bool isDarkMode;

  final AppPalette selectedPalette;
  final ValueChanged<AppPalette> onPaletteSelected;

  const DashboardPage({
    super.key,
    required this.onThemeToggle,
    required this.isDarkMode,
    required this.selectedPalette,
    required this.onPaletteSelected,
  });

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  int _selectedIndex = 0;
  bool _isNavigationCollapsed = false;
  ProjectModel? _selectedProject;

  void _selectPage(int index) {
    setState(() => _selectedIndex = index);
  }

  void _openProject(ProjectModel project) {
    setState(() {
      _selectedProject = project;
      _selectedIndex = 1;
    });
  }

  Future<void> _createNewProject() async {
    final repository =
        AppDependenciesScope.of(context).projectRepository;

    final project = await showDialog<ProjectModel>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) =>
          NewProjectDialog(repository: repository),
    );

    if (!mounted || project == null) return;
    _openProject(project);
  }

  void _toggleNavigation() {
    setState(() {
      _isNavigationCollapsed = !_isNavigationCollapsed;
    });
  }

  Widget _buildCurrentPage() {
    switch (_selectedIndex) {
      case 0:
        return _DashboardContent(
          onProjectSelected: _openProject,
          onCreateProject: _createNewProject,
          onOpenWorkspace: () => _selectPage(1),
        );
      case 1:
        return IdeWorkspacePage(project: _selectedProject);
      case 2:
        return const SimulatorPage();
      case 3:
        return const CpuPage();
      case 4:
        return const MemoryPage();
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
        );
      case 8:
        return const _AboutPage();
      default:
        return _DashboardContent(
          onProjectSelected: _openProject,
          onCreateProject: _createNewProject,
          onOpenWorkspace: () => _selectPage(1),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: [
          _NavigationRail(
            selectedIndex: _selectedIndex,
            onPageSelected: _selectPage,
            isCollapsed: _isNavigationCollapsed,
            onToggleCollapse: _toggleNavigation,
          ),
          Expanded(child: _buildCurrentPage()),
        ],
      ),
    );
  }
}

// ============================================================
// NAVIGATION
// ============================================================

class _NavigationRail extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onPageSelected;
  final bool isCollapsed;
  final VoidCallback onToggleCollapse;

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
        border: Border(
          right: BorderSide(
            color: theme.dividerColor,
          ),
        ),
      ),
      child: Column(
        children: [
          // LOGO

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
                        color: colorScheme.primary.withValues(
                          alpha: 0.12,
                        ),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: colorScheme.primary.withValues(
                            alpha: 0.25,
                          ),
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
                          color: colorScheme.primary.withValues(
                            alpha: 0.12,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: colorScheme.primary.withValues(
                              alpha: 0.25,
                            ),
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
                            Text(
                              'LPC1768',
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Simulator',
                              style: theme.textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),

          // COLLAPSE BUTTON

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Tooltip(
              message: isCollapsed
                  ? 'Expand Navigation'
                  : 'Collapse Navigation',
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
                          Text(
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

          // NAV ITEMS

          Expanded(
            child: Column(
              children: [
                _NavItem(
                  icon: Icons.dashboard_rounded,
                  label: 'Dashboard',
                  selected: selectedIndex == 0,
                  collapsed: isCollapsed,
                  onTap: () => onPageSelected(0),
                ),
                _NavItem(
                  icon: Icons.code_rounded,
                  label: 'IDE Workspace',
                  selected: selectedIndex == 1,
                  collapsed: isCollapsed,
                  onTap: () => onPageSelected(1),
                ),
                _NavItem(
                  icon: Icons.play_circle_outline_rounded,
                  label: 'Simulator',
                  selected: selectedIndex == 2,
                  collapsed: isCollapsed,
                  onTap: () => onPageSelected(2),
                ),
                _NavItem(
                  icon: Icons.memory_rounded,
                  label: 'CPU',
                  selected: selectedIndex == 3,
                  collapsed: isCollapsed,
                  onTap: () => onPageSelected(3),
                ),
                _NavItem(
                  icon: Icons.storage_rounded,
                  label: 'Memory',
                  selected: selectedIndex == 4,
                  collapsed: isCollapsed,
                  onTap: () => onPageSelected(4),
                ),
                _NavItem(
                  icon: Icons.developer_board_rounded,
                  label: 'Hardware',
                  selected: selectedIndex == 5,
                  collapsed: isCollapsed,
                  onTap: () => onPageSelected(5),
                ),
                _NavItem(
                  icon: Icons.terminal_rounded,
                  label: 'Logs',
                  selected: selectedIndex == 6,
                  collapsed: isCollapsed,
                  onTap: () => onPageSelected(6),
                ),
                const Spacer(),
                _NavItem(
                  icon: Icons.settings_rounded,
                  label: 'Settings',
                  selected: selectedIndex == 7,
                  collapsed: isCollapsed,
                  onTap: () => onPageSelected(7),
                ),
                _NavItem(
                  icon: Icons.info_outline_rounded,
                  label: 'About',
                  selected: selectedIndex == 8,
                  collapsed: isCollapsed,
                  onTap: () => onPageSelected(8),
                ),
                const SizedBox(height: 10),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// NAV ITEM
// ============================================================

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
      padding: const EdgeInsets.only(
        left: 12,
        right: 12,
        bottom: 4,
      ),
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
            padding: EdgeInsets.symmetric(
              horizontal: collapsed ? 0 : 13,
            ),
            decoration: selected
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: colorScheme.primary.withValues(
                        alpha: 0.15,
                      ),
                    ),
                  )
                : null,
            child: Row(
              mainAxisAlignment: collapsed
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.start,
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: foregroundColor,
                ),
                if (!collapsed) ...[
                  const SizedBox(width: 13),
                  Expanded(
                    child: Text(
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
        message: label,
        waitDuration: const Duration(milliseconds: 250),
        child: item,
      );
    }

    return item;
  }
}

// ============================================================
// DASHBOARD CONTENT
// ============================================================

class _DashboardContent extends StatefulWidget {
  final ValueChanged<ProjectModel> onProjectSelected;
  final VoidCallback onCreateProject;
  final VoidCallback onOpenWorkspace;

  const _DashboardContent({
    required this.onProjectSelected,
    required this.onCreateProject,
    required this.onOpenWorkspace,
  });

  @override
  State<_DashboardContent> createState() =>
      _DashboardContentState();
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
    final repository =
        AppDependenciesScope.of(context).projectRepository;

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

          final designHeight = height < 650
              ? 560.0
              : height < 760
                  ? 620.0
                  : 700.0;

          return Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: width,
                height: designHeight,
                child: _DashboardLayout(
                  compact: width < 950,
                  height: designHeight,
                  projectsFuture: _projectsFuture,
                  onReloadProjects: _reloadProjects,
                  onProjectSelected: widget.onProjectSelected,
                  onCreateProject: widget.onCreateProject,
                  onOpenWorkspace: widget.onOpenWorkspace,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ============================================================
// DASHBOARD LAYOUT
// ============================================================

class _DashboardLayout extends StatelessWidget {
  final bool compact;
  final double height;

  final Future<List<ProjectModel>> projectsFuture;
  final VoidCallback onReloadProjects;
  final ValueChanged<ProjectModel> onProjectSelected;
  final VoidCallback onCreateProject;
  final VoidCallback onOpenWorkspace;

  const _DashboardLayout({
    required this.compact,
    required this.height,
    required this.projectsFuture,
    required this.onReloadProjects,
    required this.onProjectSelected,
    required this.onCreateProject,
    required this.onOpenWorkspace,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final horizontalPadding = compact ? 20.0 : 30.0;

    final verticalPadding = height < 620 ? 14.0 : 24.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        verticalPadding,
        horizontalPadding,
        verticalPadding,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // HEADER

          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'LPC1768 Simulator',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: compact
                          ? theme.textTheme.headlineSmall
                          : theme.textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Offline ARM Cortex-M3 simulation environment',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              const _OnlineStatusBadge(),
            ],
          ),

          const SizedBox(height: 16),

          // QUICK ACTIONS

          Text(
            'Quick Actions',
            style: theme.textTheme.titleMedium,
          ),

          const SizedBox(height: 8),

          SizedBox(
            height: compact ? 92 : 105,
            child: Row(
              children: [
                Expanded(
                  child: _ActionCard(
                    icon: Icons.add_circle_outline_rounded,
                    title: 'New Project',
                    subtitle: 'Create a new embedded project',
                    onTap: onCreateProject,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ActionCard(
                    icon: Icons.upload_file_rounded,
                    title: 'Load Firmware',
                    subtitle: 'Load an ELF firmware image',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ActionCard(
                    icon: Icons.open_in_new_rounded,
                    title: 'Open Workspace',
                    subtitle: 'Open the IDE workspace',
                    onTap: onOpenWorkspace,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // BOTTOM AREA

          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 4,
                  child: _RecentSessionsCard(
                    compact: compact,
                    projectsFuture: projectsFuture,
                    onReload: onReloadProjects,
                    onProjectSelected: onProjectSelected,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  flex: 6,
                  child: _SystemStatusCard(
                    compact: compact,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// ONLINE STATUS
// ============================================================

class _OnlineStatusBadge extends StatelessWidget {
  const _OnlineStatusBadge();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 11,
        vertical: 7,
      ),
      decoration: BoxDecoration(
        color: colorScheme.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(
          color: colorScheme.primary.withValues(alpha: 0.18),
        ),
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
          Text(
            'Offline Ready',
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

// ============================================================
// ACTION CARD
// ============================================================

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
                child: Icon(
                  icon,
                  color: colorScheme.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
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

// ============================================================
// RECENT PROJECTS
// ============================================================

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
            // CARD HEADER

            Row(
              children: [
                Expanded(
                  child: Text(
                    'Recent Projects',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Text(
                  'MOCK',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Refresh projects',
                  onPressed: onReload,
                  icon: const Icon(Icons.refresh_rounded),
                  iconSize: 19,
                ),
              ],
            ),

            const SizedBox(height: 8),

            // PROJECT LIST

            Expanded(
              child: FutureBuilder<List<ProjectModel>>(
                future: projectsFuture,
                builder: (context, snapshot) {
                  // LOADING

                  if (snapshot.connectionState ==
                      ConnectionState.waiting) {
                    return const Center(
                      child: CircularProgressIndicator(),
                    );
                  }

                  // ERROR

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
                          Text(
                            'Could not load projects',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: onReload,
                            child: const Text('Try Again'),
                          ),
                        ],
                      ),
                    );
                  }

                  final projects = snapshot.data ?? [];

                  // EMPTY STATE

                  if (projects.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.folder_open_rounded,
                            size: 34,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(height: 9),
                          Text(
                            'No projects found',
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Create a project to get started',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    );
                  }

                  // PROJECT ITEMS

                  return ListView.separated(
                    itemCount: projects.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: 8),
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
                          border: Border.all(
                            color: theme.dividerColor,
                          ),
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
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall,
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    project.microcontroller,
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

// ============================================================
// SYSTEM STATUS
// ============================================================

class _SystemStatusCard extends StatelessWidget {
  final bool compact;

  const _SystemStatusCard({
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: EdgeInsets.all(compact ? 14 : 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'System Status',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Column(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        const Expanded(
                          child: _StatusCard(
                            icon: Icons.memory_rounded,
                            title: 'CPU',
                            value: 'Ready',
                            status: StatusType.neutral,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: _StatusCard(
                            icon: Icons.play_circle_outline_rounded,
                            title: 'Simulation',
                            value: 'Stopped',
                            status: StatusType.warning,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: Row(
                      children: [
                        const Expanded(
                          child: _StatusCard(
                            icon: Icons.description_outlined,
                            title: 'Firmware',
                            value: 'Not Loaded',
                            status: StatusType.neutral,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: _StatusCard(
                            icon: Icons.developer_board_rounded,
                            title: 'Hardware',
                            value: 'Ready',
                            status: StatusType.neutral,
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

// ============================================================
// STATUS CARD
// ============================================================

enum StatusType {
  neutral,
  success,
  warning,
  error,
}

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
              child: Icon(
                icon,
                size: 17,
                color: statusColor,
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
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

// ============================================================
// SETTINGS
// ============================================================

class _SettingsPage extends StatelessWidget {
  final bool isDarkMode;
  final AppPalette selectedPalette;
  final VoidCallback onThemeToggle;
  final ValueChanged<AppPalette> onPaletteSelected;

  const _SettingsPage({
    required this.isDarkMode,
    required this.selectedPalette,
    required this.onThemeToggle,
    required this.onPaletteSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 900;

          return Padding(
            padding: EdgeInsets.all(compact ? 20 : 30),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Settings',
                  style: compact
                      ? theme.textTheme.headlineSmall
                      : theme.textTheme.headlineMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'Customize your LPC1768 Simulator experience',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 18),
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        child: _SettingsSection(
                          title: 'Appearance',
                          icon: Icons.palette_outlined,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _SettingsTile(
                                icon: isDarkMode
                                    ? Icons.dark_mode_rounded
                                    : Icons.light_mode_rounded,
                                title: 'Interface Mode',
                                subtitle: isDarkMode
                                    ? 'Dark interface'
                                    : 'Light interface',
                                trailing: Switch.adaptive(
                                  value: isDarkMode,
                                  onChanged: (_) => onThemeToggle(),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                'Color Palette',
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: 8),
                              Expanded(
                                child: GridView.count(
                                  crossAxisCount: compact ? 2 : 3,
                                  crossAxisSpacing: 9,
                                  mainAxisSpacing: 9,
                                  children: AppPalette.values
                                      .map(
                                        (palette) => _PaletteCard(
                                          palette: palette,
                                          selected:
                                              palette == selectedPalette,
                                          onTap: () =>
                                              onPaletteSelected(palette),
                                        ),
                                      )
                                      .toList(),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (!compact) ...[
                        const SizedBox(width: 16),
                        Expanded(
                          child: _SettingsSection(
                            title: 'Interface',
                            icon: Icons.tune_rounded,
                            child: Column(
                              children: [
                                _SettingsInfoRow(
                                  title: 'Navigation',
                                  value: 'Collapsible sidebar',
                                ),
                                _SettingsInfoRow(
                                  title: 'Layout',
                                  value: 'Responsive Desktop',
                                ),
                                _SettingsInfoRow(
                                  title: 'Theme',
                                  value: selectedPalette.name,
                                ),
                                _SettingsInfoRow(
                                  title: 'Runtime',
                                  value: 'Offline',
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ============================================================
// SETTINGS SECTION
// ============================================================

class _SettingsSection extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;

  const _SettingsSection({
    required this.title,
    required this.icon,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    icon,
                    color: colorScheme.primary,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 11),
                Text(
                  title,
                  style: theme.textTheme.titleLarge,
                ),
              ],
            ),
            const SizedBox(height: 14),
            Expanded(
              child: child,
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// SETTINGS TILE
// ============================================================

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget trailing;

  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: theme.dividerColor,
        ),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          trailing,
        ],
      ),
    );
  }
}

// ============================================================
// SETTINGS INFO
// ============================================================

class _SettingsInfoRow extends StatelessWidget {
  final String title;
  final String value;

  const _SettingsInfoRow({
    required this.title,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.bodyMedium,
            ),
          ),
          Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// PALETTE CARD
// ============================================================

class _PaletteCard extends StatelessWidget {
  final AppPalette palette;
  final bool selected;
  final VoidCallback onTap;

  const _PaletteCard({
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = palette.primaryColor;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: color.withValues(
              alpha: selected ? 0.13 : 0.06,
            ),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: selected
                  ? color
                  : color.withValues(alpha: 0.18),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      palette.icon,
                      size: 15,
                      color: color,
                    ),
                  ),
                  const Spacer(),
                  if (selected)
                    Icon(
                      Icons.check_circle_rounded,
                      color: color,
                      size: 17,
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                palette.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 1),
              Text(
                palette.description,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// ABOUT
// ============================================================

class _AboutPage extends StatelessWidget {
  const _AboutPage();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 900;

          return Padding(
            padding: EdgeInsets.all(compact ? 20 : 30),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'About',
                  style: compact
                      ? theme.textTheme.headlineSmall
                      : theme.textTheme.headlineMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'LPC1768 Simulator',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 18),
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 68,
                                  height: 68,
                                  decoration: BoxDecoration(
                                    color: colorScheme.primary.withValues(
                                      alpha: 0.12,
                                    ),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: colorScheme.primary.withValues(
                                        alpha: 0.25,
                                      ),
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.memory_rounded,
                                    size: 34,
                                    color: colorScheme.primary,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  'LPC1768 Simulator',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.headlineSmall,
                                ),
                                const SizedBox(height: 7),
                                Text(
                                  'Offline ARM Cortex-M3 simulation environment',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        flex: 6,
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Team',
                                  style: theme.textTheme.titleLarge,
                                ),
                                const SizedBox(height: 12),
                                Expanded(
                                  child: GridView.count(
                                    crossAxisCount: compact ? 1 : 2,
                                    crossAxisSpacing: 10,
                                    mainAxisSpacing: 10,
                                    children: const [
                                      _TeamMemberCard(
                                        name: 'Team Member 1',
                                        role: 'M1',
                                      ),
                                      _TeamMemberCard(
                                        name: 'Team Member 2',
                                        role: 'M2',
                                      ),
                                      _TeamMemberCard(
                                        name: 'Team Member 3',
                                        role: 'M3',
                                      ),
                                      _TeamMemberCard(
                                        name: 'Hasti Shamsini',
                                        role: 'M4 · Flutter Desktop Frontend',
                                      ),
                                      _TeamMemberCard(
                                        name: 'Team Member 5',
                                        role: 'M5',
                                      ),
                                      _TeamMemberCard(
                                        name: 'Team Member 6',
                                        role: 'M6',
                                      ),
                                      _TeamMemberCard(
                                        name: 'Team Member 7',
                                        role: 'M7 · QA / Validation',
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ============================================================
// TEAM MEMBER
// ============================================================

class _TeamMemberCard extends StatelessWidget {
  final String name;
  final String role;

  const _TeamMemberCard({
    required this.name,
    required this.role,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: colorScheme.primary.withValues(alpha: 0.045),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: colorScheme.primary.withValues(alpha: 0.12),
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: colorScheme.primary.withValues(
              alpha: 0.12,
            ),
            child: Icon(
              Icons.person_rounded,
              size: 18,
              color: colorScheme.primary,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(
                  role,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
