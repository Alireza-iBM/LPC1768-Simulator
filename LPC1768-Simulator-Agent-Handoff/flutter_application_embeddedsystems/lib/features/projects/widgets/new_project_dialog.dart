
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../core/repositories/project_repository.dart';
import '../../../core/services/project_file_service.dart';

class NewProjectDialog extends StatefulWidget {
  final ProjectRepository repository;

  const NewProjectDialog({
    super.key,
    required this.repository,
  });

  @override
  State<NewProjectDialog> createState() => _NewProjectDialogState();
}

class _NewProjectDialogState extends State<NewProjectDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();

  final _fileService = ProjectFileService();

  String _microcontroller = 'LPC1768';
  String? _parentDirectory;
  bool _isCreating = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _selectDirectory() async {
    final directory = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Select Project Location',
    );

    if (directory != null && mounted) {
      setState(() {
        _parentDirectory = directory;
      });
    }
  }

  Future<void> _createProject() async {
    if (!_formKey.currentState!.validate()) return;

    if (_parentDirectory == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a project location.'),
        ),
      );
      return;
    }

    setState(() => _isCreating = true);

    try {
      final projectPath = await _fileService.createProject(
        parentDirectory: _parentDirectory!,
        projectName: _nameController.text.trim(),
        microcontroller: _microcontroller,
      );

      final project = await widget.repository.createProject(
        name: _nameController.text.trim(),
        path: projectPath,
        microcontroller: _microcontroller,
      );

      if (!mounted) return;
      Navigator.of(context).pop(project);
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not create project: $error'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isCreating = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Create New Project',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                const Text('Configure your embedded project.'),
                const SizedBox(height: 24),

                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Project Name',
                    hintText: 'My Embedded Project',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Enter a project name.';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 16),

                DropdownButtonFormField<String>(
                  value: _microcontroller,
                  decoration: const InputDecoration(
                    labelText: 'Microcontroller',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'LPC1768',
                      child: Text('NXP LPC1768'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _microcontroller = value);
                    }
                  },
                ),

                const SizedBox(height: 16),

                const Text(
                  'Project Location',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),

                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _parentDirectory ?? 'No location selected',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: _isCreating ? null : _selectDirectory,
                      icon: const Icon(Icons.folder_open),
                      label: const Text('Browse'),
                    ),
                  ],
                ),

                const SizedBox(height: 28),

                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _isCreating
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _isCreating ? null : _createProject,
                      child: _isCreating
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                              ),
                            )
                          : const Text('Create Project'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
