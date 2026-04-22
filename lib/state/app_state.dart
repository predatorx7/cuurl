import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../models/har_model.dart';
import '../models/run_metadata.dart';
import '../models/workspace.dart';
import '../services/curl_parser.dart';
import '../services/curl_service.dart';
import '../services/env_service.dart';
import '../services/settings_service.dart';
import '../services/storage_service.dart';

/// UI-side run record that is not persisted in HAR.
class RunState {
  String responseBody;
  String console;
  int exitCode;
  Duration elapsed;
  bool isRunning;
  DateTime? ranAt;
  int bytesReceived;
  int? contentLength;

  RunState({
    this.responseBody = '',
    this.console = '',
    this.exitCode = 0,
    this.elapsed = Duration.zero,
    this.isRunning = false,
    this.ranAt,
    this.bytesReceived = 0,
    this.contentLength,
  });
}

sealed class TabItem {
  final String id;
  TabItem({required this.id});
}

class RequestTabItem extends TabItem {
  HarEntry entry;
  /// Relative path (from workspace root) to this tab's backing `.har` file.
  String? sourcePath;
  String? workingDir;
  RunState run = RunState();

  /// Past runs on disk, newest first. Loaded lazily after the tab is opened.
  List<RunRecord> runsHistory = [];
  /// If non-null, the response pane shows this past run instead of the latest.
  RunView? viewedRun;

  RequestTabItem({
    required super.id,
    required this.entry,
    this.sourcePath,
    this.workingDir,
  });
}

enum MarkdownViewMode { edit, split, preview }

class MarkdownTabItem extends TabItem {
  /// Relative path of the `.md` file in the workspace.
  String sourcePath;
  String content;
  bool dirty;
  MarkdownViewMode viewMode;

  MarkdownTabItem({
    required super.id,
    required this.sourcePath,
    this.content = '',
    this.dirty = false,
    this.viewMode = MarkdownViewMode.split,
  });
}

class RunView {
  final String timestamp;
  final RunMetadata metadata;
  final String body;

  RunView({
    required this.timestamp,
    required this.metadata,
    required this.body,
  });
}

class TabPane {
  final String id;
  final List<TabItem> tabs;
  String? activeTabId;

  TabPane({String? id, List<TabItem>? tabs, this.activeTabId})
      : id = id ?? const Uuid().v4(),
        tabs = tabs ?? [];
}

class AppState extends ChangeNotifier {
  AppState({
    required this.storage,
    required this.curl,
    required this.env,
    required this.settings,
  });

  final StorageService storage;
  final CurlService curl;
  final EnvService env;
  final SettingsService settings;

  WorkspaceFolder _root = WorkspaceFolder(name: '', relativePath: '');
  WorkspaceFolder get root => _root;

  final List<TabPane> _panes = [TabPane()];
  List<TabPane> get panes => List.unmodifiable(_panes);

  int _focusedPaneIndex = 0;
  int get focusedPaneIndex => _focusedPaneIndex;
  TabPane get focusedPane => _panes[_focusedPaneIndex];

  /// Flat list of every open tab across panes; primarily used by things that
  /// ask "is this file open anywhere?".
  List<TabItem> get tabs =>
      _panes.expand((p) => p.tabs).toList(growable: false);

  String? get activeTabId => focusedPane.activeTabId;
  TabItem? get activeTab {
    final id = focusedPane.activeTabId;
    if (id == null) return null;
    for (final pane in _panes) {
      for (final t in pane.tabs) {
        if (t.id == id) return t;
      }
    }
    return null;
  }

  RequestTabItem? get activeRequestTab {
    final t = activeTab;
    return t is RequestTabItem ? t : null;
  }

  MarkdownTabItem? get activeMarkdownTab {
    final t = activeTab;
    return t is MarkdownTabItem ? t : null;
  }

  int? _paneIndexOfTab(String id) {
    for (var i = 0; i < _panes.length; i++) {
      if (_panes[i].tabs.any((t) => t.id == id)) return i;
    }
    return null;
  }

  void _addTabToFocusedPane(TabItem tab) {
    focusedPane.tabs.add(tab);
    focusedPane.activeTabId = tab.id;
  }

  void focusPane(int index) {
    if (index < 0 || index >= _panes.length) return;
    if (_focusedPaneIndex == index) return;
    _focusedPaneIndex = index;
    notifyListeners();
  }

  /// Relative path of the selected sidebar node (folder or request). New
  /// items are created inside this folder (or its parent, if it's a request).
  String? _selectedPath;
  String? get selectedPath => _selectedPath;

  void selectNode(String? relativePath) {
    if (_selectedPath == relativePath) return;
    _selectedPath = relativePath;
    notifyListeners();
  }

  // ---------- Lifecycle ----------

  Future<void> load() async {
    await storage.migrateLegacyIfPresent();
    _root = await storage.loadTree();
    final first = _firstRequest(_root);
    if (first != null) {
      _openRequestInNewTab(first);
      notifyListeners();
      await _hydrateRunsForActive();
    } else {
      // Empty workspace — leave the pane blank so the UI can show its empty
      // state instead of littering the disk with an untitled placeholder.
      notifyListeners();
    }
  }

  Future<void> _reloadTree() async {
    _root = await storage.loadTree();
  }

  /// Rescans the workspace from disk. Drops tabs whose file has been deleted
  /// externally, re-syncs the request entry on disk into open request tabs,
  /// and reloads markdown content (skipping tabs with unsaved edits).
  Future<void> refreshWorkspace() async {
    await _reloadTree();
    for (final pane in _panes) {
      pane.tabs.removeWhere((t) {
        final src = _sourcePathOf(t);
        if (src == null) return false;
        return !storage.fileExists(src);
      });
    }
    for (final t in tabs) {
      if (t is RequestTabItem && t.sourcePath != null) {
        final node = findNodeByPath(_root, t.sourcePath!);
        if (node is WorkspaceRequest) {
          t.entry = node.entry;
          t.runsHistory = await storage.listRuns(t.sourcePath!);
        }
      }
      if (t is MarkdownTabItem && !t.dirty) {
        t.content = await storage.readTextFile(t.sourcePath);
      }
    }
    // Drop empty panes (but keep at least one).
    for (var i = _panes.length - 1; i >= 0; i--) {
      if (_panes[i].tabs.isEmpty && _panes.length > 1) {
        _panes.removeAt(i);
        if (_focusedPaneIndex >= _panes.length) {
          _focusedPaneIndex = _panes.length - 1;
        }
      }
    }
    for (final pane in _panes) {
      if (pane.activeTabId != null &&
          !pane.tabs.any((t) => t.id == pane.activeTabId)) {
        pane.activeTabId = pane.tabs.isEmpty ? null : pane.tabs.first.id;
      }
    }
    notifyListeners();
  }

  WorkspaceRequest? _firstRequest(WorkspaceFolder folder) {
    for (final c in folder.children) {
      if (c is WorkspaceRequest) return c;
      if (c is WorkspaceFolder) {
        final r = _firstRequest(c);
        if (r != null) return r;
      }
    }
    return null;
  }

  String _insertionFolder() {
    final sel = _selectedPath;
    if (sel == null || sel.isEmpty) return '';
    final node = findNodeByPath(_root, sel);
    if (node is WorkspaceFolder) return node.relativePath;
    if (node is WorkspaceRequest) return node.parent?.relativePath ?? '';
    return '';
  }

  // ---------- Tabs ----------

  Future<void> newRequestTab({HarRequest? seed}) async {
    final request = seed ?? HarRequest(method: 'GET', url: '');
    final entry = HarEntry(
      startedDateTime: DateTime.now().toUtc().toIso8601String(),
      request: request,
    );
    final folder = _insertionFolder();
    final filename = storage.suggestFilename(request);
    final relPath = folder.isEmpty ? filename : p.join(folder, filename);
    await storage.saveEntry(relPath, entry);
    await _reloadTree();
    final node = findNodeByPath(_root, relPath);
    if (node is WorkspaceRequest) {
      _openRequestInNewTab(node);
      _selectedPath = node.relativePath;
    }
    notifyListeners();
  }

  void openRequest(WorkspaceRequest node) {
    // Prefer an existing tab already pinned to this path; focus its pane.
    for (var i = 0; i < _panes.length; i++) {
      final match = _panes[i]
          .tabs
          .whereType<RequestTabItem>()
          .where((t) => t.sourcePath == node.relativePath)
          .toList();
      if (match.isNotEmpty) {
        _focusedPaneIndex = i;
        _panes[i].activeTabId = match.first.id;
        _selectedPath = node.relativePath;
        notifyListeners();
        _hydrateRunsForActive();
        return;
      }
    }
    _openRequestInNewTab(node);
    _selectedPath = node.relativePath;
    notifyListeners();
    _hydrateRunsForActive();
  }

  void _openRequestInNewTab(WorkspaceRequest node) {
    final tab = RequestTabItem(
      id: const Uuid().v4(),
      entry: node.entry,
      sourcePath: node.relativePath,
      workingDir: storage.currentDirectory.isNotEmpty ? storage.currentDirectory : null,
    );
    final inline = node.entry.response?.content.text ?? '';
    if (inline.isNotEmpty) {
      tab.run.responseBody = inline;
    }
    _addTabToFocusedPane(tab);
  }

  Future<void> openMarkdown(WorkspaceFile node) async {
    for (var i = 0; i < _panes.length; i++) {
      final match = _panes[i]
          .tabs
          .whereType<MarkdownTabItem>()
          .where((t) => t.sourcePath == node.relativePath)
          .toList();
      if (match.isNotEmpty) {
        _focusedPaneIndex = i;
        _panes[i].activeTabId = match.first.id;
        _selectedPath = node.relativePath;
        notifyListeners();
        return;
      }
    }
    final content = await storage.readTextFile(node.relativePath);
    final tab = MarkdownTabItem(
      id: const Uuid().v4(),
      sourcePath: node.relativePath,
      content: content,
    );
    _addTabToFocusedPane(tab);
    _selectedPath = node.relativePath;
    notifyListeners();
  }

  void setMarkdownContent(String content) {
    final t = activeMarkdownTab;
    if (t == null) return;
    if (t.content == content) return;
    t.content = content;
    t.dirty = true;
    notifyListeners();
    _persistMarkdownDebounced(t);
  }

  void setMarkdownViewMode(MarkdownViewMode mode) {
    final t = activeMarkdownTab;
    if (t == null || t.viewMode == mode) return;
    t.viewMode = mode;
    notifyListeners();
  }

  Future<void> _persistMarkdownDebounced(MarkdownTabItem tab) async {
    final captured = tab.content;
    // Simple: always write. Could throttle but md files are small.
    await storage.writeTextFile(tab.sourcePath, captured);
    if (tab.content == captured) {
      tab.dirty = false;
      notifyListeners();
    }
  }

  Future<void> _hydrateRunsForActive() async {
    final t = activeRequestTab;
    if (t == null || t.sourcePath == null) return;
    final history = await storage.listRuns(t.sourcePath!);
    t.runsHistory = history;
    if (t.run.responseBody.isEmpty && history.isNotEmpty) {
      final latest = history.first;
      t.run.responseBody = await storage.readRunBody(t.sourcePath!, latest.timestamp);
      t.run.ranAt = latest.metadata.ranAt;
      t.run.elapsed = Duration(milliseconds: latest.metadata.elapsedMs);
      t.run.exitCode = latest.metadata.exitCode;
      if (t.entry.response == null || t.entry.response!.content.size == 0) {
        t.entry.response = latest.metadata.toHarResponse();
      }
    }
    notifyListeners();
  }

  Future<void> viewRun(RunRecord record) async {
    final t = activeRequestTab;
    if (t == null || t.sourcePath == null) return;
    final body = await storage.readRunBody(t.sourcePath!, record.timestamp);
    t.viewedRun = RunView(
      timestamp: record.timestamp,
      metadata: record.metadata,
      body: body,
    );
    notifyListeners();
  }

  void viewLatestRun() {
    final t = activeRequestTab;
    if (t == null || t.viewedRun == null) return;
    t.viewedRun = null;
    notifyListeners();
  }

  /// Lists every persisted run across every request in the workspace, newest
  /// first. Used by the global history view.
  Future<List<GlobalRunRecord>> loadAllRuns({int limit = 1000}) async {
    return storage.listAllRuns(limit: limit);
  }

  /// Opens the request at [requestRelativePath] and switches the response
  /// pane to view the run identified by [record]. Used from the global
  /// history view.
  Future<void> jumpToRun(GlobalRunRecord record) async {
    final node = findNodeByPath(_root, record.requestRelativePath);
    if (node is! WorkspaceRequest) return;
    openRequest(node);
    await _hydrateRunsForActive();
    final tab = activeRequestTab;
    if (tab == null) return;
    final body = await storage.readRunBody(node.relativePath, record.timestamp);
    tab.viewedRun = RunView(
      timestamp: record.timestamp,
      metadata: record.metadata,
      body: body,
    );
    notifyListeners();
  }

  void selectTab(String id) {
    final paneIdx = _paneIndexOfTab(id);
    if (paneIdx == null) return;
    _focusedPaneIndex = paneIdx;
    _panes[paneIdx].activeTabId = id;
    notifyListeners();
  }

  void closeTab(String id) {
    final paneIdx = _paneIndexOfTab(id);
    if (paneIdx == null) return;
    final pane = _panes[paneIdx];
    final idx = pane.tabs.indexWhere((t) => t.id == id);
    pane.tabs.removeAt(idx);
    if (pane.activeTabId == id) {
      pane.activeTabId = pane.tabs.isEmpty
          ? null
          : pane.tabs[idx.clamp(0, pane.tabs.length - 1)].id;
    }
    if (pane.tabs.isEmpty && _panes.length > 1) {
      _panes.removeAt(paneIdx);
      if (_focusedPaneIndex >= _panes.length) {
        _focusedPaneIndex = _panes.length - 1;
      } else if (paneIdx <= _focusedPaneIndex && _focusedPaneIndex > 0) {
        _focusedPaneIndex -= 1;
      }
    }
    // When the last pane becomes empty we leave it that way; _buildPane renders
    // an empty-state placeholder and users can open something new when ready.
    notifyListeners();
  }

  void reorderTab(int paneIndex, int oldIndex, int newIndex) {
    if (paneIndex < 0 || paneIndex >= _panes.length) return;
    final pane = _panes[paneIndex];
    if (oldIndex < 0 || oldIndex >= pane.tabs.length) return;
    if (newIndex > oldIndex) newIndex -= 1;
    if (newIndex < 0) newIndex = 0;
    if (newIndex >= pane.tabs.length) newIndex = pane.tabs.length - 1;
    if (oldIndex == newIndex) return;
    final tab = pane.tabs.removeAt(oldIndex);
    pane.tabs.insert(newIndex, tab);
    notifyListeners();
  }

  void closeOtherTabs(String keepId) {
    final paneIdx = _paneIndexOfTab(keepId);
    if (paneIdx == null) return;
    final pane = _panes[paneIdx];
    pane.tabs.removeWhere((t) => t.id != keepId);
    pane.activeTabId = keepId;
    notifyListeners();
  }

  void closeTabsToRight(String anchorId) {
    final paneIdx = _paneIndexOfTab(anchorId);
    if (paneIdx == null) return;
    final pane = _panes[paneIdx];
    final idx = pane.tabs.indexWhere((t) => t.id == anchorId);
    if (idx < 0 || idx >= pane.tabs.length - 1) return;
    pane.tabs.removeRange(idx + 1, pane.tabs.length);
    if (!pane.tabs.any((t) => t.id == pane.activeTabId)) {
      pane.activeTabId = anchorId;
    }
    notifyListeners();
  }

  void closeTabsToLeft(String anchorId) {
    final paneIdx = _paneIndexOfTab(anchorId);
    if (paneIdx == null) return;
    final pane = _panes[paneIdx];
    final idx = pane.tabs.indexWhere((t) => t.id == anchorId);
    if (idx <= 0) return;
    pane.tabs.removeRange(0, idx);
    if (!pane.tabs.any((t) => t.id == pane.activeTabId)) {
      pane.activeTabId = anchorId;
    }
    notifyListeners();
  }

  /// Moves the focused pane's active tab to the pane on [right]=true or left.
  /// If no adjacent pane exists, creates one (capped at 2 panes total).
  void splitActiveTabTo({required bool right}) {
    final sourceIdx = _focusedPaneIndex;
    final source = _panes[sourceIdx];
    final tabId = source.activeTabId;
    if (tabId == null) return;
    final tab = source.tabs.firstWhere(
      (t) => t.id == tabId,
      orElse: () => source.tabs.isNotEmpty ? source.tabs.last : source.tabs.first,
    );

    final hasTarget = right
        ? sourceIdx < _panes.length - 1
        : sourceIdx > 0;

    if (!hasTarget) {
      if (_panes.length >= 2) return; // cap at 2 panes
      if (source.tabs.length <= 1) return; // moving would leave source empty
      source.tabs.remove(tab);
      if (source.activeTabId == tab.id) {
        source.activeTabId = source.tabs.last.id;
      }
      final insertAt = right ? sourceIdx + 1 : sourceIdx;
      _panes.insert(insertAt, TabPane(tabs: [tab], activeTabId: tab.id));
      _focusedPaneIndex = insertAt;
      notifyListeners();
      return;
    }

    final targetIdx = right ? sourceIdx + 1 : sourceIdx - 1;
    final target = _panes[targetIdx];
    source.tabs.remove(tab);
    if (source.activeTabId == tab.id) {
      source.activeTabId = source.tabs.isEmpty ? null : source.tabs.last.id;
    }
    target.tabs.add(tab);
    target.activeTabId = tab.id;
    _focusedPaneIndex = targetIdx;
    if (source.tabs.isEmpty && _panes.length > 1) {
      final removedIdx = sourceIdx;
      _panes.removeAt(removedIdx);
      if (removedIdx <= _focusedPaneIndex && _focusedPaneIndex > 0) {
        _focusedPaneIndex -= 1;
      }
    }
    notifyListeners();
  }

  Future<void> duplicateActiveTab() async {
    final t = activeRequestTab;
    if (t == null) return;
    final copy = t.entry.copy();
    final folder = t.sourcePath != null ? p.dirname(t.sourcePath!) : '';
    final parentFolder = folder == '.' ? '' : folder;
    final filename = storage.suggestFilename(copy.request);
    final relPath = parentFolder.isEmpty ? filename : p.join(parentFolder, filename);
    await storage.saveEntry(relPath, copy);
    await _reloadTree();
    final node = findNodeByPath(_root, relPath);
    if (node is WorkspaceRequest) {
      _openRequestInNewTab(node);
      _selectedPath = node.relativePath;
    }
    notifyListeners();
  }

  // ---------- Tree actions ----------

  Future<void> duplicateNode(WorkspaceRequest node) async {
    final copy = node.entry.copy();
    final parentFolder = node.parent?.relativePath ?? '';
    final filename = storage.suggestFilename(copy.request);
    final relPath = parentFolder.isEmpty ? filename : p.join(parentFolder, filename);
    await storage.saveEntry(relPath, copy);
    await _reloadTree();
    final created = findNodeByPath(_root, relPath);
    if (created is WorkspaceRequest) {
      _openRequestInNewTab(created);
      _selectedPath = created.relativePath;
    }
    notifyListeners();
  }

  Future<void> deleteNode(WorkspaceNode node) async {
    final path = node.relativePath;
    if (path.isEmpty) return;
    await storage.moveToTrash(path);
    final prefix = '$path${p.separator}';
    for (final pane in _panes) {
      pane.tabs.removeWhere((t) {
        final src = _sourcePathOf(t);
        if (src == null) return false;
        return src == path || src.startsWith(prefix);
      });
    }
    if (_selectedPath == path ||
        (_selectedPath != null && _selectedPath!.startsWith(prefix))) {
      _selectedPath = null;
    }
    await _reloadTree();
    // Drop empty non-essential panes.
    for (var i = _panes.length - 1; i >= 0; i--) {
      if (_panes[i].tabs.isEmpty && _panes.length > 1) {
        _panes.removeAt(i);
        if (_focusedPaneIndex >= _panes.length) {
          _focusedPaneIndex = _panes.length - 1;
        }
      }
    }
    for (final pane in _panes) {
      if (pane.activeTabId != null &&
          !pane.tabs.any((t) => t.id == pane.activeTabId)) {
        pane.activeTabId = pane.tabs.isEmpty ? null : pane.tabs.last.id;
      }
    }
    // Leave panes empty if nothing remains; the empty state in the UI prompts
    // the user to open a new request.
    notifyListeners();
  }

  String? _sourcePathOf(TabItem t) {
    if (t is RequestTabItem) return t.sourcePath;
    if (t is MarkdownTabItem) return t.sourcePath;
    return null;
  }

  Future<void> createFolder(String name) async {
    final safe = name.trim();
    if (safe.isEmpty) return;
    final parent = _insertionFolder();
    final relPath = parent.isEmpty ? safe : p.join(parent, safe);
    await storage.createFolder(relPath);
    await _reloadTree();
    _selectedPath = relPath;
    notifyListeners();
  }

  /// Creates a new markdown file in the selected folder (default `untitled.md`,
  /// appending `-2`, `-3`, … on collision) and opens it in a markdown tab.
  Future<void> createMarkdownFile() async {
    final folder = _insertionFolder();
    String base = 'untitled';
    String name = '$base.md';
    int suffix = 2;
    while (storage.fileExists(folder.isEmpty ? name : p.join(folder, name))) {
      name = '$base-$suffix.md';
      suffix++;
    }
    final relPath = folder.isEmpty ? name : p.join(folder, name);
    await storage.writeTextFile(relPath, '');
    await _reloadTree();
    final created = findNodeByPath(_root, relPath);
    if (created is WorkspaceFile) {
      await openMarkdown(created);
    }
    _selectedPath = relPath;
    notifyListeners();
  }

  /// Creates a `.env` file in the currently-selected folder. If one already
  /// exists there, falls back to `.env.local`, `.env.local2`, etc. Returns the
  /// created node, or null on failure.
  Future<WorkspaceFile?> createEnvFile() async {
    final folder = _insertionFolder();
    String name = '.env';
    int suffix = 1;
    while (storage.fileExists(folder.isEmpty ? name : p.join(folder, name))) {
      name = suffix == 1 ? '.env.local' : '.env.local$suffix';
      suffix++;
    }
    final relPath = folder.isEmpty ? name : p.join(folder, name);
    await storage.writeTextFile(relPath, '');
    await _reloadTree();
    _selectedPath = relPath;
    notifyListeners();
    final created = findNodeByPath(_root, relPath);
    return created is WorkspaceFile ? created : null;
  }

  Future<void> revealNode(WorkspaceNode node) async {
    await storage.revealInFileManager(node.relativePath);
  }

  /// Renames a file or folder. For request nodes the `.har` extension is
  /// preserved (added if the user omitted it). Updates any open tabs and the
  /// current selection so they keep pointing at the moved node.
  Future<void> renameNode(WorkspaceNode node, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    if (trimmed.contains('/') || trimmed.contains(r'\')) {
      throw const FormatException('Name cannot contain / or \\');
    }
    String target = trimmed;
    if (node is WorkspaceRequest && !target.toLowerCase().endsWith('.har')) {
      target = '$target.har';
    }
    if (target == node.name) return;

    final oldPath = node.relativePath;
    final newPath = await storage.renameNode(oldPath, target);
    if (newPath == null) return;

    final oldPrefix = '$oldPath${p.separator}';
    for (final t in tabs) {
      final src = _sourcePathOf(t);
      if (src == null) continue;
      String? updated;
      if (src == oldPath) {
        updated = newPath;
      } else if (src.startsWith(oldPrefix)) {
        updated = p.join(newPath, src.substring(oldPrefix.length));
      }
      if (updated != null) {
        if (t is RequestTabItem) t.sourcePath = updated;
        if (t is MarkdownTabItem) t.sourcePath = updated;
      }
    }
    final sel = _selectedPath;
    if (sel == oldPath) {
      _selectedPath = newPath;
    } else if (sel != null && sel.startsWith(oldPrefix)) {
      _selectedPath = p.join(newPath, sel.substring(oldPrefix.length));
    }

    await _reloadTree();
    notifyListeners();
  }

  Future<void> revealWorkspace() async {
    await storage.revealInFileManager('');
  }

  // ---------- Mutations for active request tab ----------

  void setActiveUrl(String url) {
    final t = activeRequestTab;
    if (t == null) return;
    t.entry.request.url = url;
    _persistActive();
    notifyListeners();
  }

  void setActiveMethod(String method) {
    final t = activeRequestTab;
    if (t == null) return;
    t.entry.request.method = method;
    _persistActive();
    notifyListeners();
  }

  void setActiveHeaders(List<HarHeader> headers) {
    final t = activeRequestTab;
    if (t == null) return;
    t.entry.request.headers = headers;
    _persistActive();
    notifyListeners();
  }

  void setActiveBody(String body) {
    final t = activeRequestTab;
    if (t == null) return;
    if (body.isEmpty) {
      t.entry.request.postData = null;
    } else {
      t.entry.request.postData = HarPostData(
        mimeType: t.entry.request.postData?.mimeType ?? 'text/plain',
        text: body,
      );
    }
    _persistActive();
    notifyListeners();
  }

  void setActiveWorkingDir(String? dir) {
    final t = activeRequestTab;
    if (t == null) return;
    t.workingDir = dir;
    notifyListeners();
  }

  // ---------- Env / variables ----------

  EnvLookup variablesForActive() {
    final t = activeRequestTab;
    if (t == null) return EnvLookup(vars: const [], candidatePaths: const []);
    return env.resolveFor(
      strings: _collectStrings(t.entry.request),
      startDir: t.workingDir,
    );
  }

  Iterable<String> _collectStrings(HarRequest r) sync* {
    yield r.url;
    for (final h in r.headers) {
      yield h.name;
      yield h.value;
    }
    if (r.postData != null) yield r.postData!.text;
  }

  // ---------- Run / copy ----------

  Future<void> runActive() async {
    final t = activeRequestTab;
    if (t == null) return;
    final lookup = variablesForActive();
    t.run = RunState(isRunning: true);
    t.viewedRun = null;
    notifyListeners();
    try {
      DateTime lastProgressEmit = DateTime.fromMillisecondsSinceEpoch(0);
      final result = await curl.execute(
        t.entry.request,
        variables: lookup.map,
        onProgress: settings.showRequestProgress
            ? (bytesReceived, totalBytes) {
                t.run.bytesReceived = bytesReceived;
                t.run.contentLength = totalBytes;
                final now = DateTime.now();
                // Throttle to ~30 fps so we don't flood notifyListeners.
                if (now.difference(lastProgressEmit).inMilliseconds >= 33) {
                  lastProgressEmit = now;
                  notifyListeners();
                }
              }
            : null,
      );
      final bodySize = result.stdout.length;
      final externalize = bodySize > settings.externalizeThresholdBytes;

      t.entry.response = HarResponse(
        status: result.harResponse.status,
        statusText: result.harResponse.statusText,
        httpVersion: result.harResponse.httpVersion,
        headers: result.harResponse.headers,
        content: HarContent(
          size: bodySize,
          mimeType: result.harResponse.content.mimeType,
          text: externalize ? '' : result.stdout,
        ),
      );
      final ranAt = DateTime.now();
      t.run = RunState(
        responseBody: result.stdout,
        console: '${result.stderr}\nExit Code: ${result.exitCode}',
        exitCode: result.exitCode,
        elapsed: result.elapsed,
        ranAt: ranAt,
      );

      await _persistActive();

      if (t.sourcePath != null) {
        final meta = RunMetadata(
          ranAt: ranAt,
          elapsedMs: result.elapsed.inMilliseconds,
          exitCode: result.exitCode,
          status: result.harResponse.status,
          statusText: result.harResponse.statusText,
          httpVersion: result.harResponse.httpVersion,
          headers: result.harResponse.headers,
          mimeType: result.harResponse.content.mimeType,
          size: bodySize,
          bodyExternalized: externalize,
        );
        await storage.writeRun(
          requestRelativePath: t.sourcePath!,
          metadata: meta,
          body: result.stdout,
        );
        await storage.pruneRuns(t.sourcePath!, settings.maxRunsPerRequest);
        t.runsHistory = await storage.listRuns(t.sourcePath!);
      }
    } catch (e) {
      t.run = RunState(
        console: 'Error: $e',
        exitCode: -1,
        ranAt: DateTime.now(),
      );
    } finally {
      notifyListeners();
    }
  }

  String buildCurlForActive({bool substitute = true}) {
    final t = activeRequestTab;
    if (t == null) return '';
    final vars = substitute ? variablesForActive().map : null;
    return curl.buildCurlCommandString(t.entry.request, variables: vars);
  }

  String buildCurlForEntry(HarEntry entry, {bool substitute = true}) {
    final vars = substitute
        ? env.resolveFor(
            strings: _collectStrings(entry.request),
            startDir: storage.currentDirectory.isNotEmpty
                ? storage.currentDirectory
                : null,
          ).map
        : null;
    return curl.buildCurlCommandString(entry.request, variables: vars);
  }

  // ---------- Imports ----------

  Future<RequestTabItem?> importCurlString(String raw) async {
    final request = parseCurl(raw);
    final entry = HarEntry(
      startedDateTime: DateTime.now().toUtc().toIso8601String(),
      request: request,
    );
    final folder = _insertionFolder();
    final filename = storage.suggestFilename(request);
    final relPath = folder.isEmpty ? filename : p.join(folder, filename);
    await storage.saveEntry(relPath, entry);
    await _reloadTree();
    final node = findNodeByPath(_root, relPath);
    if (node is WorkspaceRequest) {
      _openRequestInNewTab(node);
      _selectedPath = node.relativePath;
      notifyListeners();
      final created = focusedPane.tabs.isNotEmpty ? focusedPane.tabs.last : null;
      return created is RequestTabItem ? created : null;
    }
    notifyListeners();
    return null;
  }

  Future<int> importHarJson(Map<String, dynamic> json) async {
    final log = HarLog.fromJson(json);
    if (log.log.entries.isEmpty) return 0;
    final folder = _insertionFolder();
    String? firstRelPath;
    final usedNames = <String>{};
    for (final entry in log.log.entries) {
      String filename = storage.suggestFilename(entry.request);
      while (usedNames.contains(filename)) {
        final bare = p.basenameWithoutExtension(filename);
        final ext = p.extension(filename);
        final id = const Uuid().v4().substring(0, 4);
        filename = '$bare-$id$ext';
      }
      usedNames.add(filename);
      final relPath = folder.isEmpty ? filename : p.join(folder, filename);
      await storage.saveEntry(relPath, entry);
      firstRelPath ??= relPath;
    }
    await _reloadTree();
    if (firstRelPath != null) {
      final node = findNodeByPath(_root, firstRelPath);
      if (node is WorkspaceRequest) {
        _openRequestInNewTab(node);
        _selectedPath = node.relativePath;
      }
    }
    notifyListeners();
    return log.log.entries.length;
  }

  // ---------- Persistence ----------

  Future<void> _persistActive() async {
    final t = activeRequestTab;
    if (t == null || t.sourcePath == null) return;
    await storage.saveEntry(t.sourcePath!, t.entry);
    final node = findNodeByPath(_root, t.sourcePath!);
    if (node is WorkspaceRequest) node.entry = t.entry;
  }

  Future<void> pickStorageDirectory() async {
    await storage.pickDirectory();
    await storage.migrateLegacyIfPresent();
    await _reloadTree();
    _panes
      ..clear()
      ..add(TabPane());
    _focusedPaneIndex = 0;
    _selectedPath = null;
    final first = _firstRequest(_root);
    if (first != null) {
      _openRequestInNewTab(first);
      notifyListeners();
      await _hydrateRunsForActive();
    } else {
      notifyListeners();
    }
  }
}
