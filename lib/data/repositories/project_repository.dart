import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import '../../domain/models/project_model.dart';

class ProjectRepository {
  static const String _projectsDirName = 'projects';

  Future<Directory> _getProjectsDirectory() async {
    final docsDir = await getApplicationDocumentsDirectory();
    final projectsDir = Directory('${docsDir.path}${Platform.pathSeparator}$_projectsDirName');
    if (!await projectsDir.exists()) {
      await projectsDir.create(recursive: true);
    }
    return projectsDir;
  }

  /// Save project to JSON file
  Future<void> saveProject(ProjectModel project) async {
    project.updatedAt = DateTime.now();
    final dir = await _getProjectsDirectory();
    final file = File('${dir.path}${Platform.pathSeparator}${project.id}.json');
    final jsonStr = jsonEncode(project.toJson());
    await file.writeAsString(jsonStr, flush: true);
  }

  /// Load all saved projects sorted by most recently updated
  Future<List<ProjectModel>> getAllProjects() async {
    final dir = await _getProjectsDirectory();
    final List<ProjectModel> projects = [];

    if (!await dir.exists()) return projects;

    final files = dir.listSync().whereType<File>().where((f) => f.path.endsWith('.json'));

    for (final file in files) {
      try {
        final content = await file.readAsString();
        final Map<String, dynamic> data = jsonDecode(content);
        projects.add(ProjectModel.fromJson(data));
      } catch (e) {
        // Ignore corrupted file or log
      }
    }

    projects.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return projects;
  }

  /// Load project by ID
  Future<ProjectModel?> getProjectById(String id) async {
    final dir = await _getProjectsDirectory();
    final file = File('${dir.path}${Platform.pathSeparator}$id.json');
    if (!await file.exists()) return null;

    try {
      final content = await file.readAsString();
      final Map<String, dynamic> data = jsonDecode(content);
      return ProjectModel.fromJson(data);
    } catch (_) {
      return null;
    }
  }

  /// Delete project
  Future<void> deleteProject(String id) async {
    final dir = await _getProjectsDirectory();
    final file = File('${dir.path}${Platform.pathSeparator}$id.json');
    if (await file.exists()) {
      await file.delete();
    }
  }
}
