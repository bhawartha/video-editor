import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../core/constants/app_colors.dart';
import '../../domain/models/project_model.dart';
import '../../data/repositories/project_repository.dart';
import '../../engines/video/video_import_engine.dart';
import '../screens/editor_screen.dart';

class HomeController extends GetxController {
  final ProjectRepository _projectRepository = ProjectRepository();

  final RxList<ProjectModel> projects = <ProjectModel>[].obs;
  final RxBool isLoading = false.obs;
  final RxString statusMessage = ''.obs;

  @override
  void onInit() {
    super.onInit();
    loadProjects();
  }

  Future<void> loadProjects() async {
    isLoading.value = true;
    try {
      final loaded = await _projectRepository.getAllProjects();
      projects.assignAll(loaded);
    } finally {
      isLoading.value = false;
    }
  }

  /// Create a project with an imported video
  Future<void> createProjectFromGallery() async {
    statusMessage.value = 'Selecting video...';
    final file = await VideoImportEngine.pickVideoFile();
    if (file == null) {
      statusMessage.value = '';
      return;
    }

    isLoading.value = true;
    statusMessage.value = 'Analyzing video metadata...';

    try {
      final clip = await VideoImportEngine.extractClipMetadata(file);

      // Determine default aspect ratio based on video dimensions
      ProjectAspectRatio aspect = ProjectAspectRatio.vertical9x16;
      if (clip.width > clip.height) {
        aspect = ProjectAspectRatio.landscape16x9;
      } else if ((clip.width - clip.height).abs() < 50) {
        aspect = ProjectAspectRatio.square1x1;
      }

      final defaultName = 'Project ${projects.length + 1}';
      isLoading.value = false;
      statusMessage.value = '';

      final customName = await _promptProjectName(
        title: 'Name Your Project',
        initialName: defaultName,
        confirmLabel: 'Create',
      );
      if (customName == null) return;

      final newProject = ProjectModel(
        id: 'proj_${DateTime.now().millisecondsSinceEpoch}',
        name: customName,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        aspectRatio: aspect,
        clips: [clip],
      );

      await _projectRepository.saveProject(newProject);
      await loadProjects();

      // Open in Editor
      Get.to(() => EditorScreen(project: newProject));
    } catch (e) {
      Get.snackbar('Import Error', 'Failed to inspect video: $e');
    } finally {
      isLoading.value = false;
      statusMessage.value = '';
    }
  }

  /// Open existing project
  void openProject(ProjectModel project) {
    Get.to(() => EditorScreen(project: project));
  }

  /// Rename existing project
  Future<void> renameProject(ProjectModel project, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    project.name = trimmed;
    await _projectRepository.saveProject(project);
    await loadProjects();
  }

  Future<String?> _promptProjectName({
    required String title,
    required String initialName,
    required String confirmLabel,
  }) async {
    return Get.dialog<String>(
      _ProjectNameDialog(
        title: title,
        initialName: initialName,
        confirmLabel: confirmLabel,
      ),
    );
  }

  /// Delete project
  Future<void> deleteProject(String id) async {
    await _projectRepository.deleteProject(id);
    await loadProjects();
  }
}

class _ProjectNameDialog extends StatefulWidget {
  final String title;
  final String initialName;
  final String confirmLabel;

  const _ProjectNameDialog({
    required this.title,
    required this.initialName,
    required this.confirmLabel,
  });

  @override
  State<_ProjectNameDialog> createState() => _ProjectNameDialogState();
}

class _ProjectNameDialogState extends State<_ProjectNameDialog> {
  late final TextEditingController _textCtrl;

  @override
  void initState() {
    super.initState();
    _textCtrl = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surfaceElevated,
      title: Text(
        widget.title,
        style: const TextStyle(color: AppColors.textPrimary, fontSize: 17),
      ),
      content: TextField(
        controller: _textCtrl,
        autofocus: true,
        style: const TextStyle(color: Colors.white),
        decoration: const InputDecoration(
          hintText: 'Enter project name',
          hintStyle: TextStyle(color: AppColors.textMuted),
        ),
        onSubmitted: (v) {
          final t = v.trim();
          Get.back(result: t.isEmpty ? widget.initialName : t);
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Get.back(result: null),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () {
            final t = _textCtrl.text.trim();
            Get.back(result: t.isEmpty ? widget.initialName : t);
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
          ),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
