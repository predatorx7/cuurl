import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../models/har_model.dart';
import '../models/run_metadata.dart';
import '../models/workspace.dart';

class StorageService {
  static const String _storageKey = 'cuurl_storage_directory';
  static const String _legacyHistoryFile = 'cuurl_history.har';
  static const String _trashDir = '.deleted';

  String? _currentDirectory;

  Future<void> init({String? cliWorkspace}) async {
    final prefs = await SharedPreferences.getInstance();

    if (cliWorkspace != null && cliWorkspace.isNotEmpty) {
      final absPath = p.isAbsolute(cliWorkspace)
          ? p.normalize(cliWorkspace)
          : p.normalize(p.absolute(cliWorkspace));
      if (await Directory(absPath).exists()) {
        _currentDirectory = absPath;
        await prefs.setString(_storageKey, absPath);
        return;
      }
    }

    _currentDirectory = prefs.getString(_storageKey);
    if (_currentDirectory != null &&
        !await Directory(_currentDirectory!).exists()) {
      _currentDirectory = null;
    }

    if (_currentDirectory == null) {
      final docDir = await getApplicationDocumentsDirectory();
      _currentDirectory = p.join(docDir.path, 'cuurl');
      final dir = Directory(_currentDirectory!);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      await prefs.setString(_storageKey, _currentDirectory!);
    }
  }

  String get currentDirectory => _currentDirectory ?? '';

  Future<void> pickDirectory() async {
    String? selectedDirectory = await FilePicker.getDirectoryPath();
    if (selectedDirectory != null) {
      _currentDirectory = selectedDirectory;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, selectedDirectory);
    }
  }

  // ---------- Tree ----------

  Future<WorkspaceFolder> loadTree() async {
    final root = WorkspaceFolder(name: '', relativePath: '');
    if (_currentDirectory == null) return root;
    final dir = Directory(_currentDirectory!);
    if (!await dir.exists()) return root;
    await _walk(dir, root);
    return root;
  }

  Future<void> _walk(Directory dir, WorkspaceFolder parent) async {
    final entities = <FileSystemEntity>[];
    await for (final e in dir.list(followLinks: false)) {
      entities.add(e);
    }
    entities.sort((a, b) {
      final aDir = a is Directory;
      final bDir = b is Directory;
      if (aDir != bDir) return aDir ? -1 : 1;
      return p.basename(a.path).toLowerCase().compareTo(p.basename(b.path).toLowerCase());
    });

    for (final entity in entities) {
      final name = p.basename(entity.path);
      final rel = parent.relativePath.isEmpty ? name : p.join(parent.relativePath, name);
      if (entity is Directory) {
        if (_skipDir(name)) continue;
        final folder = WorkspaceFolder(name: name, relativePath: rel, parent: parent);
        parent.children.add(folder);
        await _walk(entity, folder);
      } else if (entity is File) {
        if (_isRequestFile(name)) {
          try {
            final json = jsonDecode(await entity.readAsString());
            final log = HarLog.fromJson(json);
            if (log.log.entries.isNotEmpty) {
              parent.children.add(WorkspaceRequest(
                name: name,
                relativePath: rel,
                parent: parent,
                entry: log.log.entries.first,
              ));
            }
          } catch (_) {
            // Skip broken files.
          }
        } else if (_isVisibleTextFile(name)) {
          parent.children.add(WorkspaceFile(
            name: name,
            relativePath: rel,
            parent: parent,
            kind: kindForFilename(name),
          ));
        }
      }
    }
  }

  static bool _skipDir(String name) {
    if (name.startsWith('.')) return true;
    if (name == 'node_modules') return true;
    if (name.endsWith('.runs')) return true;
    return false;
  }

  static bool _isRequestFile(String name) {
    if (name == _legacyHistoryFile) return false;
    if (name.endsWith('.bak')) return false;
    return name.toLowerCase().endsWith('.har');
  }

  static bool _isVisibleTextFile(String name) {
    final lower = name.toLowerCase();
    if (lower == '.env' || lower.startsWith('.env.')) return true;
    if (lower.endsWith('.md') || lower.endsWith('.markdown')) return true;
    return false;
  }

  // ---------- Mutations ----------

  Future<void> saveEntry(String relativePath, HarEntry entry) async {
    if (_currentDirectory == null) return;
    final file = File(p.join(_currentDirectory!, relativePath));
    await file.parent.create(recursive: true);
    final log = HarLog(log: HarLogData(entries: [entry]));
    final encoder = JsonEncoder.withIndent('  ');
    await file.writeAsString(encoder.convert(log.toJson()));
  }

  Future<void> createFolder(String relativePath) async {
    if (_currentDirectory == null) return;
    final dir = Directory(p.join(_currentDirectory!, relativePath));
    if (!await dir.exists()) await dir.create(recursive: true);
  }

  Future<String> readTextFile(String relativePath) async {
    if (_currentDirectory == null) return '';
    final file = File(p.join(_currentDirectory!, relativePath));
    if (!await file.exists()) return '';
    return file.readAsString();
  }

  Future<void> writeTextFile(String relativePath, String content) async {
    if (_currentDirectory == null) return;
    final file = File(p.join(_currentDirectory!, relativePath));
    await file.parent.create(recursive: true);
    await file.writeAsString(content);
  }

  bool fileExists(String relativePath) {
    if (_currentDirectory == null) return false;
    return File(p.join(_currentDirectory!, relativePath)).existsSync();
  }

  // ---------- Run history ----------

  String _runsDirFor(String requestRelativePath) =>
      '$requestRelativePath.runs';

  Future<String> writeRun({
    required String requestRelativePath,
    required RunMetadata metadata,
    required String body,
  }) async {
    if (_currentDirectory == null) return '';
    final dir = Directory(
      p.join(_currentDirectory!, _runsDirFor(requestRelativePath)),
    );
    await dir.create(recursive: true);
    final ts = _timestampFilename(metadata.ranAt);
    await File(p.join(dir.path, '$ts.meta.json'))
        .writeAsString(jsonEncode(metadata.toJson()));
    await File(p.join(dir.path, '$ts.body')).writeAsString(body);
    return ts;
  }

  Future<List<RunRecord>> listRuns(String requestRelativePath) async {
    if (_currentDirectory == null) return [];
    final dir = Directory(
      p.join(_currentDirectory!, _runsDirFor(requestRelativePath)),
    );
    if (!await dir.exists()) return [];
    final entries = <File>[];
    await for (final e in dir.list(followLinks: false)) {
      if (e is File && e.path.endsWith('.meta.json')) entries.add(e);
    }
    entries.sort((a, b) => b.path.compareTo(a.path));
    final out = <RunRecord>[];
    for (final f in entries) {
      try {
        final ts = p.basename(f.path).replaceAll('.meta.json', '');
        final meta = RunMetadata.fromJson(jsonDecode(await f.readAsString()));
        out.add(RunRecord(timestamp: ts, metadata: meta));
      } catch (_) {
        // skip unreadable
      }
    }
    return out;
  }

  Future<String> readRunBody(String requestRelativePath, String timestamp) async {
    if (_currentDirectory == null) return '';
    final file = File(p.join(
      _currentDirectory!,
      _runsDirFor(requestRelativePath),
      '$timestamp.body',
    ));
    if (!await file.exists()) return '';
    return file.readAsString();
  }

  /// Walks the workspace gathering every persisted run across all requests.
  /// Returns newest first, capped at [limit] entries.
  Future<List<GlobalRunRecord>> listAllRuns({int limit = 1000}) async {
    if (_currentDirectory == null) return [];
    final root = Directory(_currentDirectory!);
    if (!await root.exists()) return [];
    final out = <GlobalRunRecord>[];
    await _collectRunsRecursive(root, out);
    out.sort((a, b) => b.metadata.ranAt.compareTo(a.metadata.ranAt));
    if (out.length > limit) return out.sublist(0, limit);
    return out;
  }

  Future<void> _collectRunsRecursive(
    Directory dir,
    List<GlobalRunRecord> out,
  ) async {
    final entities = <FileSystemEntity>[];
    try {
      await for (final e in dir.list(followLinks: false)) {
        entities.add(e);
      }
    } catch (_) {
      return;
    }
    for (final entity in entities) {
      if (entity is! Directory) continue;
      final name = p.basename(entity.path);
      if (name.startsWith('.')) continue;
      if (name == 'node_modules') continue;
      if (name.endsWith('.runs')) {
        final requestAbs = entity.path.substring(
          0,
          entity.path.length - '.runs'.length,
        );
        final relative = p.relative(requestAbs, from: _currentDirectory!);
        await _collectRunsInDir(entity, relative, out);
      } else {
        await _collectRunsRecursive(entity, out);
      }
    }
  }

  Future<void> _collectRunsInDir(
    Directory runsDir,
    String requestRelativePath,
    List<GlobalRunRecord> out,
  ) async {
    await for (final f in runsDir.list(followLinks: false)) {
      if (f is! File) continue;
      if (!f.path.endsWith('.meta.json')) continue;
      try {
        final ts = p.basename(f.path).replaceAll('.meta.json', '');
        final meta = RunMetadata.fromJson(jsonDecode(await f.readAsString()));
        out.add(GlobalRunRecord(
          requestRelativePath: requestRelativePath,
          timestamp: ts,
          metadata: meta,
        ));
      } catch (_) {
        // skip
      }
    }
  }

  Future<void> pruneRuns(String requestRelativePath, int keepCount) async {
    if (keepCount < 1) keepCount = 1;
    if (_currentDirectory == null) return;
    final dir = Directory(
      p.join(_currentDirectory!, _runsDirFor(requestRelativePath)),
    );
    if (!await dir.exists()) return;
    final metas = <File>[];
    await for (final e in dir.list(followLinks: false)) {
      if (e is File && e.path.endsWith('.meta.json')) metas.add(e);
    }
    if (metas.length <= keepCount) return;
    metas.sort((a, b) => b.path.compareTo(a.path));
    for (final f in metas.sublist(keepCount)) {
      final ts = p.basename(f.path).replaceAll('.meta.json', '');
      final body = File(p.join(dir.path, '$ts.body'));
      try {
        await f.delete();
        if (await body.exists()) await body.delete();
      } catch (_) {
        // Ignore; try next.
      }
    }
  }

  String _timestampFilename(DateTime when) {
    final d = when.toUtc();
    String two(int v) => v.toString().padLeft(2, '0');
    String three(int v) => v.toString().padLeft(3, '0');
    final stamp =
        '${d.year}${two(d.month)}${two(d.day)}-${two(d.hour)}${two(d.minute)}${two(d.second)}-${three(d.millisecond)}';
    final rand = (d.microsecondsSinceEpoch & 0xffff).toRadixString(16).padLeft(4, '0');
    return '$stamp-$rand';
  }

  /// Moves a file or folder at [relativePath] to `<workspace>/.deleted/<relativePath>`.
  /// If the trash destination already exists, appends a timestamp suffix. For
  /// `.har` files, the matching `.runs` sidecar directory is moved alongside.
  Future<String?> moveToTrash(String relativePath) async {
    if (_currentDirectory == null) return null;
    final src = p.join(_currentDirectory!, relativePath);
    final srcType = await FileSystemEntity.type(src);
    if (srcType == FileSystemEntityType.notFound) return null;

    String dst = p.join(_currentDirectory!, _trashDir, relativePath);
    if (await FileSystemEntity.type(dst) != FileSystemEntityType.notFound) {
      final ext = p.extension(dst);
      final bare = p.join(p.dirname(dst), p.basenameWithoutExtension(dst));
      final stamp = DateTime.now().millisecondsSinceEpoch;
      dst = ext.isEmpty ? '$bare-$stamp' : '$bare-$stamp$ext';
    }
    await Directory(p.dirname(dst)).create(recursive: true);
    if (srcType == FileSystemEntityType.file) {
      await File(src).rename(dst);
    } else if (srcType == FileSystemEntityType.directory) {
      await Directory(src).rename(dst);
    }

    if (relativePath.toLowerCase().endsWith('.har')) {
      final runsSrc = '$src.runs';
      final runsSrcType = await FileSystemEntity.type(runsSrc);
      if (runsSrcType == FileSystemEntityType.directory) {
        final runsDst = '$dst.runs';
        await Directory(p.dirname(runsDst)).create(recursive: true);
        await Directory(runsSrc).rename(runsDst);
      }
    }
    return dst;
  }

  /// Renames a file or folder at [fromRelativePath] to a sibling with
  /// [newBaseName]. Throws [FileSystemException] if the target already exists.
  /// Returns the new relative path, or null if the source wasn't found.
  Future<String?> renameNode(String fromRelativePath, String newBaseName) async {
    if (_currentDirectory == null) return null;
    final src = p.join(_currentDirectory!, fromRelativePath);
    final srcType = await FileSystemEntity.type(src);
    if (srcType == FileSystemEntityType.notFound) return null;

    final parent = p.dirname(fromRelativePath);
    final newRel = (parent.isEmpty || parent == '.')
        ? newBaseName
        : p.join(parent, newBaseName);
    final dst = p.join(_currentDirectory!, newRel);

    if (await FileSystemEntity.type(dst) != FileSystemEntityType.notFound) {
      throw FileSystemException(
        'A file or folder named "$newBaseName" already exists here',
        dst,
      );
    }

    if (srcType == FileSystemEntityType.file) {
      await File(src).rename(dst);
    } else if (srcType == FileSystemEntityType.directory) {
      await Directory(src).rename(dst);
    }

    if (fromRelativePath.toLowerCase().endsWith('.har')) {
      final runsSrc = '$src.runs';
      final runsSrcType = await FileSystemEntity.type(runsSrc);
      if (runsSrcType == FileSystemEntityType.directory) {
        await Directory(runsSrc).rename('$dst.runs');
      }
    }
    return newRel;
  }

  Future<void> revealInFileManager(String relativePath) async {
    if (_currentDirectory == null) return;
    final path = relativePath.isEmpty
        ? _currentDirectory!
        : p.join(_currentDirectory!, relativePath);
    final isDir = await FileSystemEntity.isDirectory(path);
    if (Platform.isMacOS) {
      await Process.start('open', isDir ? [path] : ['-R', path]);
    } else if (Platform.isLinux) {
      final target = isDir ? path : p.dirname(path);
      await Process.start('xdg-open', [target]);
    } else if (Platform.isWindows) {
      if (isDir) {
        await Process.start('explorer', [path]);
      } else {
        await Process.start('explorer', ['/select,$path']);
      }
    }
  }

  // ---------- Legacy migration ----------

  /// If the old single-file history exists, splits it into per-entry files in
  /// the workspace root and renames the legacy file to `.bak`. Returns true if
  /// migration ran.
  Future<bool> migrateLegacyIfPresent() async {
    if (_currentDirectory == null) return false;
    final legacy = File(p.join(_currentDirectory!, _legacyHistoryFile));
    if (!await legacy.exists()) return false;

    HarLog log;
    try {
      log = HarLog.fromJson(jsonDecode(await legacy.readAsString()));
    } catch (_) {
      return false;
    }

    final used = <String>{};
    for (final entry in log.log.entries) {
      String name = suggestFilename(entry.request);
      String candidate = name;
      int i = 2;
      while (used.contains(candidate) ||
          await File(p.join(_currentDirectory!, candidate)).exists()) {
        final bare = p.basenameWithoutExtension(name);
        final ext = p.extension(name);
        candidate = '$bare-$i$ext';
        i++;
      }
      used.add(candidate);
      await saveEntry(candidate, entry);
    }

    await legacy.rename(p.join(_currentDirectory!, '$_legacyHistoryFile.bak'));
    return true;
  }

  /// Builds a safe filename like `get-example-com-users_4f2a1b.har`.
  String suggestFilename(HarRequest request) {
    final uri = Uri.tryParse(request.url);
    String core = 'untitled';
    if (uri != null) {
      final host = uri.host.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-');
      final path = uri.path.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-');
      core = [host, path].where((s) => s.isNotEmpty).join('-');
      core = core.replaceAll(RegExp(r'-+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
      if (core.isEmpty) core = 'untitled';
    }
    final method = request.method.toLowerCase();
    String slug = '$method-$core';
    if (slug.length > 60) slug = slug.substring(0, 60);
    final id = const Uuid().v4().substring(0, 6);
    return '$slug-$id.har';
  }
}
