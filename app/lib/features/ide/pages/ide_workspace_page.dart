import '../../../app/output_lights.dart';

import 'package:flutter_application_embeddedsystems/app/language.dart';

import '../../../app/app_dependencies.dart';

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../../core/models/project_model.dart';
import '../models/editor_tab_model.dart';
import '../project_sources.dart';
import '../widgets/editor_tabs.dart';

class IdeWorkspacePage extends StatefulWidget {
  final ProjectModel? project;
  final VoidCallback? onOpenFolder;

  const IdeWorkspacePage({super.key, this.project, this.onOpenFolder});

  @override
  State<IdeWorkspacePage> createState() => _IdeWorkspacePageState();
}

class _IdeWorkspacePageState extends State<IdeWorkspacePage> {
  String _compactPanel = 'Editor';

  static const double _editorFontSize = 14;
  static const double _editorLineHeight = 1.6;

  late final _SyntaxHighlightingController _editorController;

  final ScrollController _editorScrollController = ScrollController();
  final ScrollController _lineNumberScrollController = ScrollController();

  bool _isSyncingScroll = false;

  List<_ExplorerNode> _rootNodes = [];
  final Set<String> _expandedFolders = {};

  final List<EditorTabModel> _tabs = [];
  String? _activeTabId;

  String? _selectedExplorerPath;

  final Map<String, Timer> _autoSaveTimers = {};

  bool _isLoading = false;
  bool _isSaving = false;

  String? _fileError;
  String _consoleMessage = '';

  bool get _hasRealProject =>
      widget.project != null && widget.project!.path.trim().isNotEmpty;

  EditorTabModel? get _activeTab {
    if (_activeTabId == null) return null;

    for (final tab in _tabs) {
      if (tab.id == _activeTabId) return tab;
    }

    return null;
  }

  String get _selectedFile => _activeTab?.name ?? '';
  String get _selectedRelativePath => _activeTab?.relativePath ?? '';
  bool get _isDirty => _activeTab?.isDirty ?? false;

  @override
  void initState() {
    super.initState();

    _editorController = _SyntaxHighlightingController(
      text: '',
      language: 'plain',
    );

    _editorScrollController.addListener(_syncLineNumberScroll);

    _initializeWorkspace();
  }

  void _syncLineNumberScroll() {
    if (_isSyncingScroll ||
        !_editorScrollController.hasClients ||
        !_lineNumberScrollController.hasClients) {
      return;
    }

    _isSyncingScroll = true;

    final editorOffset = _editorScrollController.offset;
    final linePosition = _lineNumberScrollController.position;

    final targetOffset = editorOffset.clamp(
      linePosition.minScrollExtent,
      linePosition.maxScrollExtent,
    );

    if ((linePosition.pixels - targetOffset).abs() > 0.5) {
      _lineNumberScrollController.jumpTo(targetOffset);
    }

    _isSyncingScroll = false;
  }

  void _resetEditorScroll() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      if (_editorScrollController.hasClients) {
        _editorScrollController.jumpTo(0);
      }

      if (_lineNumberScrollController.hasClients) {
        _lineNumberScrollController.jumpTo(0);
      }
    });
  }

  @override
  void dispose() {
    for (final timer in _autoSaveTimers.values) {
      timer.cancel();
    }

    _autoSaveTimers.clear();

    _editorScrollController.removeListener(_syncLineNumberScroll);

    _editorController.dispose();
    _editorScrollController.dispose();
    _lineNumberScrollController.dispose();

    super.dispose();
  }

  Future<void> _initializeWorkspace() async {
    if (_hasRealProject) {
      await _loadProjectFiles();
    }
  }

  Future<void> _loadProjectFiles() async {
    if (!_hasRealProject) return;

    setState(() {
      _isLoading = true;
      _fileError = null;
    });

    try {
      final projectDirectory = Directory(widget.project!.path);

      if (!await projectDirectory.exists()) {
        throw Exception('Project directory does not exist.');
      }

      final nodes = await _readDirectory(projectDirectory);

      if (!mounted) return;

      final existingTabs = <EditorTabModel>[];

      for (final tab in _tabs) {
        if (_containsFile(nodes, tab.relativePath)) {
          existingTabs.add(tab);
        }
      }

      setState(() {
        _rootNodes = nodes;

        _expandedFolders
          ..clear()
          ..addAll(_findDirectories(nodes));

        _tabs
          ..clear()
          ..addAll(existingTabs);

        _isLoading = false;

        if (!_tabs.any((tab) => tab.id == _activeTabId)) {
          _activeTabId = _tabs.isNotEmpty ? _tabs.last.id : null;
        }

        _consoleMessage = '[File System] Project files loaded.';
      });

      if (_activeTabId != null) {
        _activateTab(_activeTabId!, updateController: true);
      } else {
        final firstFile = _findMain(nodes) ?? _findFirstFile(nodes);

        if (firstFile != null) {
          await _openRealFile(firstFile);
        } else {
          _editorController.value = TextEditingValue.empty;
          _editorController.language = 'plain';
          _resetEditorScroll();
        }
      }
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _fileError = error.toString();
        _consoleMessage = '[Error] Could not load project files.';
      });
    }
  }

  Future<List<_ExplorerNode>> _readDirectory(Directory directory) async {
    final entities = await directory.list(followLinks: false).toList();

    entities.sort((a, b) {
      final aIsDirectory = a is Directory;
      final bIsDirectory = b is Directory;

      if (aIsDirectory != bIsDirectory) {
        return aIsDirectory ? -1 : 1;
      }

      return p
          .basename(a.path)
          .toLowerCase()
          .compareTo(p.basename(b.path).toLowerCase());
    });

    final nodes = <_ExplorerNode>[];

    for (final entity in entities) {
      final relativePath = p.relative(entity.path, from: widget.project!.path);

      if (entity is Directory) {
        final children = await _readDirectory(entity);

        nodes.add(
          _ExplorerNode(
            name: p.basename(entity.path),
            relativePath: relativePath,
            isDirectory: true,
            children: children,
          ),
        );
      } else if (entity is File) {
        nodes.add(
          _ExplorerNode(
            name: p.basename(entity.path),
            relativePath: relativePath,
          ),
        );
      }
    }

    return nodes;
  }

  List<String> _findDirectories(List<_ExplorerNode> nodes) {
    final result = <String>[];

    for (final node in nodes) {
      if (node.isDirectory) {
        result.add(node.relativePath);
        result.addAll(_findDirectories(node.children));
      }
    }

    return result;
  }

  String? _findMain(List<_ExplorerNode> nodes) {
    for (final node in nodes) {
      if (!node.isDirectory && node.name.toLowerCase() == 'main.c')
        return node.relativePath;
      if (node.isDirectory) {
        final found = _findMain(node.children);
        if (found != null) return found;
      }
    }
    return null;
  }

  String? _findFirstFile(List<_ExplorerNode> nodes) {
    for (final node in nodes) {
      if (!node.isDirectory) return node.relativePath;

      final nestedFile = _findFirstFile(node.children);
      if (nestedFile != null) return nestedFile;
    }

    return null;
  }

  bool _containsFile(List<_ExplorerNode> nodes, String relativePath) {
    for (final node in nodes) {
      if (!node.isDirectory && node.relativePath == relativePath) {
        return true;
      }

      if (node.isDirectory && _containsFile(node.children, relativePath)) {
        return true;
      }
    }

    return false;
  }

  String _languageForFile(String fileName) {
    final extension = p.extension(fileName).toLowerCase();

    if (extension == '.s' || extension == '.asm') return 'assembly';

    if (extension == '.c' ||
        extension == '.h' ||
        extension == '.cpp' ||
        extension == '.hpp') {
      return 'c';
    }

    return 'plain';
  }

  bool _isSupportedTextFile(String fileName) {
    const supportedExtensions = {
      '.c',
      '.h',
      '.cpp',
      '.hpp',
      '.s',
      '.asm',
      '.ld',
      '.txt',
      '.md',
      '.json',
      '.yaml',
      '.yml',
      '.ini',
      '.xml',
      '.py',
      '.dart',
    };

    return supportedExtensions.contains(p.extension(fileName).toLowerCase());
  }

  String _tabIdForPath(String relativePath) {
    return p.normalize(relativePath);
  }

  EditorTabModel? _findTab(String relativePath) {
    final id = _tabIdForPath(relativePath);

    for (final tab in _tabs) {
      if (tab.id == id) return tab;
    }

    return null;
  }

  void _activateTab(String tabId, {bool updateController = true}) {
    EditorTabModel? tab;

    for (final item in _tabs) {
      if (item.id == tabId) {
        tab = item;
        break;
      }
    }

    if (tab == null) return;

    setState(() {
      _activeTabId = tabId;
      _selectedExplorerPath = tab!.relativePath;

      if (updateController) {
        _editorController.language = _languageForFile(tab.relativePath);

        _editorController.value = TextEditingValue(
          text: tab.content,
          selection: TextSelection.collapsed(offset: tab.content.length),
        );
      }
    });

    if (updateController) {
      _resetEditorScroll();
    }
  }

  void _addTab({required String relativePath, required String content}) {
    final existingTab = _findTab(relativePath);

    if (existingTab != null) {
      _activateTab(existingTab.id);
      setState(() => _compactPanel = 'Editor');
      return;
    }

    final tab = EditorTabModel(
      id: _tabIdForPath(relativePath),
      name: p.basename(relativePath),
      relativePath: relativePath,
      content: content,
    );

    setState(() {
      _tabs.add(tab);
      _activeTabId = tab.id;
      _selectedExplorerPath = relativePath;

      _editorController.language = _languageForFile(relativePath);

      _editorController.value = TextEditingValue(
        text: content,
        selection: const TextSelection.collapsed(offset: 0),
      );
    });

    _resetEditorScroll();
  }

  void _onEditorChanged(String content) {
    final tab = _activeTab;
    if (tab == null) return;

    setState(() {
      tab.content = content;
    });

    _scheduleAutoSave(tab);
  }

  void _scheduleAutoSave(EditorTabModel tab) {
    _autoSaveTimers[tab.id]?.cancel();

    _autoSaveTimers[tab.id] = Timer(
      const Duration(milliseconds: 900),
      () async {
        if (!mounted || !tab.isDirty) return;

        if (_isSaving) {
          _scheduleAutoSave(tab);
          return;
        }

        await _saveTab(tab, showMessage: false);
      },
    );
  }

  void _cancelAutoSave(String tabId) {
    _autoSaveTimers[tabId]?.cancel();
    _autoSaveTimers.remove(tabId);
  }

  Future<void> _openRealFile(String relativePath) async {
    final existingTab = _findTab(relativePath);

    if (existingTab != null) {
      _activateTab(existingTab.id);
      setState(() => _compactPanel = 'Editor');
      return;
    }

    if (!_isSupportedTextFile(relativePath)) {
      _showMessage('This file type cannot be opened in the text editor.');
      return;
    }

    try {
      final file = _getSafeProjectFile(relativePath);

      if (!await file.exists()) {
        throw Exception('File does not exist.');
      }

      final content = await file.readAsString();

      if (!mounted) return;

      _addTab(relativePath: relativePath, content: content);

      setState(() {
        _consoleMessage = '[File System] Opened $relativePath';
        _compactPanel = 'Editor';
      });
    } catch (error) {
      _showMessage('Could not open file: $error');
    }
  }

  Future<void> _closeTab(String tabId) async {
    final index = _tabs.indexWhere((tab) => tab.id == tabId);
    if (index == -1) return;

    final tab = _tabs[index];

    if (tab.isDirty) {
      final shouldSave = await _confirmSaveChanges();

      if (shouldSave == null || !mounted) return;

      if (shouldSave) {
        final saved = await _saveTab(tab);
        if (!saved || !mounted) return;
      }
    }

    _cancelAutoSave(tabId);
    if (!mounted) return;

    setState(() {
      final wasActive = _activeTabId == tabId;

      _tabs.removeWhere((item) => item.id == tabId);

      if (wasActive) {
        if (_tabs.isEmpty) {
          _activeTabId = null;
          _editorController.value = TextEditingValue.empty;
          _editorController.language = 'plain';
        } else {
          final nextIndex = index >= _tabs.length ? _tabs.length - 1 : index;

          _activeTabId = _tabs[nextIndex].id;

          final nextTab = _tabs[nextIndex];

          _editorController.language = _languageForFile(nextTab.relativePath);

          _editorController.value = TextEditingValue(
            text: nextTab.content,
            selection: TextSelection.collapsed(offset: nextTab.content.length),
          );
        }
      }
    });

    if (_activeTabId == null || _activeTabId != tabId) {
      _resetEditorScroll();
    }
  }

  File _getSafeProjectFile(String relativePath) {
    final projectPath = p.normalize(p.absolute(widget.project!.path));

    final filePath = p.normalize(p.absolute(p.join(projectPath, relativePath)));

    final relativeCheck = p.relative(filePath, from: projectPath);

    if (relativeCheck == '..' ||
        relativeCheck.startsWith('..${p.separator}') ||
        p.isAbsolute(relativeCheck)) {
      throw Exception('Invalid project file path.');
    }

    return File(filePath);
  }

  Directory _getSafeProjectDirectory(String relativePath) {
    final projectPath = p.normalize(p.absolute(widget.project!.path));

    final directoryPath = p.normalize(
      p.absolute(p.join(projectPath, relativePath)),
    );

    final relativeCheck = p.relative(directoryPath, from: projectPath);

    if (relativeCheck == '..' ||
        relativeCheck.startsWith('..${p.separator}') ||
        p.isAbsolute(relativeCheck)) {
      throw Exception('Invalid project directory path.');
    }

    return Directory(directoryPath);
  }

  Future<bool> _saveCurrentFile() async {
    final tab = _activeTab;
    if (tab == null) return false;

    return _saveTab(tab);
  }

  Future<bool> _saveTab(EditorTabModel tab, {bool showMessage = true}) async {
    if (!tab.isDirty) return true;
    if (_isSaving) return false;

    _isSaving = true;

    if (mounted) setState(() {});

    try {
      if (_hasRealProject) {
        final file = _getSafeProjectFile(tab.relativePath);

        if (!await file.parent.exists()) {
          await file.parent.create(recursive: true);
        }

        await file.writeAsString(tab.content, flush: true);
      }

      if (!mounted) return false;

      setState(() {
        tab.markAsSaved();
        if (showMessage) _consoleMessage = 'Saved ${tab.relativePath}';
      });

      if (showMessage) {
        _showMessage('File saved');
      }

      return true;
    } catch (error) {
      if (!mounted) return false;

      setState(() {
        _consoleMessage = '[Error] Could not save file: $error';
      });

      if (showMessage) {
        _showMessage('Could not save file: $error');
      }

      return false;
    } finally {
      _isSaving = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _createNewFile() async {
    final name = await _showNameDialog(
      title: 'Create New File',
      hint: 'Enter file name (example: main.c)',
      confirmText: 'Create',
    );

    if (name == null || !mounted) return;

    final cleanName = name.trim();

    if (!_isValidItemName(cleanName)) {
      _showMessage('Please enter a valid file name.');
      return;
    }

    final parentPath = _getSelectedParentPath();

    final relativePath = parentPath.isEmpty
        ? cleanName
        : p.join(parentPath, cleanName);

    try {
      if (_hasRealProject) {
        final file = _getSafeProjectFile(relativePath);

        if (await file.exists()) {
          _showMessage('A file with this name already exists.');
          return;
        }

        if (!await file.parent.exists()) {
          await file.parent.create(recursive: true);
        }

        await file.create();
      }

      if (!mounted) return;

      if (parentPath.isNotEmpty) {
        _expandedFolders.add(parentPath);
      }

      setState(() {
        _selectedExplorerPath = relativePath;
        _consoleMessage = '[File System] Created $relativePath';
      });

      if (_hasRealProject) {
        await _refreshExplorer();
      } else {
        setState(() {});
      }

      if (_isSupportedTextFile(relativePath)) {
        if (_hasRealProject) {
          await _openRealFile(relativePath);
        }
      }

      _showMessage('File created successfully.');
    } catch (error) {
      _showMessage('Could not create file: $error');
    }
  }

  Future<void> _createNewFolder() async {
    final name = await _showNameDialog(
      title: 'Create New Folder',
      hint: 'Enter folder name',
      confirmText: 'Create',
    );

    if (name == null || !mounted) return;

    final cleanName = name.trim();

    if (!_isValidItemName(cleanName)) {
      _showMessage('Please enter a valid folder name.');
      return;
    }

    final parentPath = _getSelectedParentPath();

    final relativePath = parentPath.isEmpty
        ? cleanName
        : p.join(parentPath, cleanName);

    try {
      if (_hasRealProject) {
        final directory = _getSafeProjectDirectory(relativePath);

        if (await directory.exists()) {
          _showMessage('A folder with this name already exists.');
          return;
        }

        if (!await directory.parent.exists()) {
          await directory.parent.create(recursive: true);
        }

        await directory.create();
      }

      if (!mounted) return;

      if (parentPath.isNotEmpty) {
        _expandedFolders.add(parentPath);
      }

      _expandedFolders.add(relativePath);

      setState(() {
        _selectedExplorerPath = relativePath;
        _consoleMessage = '[File System] Created folder $relativePath';
      });

      if (_hasRealProject) {
        await _refreshExplorer();
      } else {
        setState(() {});
      }

      _showMessage('Folder created successfully.');
    } catch (error) {
      if (!mounted) return;
      _showMessage('Could not create folder: $error');
    }
  }

  bool _isValidItemName(String name) {
    if (name.isEmpty || name == '.' || name == '..') return false;
    if (name.contains('/') || name.contains('\\')) return false;

    return true;
  }

  String _getSelectedParentPath() {
    final selectedPath = _selectedExplorerPath;

    if (selectedPath == null || selectedPath.isEmpty) return '';

    final selectedNode = _findNode(_rootNodes, selectedPath);

    if (selectedNode != null && selectedNode.isDirectory) {
      return selectedPath;
    }

    final parent = p.dirname(selectedPath);
    return parent == '.' ? '' : parent;
  }

  _ExplorerNode? _findNode(List<_ExplorerNode> nodes, String relativePath) {
    for (final node in nodes) {
      if (node.relativePath == relativePath) return node;

      if (node.isDirectory) {
        final found = _findNode(node.children, relativePath);
        if (found != null) return found;
      }
    }

    return null;
  }

  Future<String?> _showNameDialog({
    required String title,
    required String hint,
    required String confirmText,
  }) async {
    if (!mounted) return null;

    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return _NameInputDialog(
          title: title,
          hint: hint,
          confirmText: confirmText,
        );
      },
    );
  }

  Future<void> _showExplorerContextMenu({
    required String relativePath,
    required String name,
    required bool isDirectory,
    required Offset position,
    bool isRoot = false,
  }) async {
    if (!mounted) return;

    setState(() {
      _selectedExplorerPath = relativePath;
    });

    final screenSize = MediaQuery.of(context).size;

    final selectedAction = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy,
        screenSize.width - position.dx,
        screenSize.height - position.dy,
      ),
      items: [
        const PopupMenuItem<String>(
          value: 'new_file',
          child: Row(
            children: [
              Icon(Icons.note_add_outlined, size: 18),
              SizedBox(width: 10),
              UiText('New File'),
            ],
          ),
        ),
        const PopupMenuItem<String>(
          value: 'new_folder',
          child: Row(
            children: [
              Icon(Icons.create_new_folder_outlined, size: 18),
              SizedBox(width: 10),
              UiText('New Folder'),
            ],
          ),
        ),
        if (!isRoot) ...[
          const PopupMenuDivider(),
          PopupMenuItem<String>(
            value: 'delete',
            child: Row(
              children: [
                Icon(
                  Icons.delete_outline,
                  size: 18,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(width: 10),
                UiText(
                  'Delete "$name"',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ),
          ),
        ],
      ],
    );

    if (!mounted || selectedAction == null) return;

    setState(() {
      _selectedExplorerPath = relativePath;
    });

    switch (selectedAction) {
      case 'new_file':
        await _createNewFile();
        break;
      case 'new_folder':
        await _createNewFolder();
        break;
      case 'delete':
        await _deleteSelectedItem();
        break;
    }
  }

  Future<void> _deleteSelectedItem() async {
    final selectedPath = _selectedExplorerPath;

    if (selectedPath == null || selectedPath.isEmpty) {
      _showMessage('Please select a file or folder first.');
      return;
    }

    final node = _findNode(_rootNodes, selectedPath);

    if (node == null) {
      _showMessage('Selected item was not found.');
      return;
    }

    final confirmed = await _confirmDelete(
      name: node.name,
      isDirectory: node.isDirectory,
    );

    if (confirmed != true || !mounted) return;

    try {
      final relatedTabs = _tabs.where((tab) {
        return tab.relativePath == selectedPath ||
            tab.relativePath.startsWith('$selectedPath/');
      }).toList();

      for (final tab in relatedTabs) {
        if (tab.isDirty) {
          final shouldSave = await _confirmSaveChanges();

          if (shouldSave == null || !mounted) return;

          if (shouldSave) {
            final saved = await _saveTab(tab);
            if (!saved || !mounted) return;
          }
        }
      }

      if (_hasRealProject) {
        if (node.isDirectory) {
          final directory = _getSafeProjectDirectory(selectedPath);

          if (await directory.exists()) {
            await directory.delete(recursive: true);
          }
        } else {
          final file = _getSafeProjectFile(selectedPath);

          if (await file.exists()) {
            await file.delete();
          }
        }
      }

      for (final tab in relatedTabs) {
        _cancelAutoSave(tab.id);
      }

      if (!mounted) return;

      setState(() {
        _tabs.removeWhere((tab) {
          return tab.relativePath == selectedPath ||
              tab.relativePath.startsWith('$selectedPath/');
        });

        if (_activeTabId != null &&
            !_tabs.any((tab) => tab.id == _activeTabId)) {
          _activeTabId = _tabs.isNotEmpty ? _tabs.last.id : null;
        }

        _selectedExplorerPath = null;
        _consoleMessage = '[File System] Deleted $selectedPath';

        if (_activeTab == null) {
          _editorController.value = TextEditingValue.empty;
          _editorController.language = 'plain';
        } else {
          _editorController.language = _languageForFile(
            _activeTab!.relativePath,
          );

          _editorController.value = TextEditingValue(
            text: _activeTab!.content,
            selection: TextSelection.collapsed(
              offset: _activeTab!.content.length,
            ),
          );
        }
      });

      _resetEditorScroll();

      if (_hasRealProject) {
        await _refreshExplorer();
      } else {
        setState(() {});
      }

      _showMessage('Item deleted successfully.');
    } catch (error) {
      _showMessage('Could not delete item: $error');
    }
  }

  Future<bool?> _confirmDelete({
    required String name,
    required bool isDirectory,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const UiText('Confirm Delete'),
          content: UiText(
            isDirectory
                ? 'Are you sure you want to delete the folder "$name" and all its contents?'
                : 'Are you sure you want to delete "$name"?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const UiText('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
                foregroundColor: Theme.of(context).colorScheme.onError,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const UiText('Delete'),
            ),
          ],
        );
      },
    );
  }

  Future<bool?> _confirmSaveChanges() async {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const UiText('Unsaved Changes'),
          content: const UiText(
            'This file has unsaved changes. Do you want to save them?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, null),
              child: const UiText('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const UiText('Discard'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const UiText('Save'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _refreshExplorer() async {
    if (_hasRealProject) {
      await _loadProjectFiles();
    }
  }

  void _toggleFolder(String relativePath) {
    setState(() {
      _selectedExplorerPath = relativePath;

      if (_expandedFolders.contains(relativePath)) {
        _expandedFolders.remove(relativePath);
      } else {
        _expandedFolders.add(relativePath);
      }
    });
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: UiText(message),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  double _left = 265, _right = 245, _bottom = 155;

  Widget _grip(bool vertical, ValueChanged<double> move) {
    final sign = Directionality.of(context) == TextDirection.rtl ? -1.0 : 1.0;
    return MouseRegion(
      key: vertical ? null : const ValueKey('console-resizer'),
      cursor: vertical
          ? SystemMouseCursors.resizeColumn
          : SystemMouseCursors.resizeRow,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragUpdate: vertical
            ? (d) => move(d.delta.dx * sign)
            : null,
        onVerticalDragUpdate: vertical ? null : (d) => move(d.delta.dy),
        child: SizedBox(
          width: vertical ? 14 : null,
          height: vertical ? null : 14,
          child: Center(
            child: Container(
              width: vertical ? 4 : 54,
              height: vertical ? 54 : 4,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.outline,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _workspace(BuildContext context, BoxConstraints bounds) {
    final left = _left.clamp(235.0, bounds.maxWidth * .32);
    final right = _right.clamp(190.0, bounds.maxWidth * .29);
    final bottom = _bottom.clamp(0.0, bounds.maxHeight * .55);
    return Column(
      children: [
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: left, child: _buildExplorer(context)),
              _grip(true, (d) => setState(() => _left = left + d)),
              Expanded(child: _buildEditor(context)),
              if (_inspecting) ...[
                _grip(true, (d) => setState(() => _right = right - d)),
                SizedBox(width: right, child: _buildInspector(context)),
              ],
            ],
          ),
        ),
        _grip(false, (d) => setState(() => _bottom = bottom - d)),
        SizedBox(height: bottom, child: _buildConsole(context)),
      ],
    );
  }

  Widget _compactWorkspace(BuildContext context) {
    return Column(
      children: [
        Wrap(
          spacing: 6,
          children: [
            for (final panel in ['Files', 'Editor', 'Inspector', 'Console'])
              ChoiceChip(
                label: UiText(panel),
                selected: _compactPanel == panel,
                onSelected: (_) => setState(() => _compactPanel = panel),
              ),
          ],
        ),
        Expanded(
          child: switch (_compactPanel) {
            'Files' => _buildExplorer(context),
            'Inspector' => _buildInspector(context),
            'Console' => _buildConsole(context),
            _ => _buildEditor(context),
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: LayoutBuilder(
            builder: (context, bounds) {
              final compact = bounds.maxWidth < 880 || bounds.maxHeight < 525;
              return Column(
                children: [
                  _buildToolbar(context, compact: compact),
                  const SizedBox(height: 6),
                  Expanded(
                    child: compact
                        ? _compactWorkspace(context)
                        : LayoutBuilder(builder: _workspace),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  bool _building = false;
  Map<String, String>? _builtSources;
  String? _builtFirmwareId;

  Future<void> _execute(String cmd) async {
    if (_building) return;
    final backend = AppDependenciesScope.of(context).backend;
    try {
      late final Map<String, dynamic> result;
      if (cmd == 'build' ||
          (cmd == 'run' &&
              _hasRealProject &&
              backend.board.status != 'running')) {
        if (!_hasRealProject) throw StateError('Open a project first.');
        setState(() {
          _building = true;
          _consoleMessage = 'Building project...';
        });
        final files = await projectSources(Directory(widget.project!.path), {
          for (final tab in _tabs) tab.relativePath: tab.content,
        });
        if (!mounted) return;
        final current =
            _builtFirmwareId != null &&
            _builtFirmwareId == backend.board.firmwareId &&
            mapEquals(_builtSources, files);
        Map<String, dynamic>? compiled;
        if (cmd == 'build' || !current) {
          compiled = await backend.compileProject(files);
          _builtSources = files;
          _builtFirmwareId =
              (compiled['state'] as Map?)?['firmwareId'] as String?;
        }
        result = cmd == 'run' ? await backend.control('run') : compiled!;
      } else {
        result = await backend.control(cmd);
      }
      if (mounted) {
        setState(
          () => _consoleMessage =
              (result['diagnostics'] ??
                      result['status'] ??
                      backend.board.status)
                  .toString(),
        );
      }
    } catch (e) {
      if (mounted)
        setState(() {
          _consoleMessage = e.toString();
          _compactPanel = 'Console';
        });
    } finally {
      _building = false;
    }
  }

  bool _inspecting = true;
  Widget _buildToolbar(BuildContext context, {required bool compact}) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (!compact)
              Icon(Icons.memory_rounded, color: theme.colorScheme.primary),
            if (!compact)
              UiText(
                'LPC1768 IDE',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            if (!compact)
              IconButton(
                tooltip: tr(context, 'Toggle inspector'),
                icon: const Icon(Icons.view_sidebar_outlined),
                onPressed: () => setState(() => _inspecting = !_inspecting),
              ),
            _ToolbarButton(
              label: 'Build',
              icon: Icons.build_rounded,
              primary: true,
              onPressed: () => _execute('build'),
            ),
            _ToolbarButton(
              label: 'Run',
              icon: Icons.play_arrow_rounded,
              onPressed: () => _execute('run'),
            ),
            _ToolbarButton(
              label: 'Pause',
              icon: Icons.pause_rounded,
              onPressed: () => _execute('pause'),
            ),
            _ToolbarButton(
              label: 'Reset',
              icon: Icons.restart_alt_rounded,
              onPressed: () => _execute('reset'),
            ),
            if (widget.onOpenFolder != null)
              _ToolbarButton(
                label: 'Open Existing Project',
                icon: Icons.folder_open_rounded,
                onPressed: () async {
                  if (_building || _isSaving) return;
                  for (final tab in _tabs.toList()) {
                    if (tab.isDirty && !await _saveTab(tab)) return;
                  }
                  if (mounted) widget.onOpenFolder!();
                },
              ),
            _ToolbarButton(
              label: _isSaving ? 'Saving...' : 'Save',
              icon: Icons.save_outlined,
              onPressed: _isSaving ? null : _saveCurrentFile,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExplorer(BuildContext context) {
    final theme = Theme.of(context);

    return _Panel(
      title: 'Project Explorer',
      icon: Icons.folder_open_outlined,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: tr(context, 'New File'),
            visualDensity: VisualDensity.compact,
            onPressed: _createNewFile,
            icon: const Icon(Icons.note_add_outlined, size: 18),
          ),
          IconButton(
            tooltip: tr(context, 'New Folder'),
            visualDensity: VisualDensity.compact,
            onPressed: _createNewFolder,
            icon: const Icon(Icons.create_new_folder_outlined, size: 18),
          ),
          IconButton(
            tooltip: tr(context, 'Delete Selected'),
            visualDensity: VisualDensity.compact,
            onPressed:
                _selectedExplorerPath == null || _selectedExplorerPath!.isEmpty
                ? null
                : _deleteSelectedItem,
            icon: const Icon(Icons.delete_outline, size: 18),
          ),
          IconButton(
            tooltip: tr(context, 'Refresh'),
            visualDensity: VisualDensity.compact,
            onPressed: _isLoading ? null : _refreshExplorer,
            icon: const Icon(Icons.refresh, size: 18),
          ),
        ],
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _ExplorerItem(
              name: widget.project?.name ?? 'LPC1768_Project',
              icon: Icons.folder,
              bold: true,
              selected: _selectedExplorerPath == '',
              onTap: () {
                setState(() {
                  _selectedExplorerPath = '';
                });
              },
              onSecondaryTapDown: (details) {
                _showExplorerContextMenu(
                  relativePath: '',
                  name: widget.project?.name ?? 'LPC1768_Project',
                  isDirectory: true,
                  position: details.globalPosition,
                  isRoot: true,
                );
              },
            ),
            const SizedBox(height: 8),
            if (_isLoading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_fileError != null)
              UiText(
                _fileError!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              )
            else if (_rootNodes.isEmpty)
              UiText(
                'This project does not contain any files.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else
              ..._rootNodes.map(_buildExplorerNode),
            const Divider(height: 24),
            UiText('PROJECT FILES', style: theme.textTheme.labelSmall),
            const SizedBox(height: 8),
            UiText(
              _hasRealProject
                  ? 'Select a file to open it. Changes are saved automatically.'
                  : 'Open a project.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExplorerNode(_ExplorerNode node) {
    if (node.isDirectory) {
      final isExpanded = _expandedFolders.contains(node.relativePath);
      final isSelected = _selectedExplorerPath == node.relativePath;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ExplorerFolder(
            name: node.name,
            isExpanded: isExpanded,
            selected: isSelected,
            onTap: () => _toggleFolder(node.relativePath),
            onSecondaryTapDown: (details) {
              _showExplorerContextMenu(
                relativePath: node.relativePath,
                name: node.name,
                isDirectory: true,
                position: details.globalPosition,
              );
            },
          ),
          if (isExpanded)
            ...node.children.map(
              (child) => Padding(
                padding: const EdgeInsets.only(left: 18),
                child: _buildExplorerNode(child),
              ),
            ),
        ],
      );
    }

    final isSelected =
        _selectedExplorerPath == node.relativePath ||
        _selectedRelativePath == node.relativePath;

    return _ExplorerItem(
      name: node.name,
      icon: _iconForFile(node.name),
      selected: isSelected,
      onTap: () {
        setState(() {
          _selectedExplorerPath = node.relativePath;
        });

        if (_hasRealProject) {
          _openRealFile(node.relativePath);
        }
      },
      onSecondaryTapDown: (details) {
        _showExplorerContextMenu(
          relativePath: node.relativePath,
          name: node.name,
          isDirectory: false,
          position: details.globalPosition,
        );
      },
    );
  }

  IconData _iconForFile(String fileName) {
    final extension = p.extension(fileName).toLowerCase();

    switch (extension) {
      case '.c':
      case '.cpp':
      case '.h':
      case '.hpp':
        return Icons.code;
      case '.s':
      case '.asm':
        return Icons.memory_outlined;
      case '.md':
      case '.txt':
        return Icons.article_outlined;
      case '.ld':
        return Icons.settings_outlined;
      default:
        return Icons.description_outlined;
    }
  }

  Widget _buildEditor(BuildContext context) {
    final theme = Theme.of(context);

    return _Panel(
      title: 'Code Editor',
      icon: Icons.code,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EditorTabs(
            tabs: _tabs,
            activeTabId: _activeTabId,
            onTabSelected: (tabId) {
              _activateTab(tabId);
            },
            onTabClosed: (tabId) {
              _closeTab(tabId);
            },
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (_isDirty)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Icon(
                          Icons.circle,
                          size: 9,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    Expanded(
                      child: UiText(
                        _selectedFile.isEmpty
                            ? 'No file selected'
                            : _selectedFile,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (_isSaving)
                      UiText(
                        'Saving...',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Row(
                        textDirection: TextDirection.ltr,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ValueListenableBuilder<TextEditingValue>(
                            valueListenable: _editorController,
                            builder: (context, value, child) {
                              final lineCount =
                                  '\n'.allMatches(value.text).length + 1;

                              final selectionOffset = value
                                  .selection
                                  .extentOffset
                                  .clamp(0, value.text.length);

                              final currentLine =
                                  '\n'
                                      .allMatches(
                                        value.text.substring(
                                          0,
                                          selectionOffset,
                                        ),
                                      )
                                      .length +
                                  1;

                              return Container(
                                width: 48,
                                decoration: BoxDecoration(
                                  color: theme
                                      .colorScheme
                                      .surfaceContainerHighest
                                      .withValues(alpha: 0.5),
                                  border: Border(
                                    right: BorderSide(
                                      color: theme.dividerColor,
                                      width: 0.7,
                                    ),
                                  ),
                                ),
                                child: ScrollConfiguration(
                                  behavior: ScrollConfiguration.of(context)
                                      .copyWith(scrollbars: false),
                                  child: SingleChildScrollView(
                                    controller: _lineNumberScrollController,
                                    physics:
                                        const NeverScrollableScrollPhysics(),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.only(right: 12),
                                      child: Transform.translate(
                                        offset: const Offset(0, -2),
                                        child: Text.rich(
                                          textDirection: TextDirection.ltr,
                                          TextSpan(
                                            children: List.generate(lineCount, (
                                              index,
                                            ) {
                                              final lineNumber = index + 1;
                                              final isCurrentLine =
                                                  lineNumber == currentLine;

                                              return TextSpan(
                                                text: lineNumber == lineCount
                                                    ? '$lineNumber'
                                                    : '$lineNumber\n',
                                                style: TextStyle(
                                                  fontFamily: 'monospace',
                                                  fontSize: _editorFontSize,
                                                  height: _editorLineHeight,
                                                  color: isCurrentLine
                                                      ? theme
                                                            .colorScheme
                                                            .primary
                                                      : theme
                                                            .colorScheme
                                                            .onSurfaceVariant
                                                            .withValues(
                                                              alpha: 0.65,
                                                            ),
                                                  fontWeight: isCurrentLine
                                                      ? FontWeight.bold
                                                      : FontWeight.normal,
                                                ),
                                              );
                                            }),
                                          ),
                                          textAlign: TextAlign.right,
                                          strutStyle: const StrutStyle(
                                            fontFamily: 'monospace',
                                            fontSize: _editorFontSize,
                                            height: _editorLineHeight,
                                            forceStrutHeight: true,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),

                          Expanded(
                            child: Shortcuts(
                              shortcuts: <ShortcutActivator, Intent>{
                                const SingleActivator(
                                  LogicalKeyboardKey.keyA,
                                  control: true,
                                ): const _SelectAllTextIntent(),
                                const SingleActivator(
                                  LogicalKeyboardKey.keyA,
                                  meta: true,
                                ): const _SelectAllTextIntent(),
                              },
                              child: Actions(
                                actions: <Type, Action<Intent>>{
                                  _SelectAllTextIntent:
                                      CallbackAction<_SelectAllTextIntent>(
                                        onInvoke: (intent) {
                                          _editorController
                                              .selection = TextSelection(
                                            baseOffset: 0,
                                            extentOffset:
                                                _editorController.text.length,
                                          );
                                          return null;
                                        },
                                      ),
                                },
                                child: ScrollConfiguration(
                                  behavior:
                                      const _NoAutomaticScrollbarBehavior(),
                                  child: Scrollbar(
                                    controller: _editorScrollController,
                                    thumbVisibility: true,
                                    child: TextField(
                                      textDirection: TextDirection.ltr,
                                      controller: _editorController,
                                      scrollController: _editorScrollController,
                                      onChanged: _onEditorChanged,
                                      enabled: _activeTab != null,
                                      keyboardType: TextInputType.multiline,
                                      textAlignVertical: TextAlignVertical.top,
                                      maxLines: null,
                                      minLines: null,
                                      expands: true,
                                      strutStyle: const StrutStyle(
                                        fontFamily: 'monospace',
                                        fontSize: _editorFontSize,
                                        height: _editorLineHeight,
                                        forceStrutHeight: true,
                                      ),
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            fontFamily: 'monospace',
                                            fontSize: _editorFontSize,
                                            height: _editorLineHeight,
                                            color:
                                                theme.brightness ==
                                                    Brightness.dark
                                                ? const Color(0xFFD4D4D4)
                                                : const Color(0xFF24292F),
                                          ),
                                      cursorColor: theme.colorScheme.primary,
                                      decoration: InputDecoration(
                                        hintText: tr(
                                          context,
                                          'Start writing your code...',
                                        ),
                                        border: InputBorder.none,
                                        enabledBorder: InputBorder.none,
                                        focusedBorder: InputBorder.none,
                                        isDense: true,
                                        contentPadding: EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 12,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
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
  }

  Widget _buildInspector(BuildContext context) {
    final backend = AppDependenciesScope.of(context).backend;
    return ListenableBuilder(
      listenable: backend,
      builder: (context, _) => _Panel(
        title: 'Inspector',
        icon: Icons.memory_outlined,
        child: ListView(
          children: [
            OutputLights(backend.board),
            const Divider(),
            UiText(
              'CPU Registers',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 12),
            _RegisterRow(
              name: 'PC',
              value: backend.board.programCounter ?? 'Unavailable',
            ),

            const Divider(height: 24),
            UiText('Simulation', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 10),
            _StatusItem(label: 'State', value: backend.board.status),
            _StatusItem(
              label: 'Target',
              value: widget.project?.microcontroller ?? 'LPC1768',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConsole(BuildContext context) {
    final theme = Theme.of(context);

    return _Panel(
      title: 'Console',
      icon: Icons.terminal,
      child: SingleChildScrollView(
        child: SelectableText(
          textDirection: TextDirection.ltr,
          tr(context, _consoleMessage),
          style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
        ),
      ),
    );
  }
}

class _NoAutomaticScrollbarBehavior extends MaterialScrollBehavior {
  const _NoAutomaticScrollbarBehavior();

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}

class _SelectAllTextIntent extends Intent {
  const _SelectAllTextIntent();
}

class _ExplorerNode {
  final String name;
  final String relativePath;
  final bool isDirectory;
  final List<_ExplorerNode> children;

  _ExplorerNode({
    required this.name,
    required this.relativePath,
    this.isDirectory = false,
    this.children = const [],
  });
}

class _SyntaxHighlightingController extends TextEditingController {
  String language;

  _SyntaxHighlightingController({super.text, required this.language});

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseStyle = style ?? const TextStyle();

    final colors = {
      'keyword': isDark ? const Color(0xFF569CD6) : const Color(0xFF0000FF),
      'type': isDark ? const Color(0xFF4EC9B0) : const Color(0xFF267F99),
      'string': isDark ? const Color(0xFFCE9178) : const Color(0xFFA31515),
      'comment': isDark ? const Color(0xFF6A9955) : const Color(0xFF008000),
      'number': isDark ? const Color(0xFFB5CEA8) : const Color(0xFF098658),
      'function': isDark ? const Color(0xFFDCDCAA) : const Color(0xFF795E26),
      'preprocessor': isDark
          ? const Color(0xFFC586C0)
          : const Color(0xFFAF00DB),
      'operator': isDark ? const Color(0xFFD4D4D4) : const Color(0xFF383A42),
      'assembly': isDark ? const Color(0xFF569CD6) : const Color(0xFF0000FF),
      'register': isDark ? const Color(0xFF4EC9B0) : const Color(0xFF267F99),
      'label': isDark ? const Color(0xFFDCDCAA) : const Color(0xFF795E26),
    };

    if (language == 'plain') {
      return TextSpan(text: text, style: baseStyle);
    }

    final isAssembly = language == 'assembly';

    final commentPattern = isAssembly ? r';[^\n]*' : r'//[^\n]*|/\*[\s\S]*?\*/';

    final keywordPattern = isAssembly
        ? r'\b(?:MOV|MOVS|MOVW|MOVT|LDR|LDRB|LDRH|STR|STRB|STRH|ADD|ADDS|SUB|SUBS|MUL|UDIV|SDIV|CMP|CMN|TST|AND|ORR|EOR|BIC|LSL|LSR|ASR|ROR|PUSH|POP|BL|BLX|BX|B|BEQ|BNE|BGT|BLT|BGE|BLE|CBZ|CBNZ|NOP|SVC|WFI|CPSID|CPSIE)\b'
        : r'\b(?:if|else|for|while|do|switch|case|break|continue|return|goto|sizeof|typedef|struct|union|enum|const|static|extern|volatile|register|inline|unsigned|signed|auto|restrict|void)\b';

    final typePattern = isAssembly
        ? r'\b(?:R(?:1[0-5]|[0-9])|SP|LR|PC)\b'
        : r'\b(?:int|char|short|long|float|double|bool|_Bool|uint8_t|uint16_t|uint32_t|uint64_t|int8_t|int16_t|int32_t|int64_t|GPIO_TypeDef)\b';

    final specialPattern = isAssembly
        ? r'\b(?:AREA|EXPORT|IMPORT|DCD|DCB|DCW|SPACE|ALIGN|END|EQU|PROC|ENDP|THUMB|CODE|DATA|READONLY|READWRITE)\b'
        : r'^\s*#\s*[A-Za-z_]\w*';

    final stringPattern = r"""(?:"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*')""";

    final patterns = [
      commentPattern,
      stringPattern,
      specialPattern,
      keywordPattern,
      typePattern,
      r'\b0[xX][0-9a-fA-F]+\b|\b\d+(?:\.\d+)?\b',
      if (!isAssembly) r'\b[A-Za-z_]\w*(?=\s*\()',
      if (isAssembly) r'^[A-Za-z_.$][\w.$]*:',
      r'[+\-*/%=!<>&|^~?:]',
    ];

    final regex = RegExp(
      patterns.join('|'),
      multiLine: true,
      caseSensitive: !isAssembly,
    );

    final source = text;
    final spans = <TextSpan>[];
    var currentIndex = 0;

    final commentRegex = RegExp(commentPattern, multiLine: true);
    final stringRegex = RegExp(stringPattern);

    final specialRegex = RegExp(
      specialPattern,
      multiLine: true,
      caseSensitive: !isAssembly,
    );

    final keywordRegex = RegExp(keywordPattern, caseSensitive: !isAssembly);

    final typeRegex = RegExp(typePattern, caseSensitive: !isAssembly);

    for (final match in regex.allMatches(source)) {
      if (match.start > currentIndex) {
        spans.add(
          TextSpan(
            text: source.substring(currentIndex, match.start),
            style: baseStyle,
          ),
        );
      }

      final token = match.group(0)!;
      String category;

      if (commentRegex.hasMatch(token)) {
        category = 'comment';
      } else if (stringRegex.hasMatch(token)) {
        category = 'string';
      } else if (specialRegex.hasMatch(token)) {
        category = isAssembly ? 'assembly' : 'preprocessor';
      } else if (keywordRegex.hasMatch(token)) {
        category = 'keyword';
      } else if (typeRegex.hasMatch(token)) {
        category = isAssembly ? 'register' : 'type';
      } else if (RegExp(r'^[0-9]').hasMatch(token)) {
        category = 'number';
      } else if (isAssembly && RegExp(r':$').hasMatch(token)) {
        category = 'label';
      } else if (!isAssembly && RegExp(r'^[A-Za-z_]').hasMatch(token)) {
        category = 'function';
      } else {
        category = 'operator';
      }

      spans.add(
        TextSpan(
          text: token,
          style: baseStyle.copyWith(color: colors[category]),
        ),
      );

      currentIndex = match.end;
    }

    if (currentIndex < source.length) {
      spans.add(
        TextSpan(text: source.substring(currentIndex), style: baseStyle),
      );
    }

    return TextSpan(style: baseStyle, children: spans);
  }
}

class _Panel extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;
  final Widget? trailing;

  const _Panel({
    required this.title,
    required this.icon,
    required this.child,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: theme.colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: UiText(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            if (trailing != null) ...[
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerLeft, child: trailing!),
            ],
            const SizedBox(height: 12),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

class _ToolbarButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool primary;
  final VoidCallback? onPressed;

  const _ToolbarButton({
    required this.label,
    required this.icon,
    this.primary = false,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return FilledButton.tonalIcon(
      onPressed: onPressed,
      icon: Icon(icon, size: 17),
      label: UiText(label),
      style: FilledButton.styleFrom(
        backgroundColor: primary ? Theme.of(context).colorScheme.primary : null,
        foregroundColor: primary
            ? Theme.of(context).colorScheme.onPrimary
            : null,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
    );
  }
}

class _ExplorerFolder extends StatelessWidget {
  final String name;
  final bool isExpanded;
  final bool selected;
  final VoidCallback onTap;
  final void Function(TapDownDetails)? onSecondaryTapDown;

  const _ExplorerFolder({
    required this.name,
    required this.isExpanded,
    required this.onTap,
    this.selected = false,
    this.onSecondaryTapDown,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onSecondaryTapDown: onSecondaryTapDown,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              decoration: BoxDecoration(
                color: selected
                    ? theme.colorScheme.primary.withValues(alpha: 0.12)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_down_rounded
                        : Icons.keyboard_arrow_right_rounded,
                    size: 19,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    isExpanded ? Icons.folder_open : Icons.folder_outlined,
                    size: 17,
                    color: const Color(0xFFD6A64A),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      name,
                      textDirection: TextDirection.ltr,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.normal,
                        color: selected ? theme.colorScheme.primary : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ExplorerItem extends StatelessWidget {
  final String name;
  final IconData icon;
  final bool selected;
  final bool bold;
  final VoidCallback? onTap;
  final void Function(TapDownDetails)? onSecondaryTapDown;

  const _ExplorerItem({
    required this.name,
    required this.icon,
    this.selected = false,
    this.bold = false,
    this.onTap,
    this.onSecondaryTapDown,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onSecondaryTapDown: onSecondaryTapDown,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              decoration: BoxDecoration(
                color: selected
                    ? theme.colorScheme.primary.withValues(alpha: 0.12)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(
                    icon,
                    size: 17,
                    color: selected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      name,
                      textDirection: TextDirection.ltr,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: bold || selected
                            ? FontWeight.w600
                            : FontWeight.normal,
                        color: selected ? theme.colorScheme.primary : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RegisterRow extends StatelessWidget {
  final String name;
  final String value;

  const _RegisterRow({required this.name, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Text(
              name,
              textDirection: TextDirection.ltr,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: UiText(
              value,
              textAlign: TextAlign.right,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusItem extends StatelessWidget {
  final String label;
  final String value;

  const _StatusItem({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UiText(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 3),
          UiText(
            value,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _NameInputDialog extends StatefulWidget {
  final String title;
  final String hint;
  final String confirmText;

  const _NameInputDialog({
    required this.title,
    required this.hint,
    required this.confirmText,
  });

  @override
  State<_NameInputDialog> createState() => _NameInputDialogState();
}

class _NameInputDialogState extends State<_NameInputDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();

    if (value.isEmpty) return;

    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: UiText(widget.title),
      content: TextField(
        textDirection: TextDirection.ltr,
        controller: _controller,
        autofocus: true,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(
          hintText: tr(context, widget.hint),
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const UiText('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: UiText(widget.confirmText)),
      ],
    );
  }
}
