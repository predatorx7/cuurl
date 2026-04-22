import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../models/workspace.dart';
import '../../services/settings_service.dart';
import '../../state/app_state.dart';
import '../theme/app_theme.dart';
import 'text_file_editor.dart';

class HistorySidebar extends StatefulWidget {
  final AppState state;
  final SettingsService settings;
  final Future<void> Function() onShowHistory;
  const HistorySidebar({
    super.key,
    required this.state,
    required this.settings,
    required this.onShowHistory,
  });

  @override
  State<HistorySidebar> createState() => _HistorySidebarState();
}

class _HistorySidebarState extends State<HistorySidebar> {
  String _filter = '';
  final Set<String> _expanded = {};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      color: theme.panelColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(
            state: widget.state,
            onNewFolder: _promptNewFolder,
            onNewEnv: _createEnvFile,
            onCollapse: () => widget.settings.setSidebarCollapsed(true),
            onShowHistory: widget.onShowHistory,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
            child: TextField(
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Filter',
                prefixIcon: Icon(Icons.search, size: 16, color: theme.mutedColor),
                prefixIconConstraints: const BoxConstraints(minWidth: 30),
              ),
              onChanged: (v) => setState(() => _filter = v),
            ),
          ),
          Expanded(child: _buildBody(theme)),
          Divider(height: 1, color: theme.dividerColor),
          _StorageFooter(state: widget.state),
        ],
      ),
    );
  }

  Widget _buildBody(ThemeData theme) {
    final root = widget.state.root;
    if (root.children.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Workspace is empty — use + to add a request, folder, or .env',
            textAlign: TextAlign.center,
            style: TextStyle(color: theme.mutedColor, fontSize: 12),
          ),
        ),
      );
    }

    if (_filter.trim().isNotEmpty) {
      final matches = <WorkspaceRequest>[];
      _collectMatches(root, _filter.toLowerCase(), matches);
      if (matches.isEmpty) {
        return Center(
          child: Text('No matches', style: TextStyle(color: theme.mutedColor, fontSize: 12)),
        );
      }
      return ListView.builder(
        padding: EdgeInsets.zero,
        itemCount: matches.length,
        itemBuilder: (context, i) => _RequestRow(
          state: widget.state,
          node: matches[i],
          depth: 0,
          showPath: true,
        ),
      );
    }

    final rows = <Widget>[];
    _buildRows(root, 0, rows);
    return ListView.builder(
      padding: EdgeInsets.zero,
      itemCount: rows.length,
      itemBuilder: (context, i) => rows[i],
    );
  }

  void _buildRows(WorkspaceFolder folder, int depth, List<Widget> out) {
    for (final child in folder.children) {
      if (child is WorkspaceFolder) {
        final isOpen = _expanded.contains(child.relativePath);
        out.add(_FolderRow(
          state: widget.state,
          node: child,
          depth: depth,
          isOpen: isOpen,
          onToggle: () => setState(() {
            if (isOpen) {
              _expanded.remove(child.relativePath);
            } else {
              _expanded.add(child.relativePath);
            }
          }),
          onNewFolder: _promptNewFolder,
          onNewEnv: _createEnvFile,
        ));
        if (isOpen) _buildRows(child, depth + 1, out);
      } else if (child is WorkspaceRequest) {
        out.add(_RequestRow(
          state: widget.state,
          node: child,
          depth: depth,
          onNewFolder: _promptNewFolder,
          onNewEnv: _createEnvFile,
        ));
      } else if (child is WorkspaceFile) {
        out.add(_FileRow(
          state: widget.state,
          node: child,
          depth: depth,
          onNewFolder: _promptNewFolder,
          onNewEnv: _createEnvFile,
        ));
      }
    }
  }

  void _collectMatches(WorkspaceFolder folder, String q, List<WorkspaceRequest> out) {
    for (final child in folder.children) {
      if (child is WorkspaceFolder) {
        _collectMatches(child, q, out);
      } else if (child is WorkspaceRequest) {
        final req = child.entry.request;
        if (req.url.toLowerCase().contains(q) ||
            req.method.toLowerCase().contains(q) ||
            child.name.toLowerCase().contains(q)) {
          out.add(child);
        }
      }
    }
  }

  Future<void> _promptNewFolder() async {
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final controller = TextEditingController();
        return AlertDialog(
          title: const Text('New folder'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'Folder name'),
            onSubmitted: (v) => Navigator.of(ctx).pop(v),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(controller.text),
              child: const Text('Create'),
            ),
          ],
        );
      },
    );
    final trimmed = name?.trim();
    if (trimmed == null || trimmed.isEmpty) return;
    if (trimmed.contains('/') || trimmed.contains(r'\')) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Folder names cannot contain / or \\')),
        );
      }
      return;
    }
    await widget.state.createFolder(trimmed);
    setState(() {
      final created = widget.state.selectedPath;
      if (created != null) _expanded.add(created);
    });
  }

  Future<void> _createEnvFile() async {
    final created = await widget.state.createEnvFile();
    if (!mounted || created == null) return;
    await showTextFileEditor(context, widget.state.storage, created);
  }
}

class _Header extends StatelessWidget {
  final AppState state;
  final VoidCallback onNewFolder;
  final VoidCallback onNewEnv;
  final VoidCallback onCollapse;
  final Future<void> Function() onShowHistory;

  const _Header({
    required this.state,
    required this.onNewFolder,
    required this.onNewEnv,
    required this.onCollapse,
    required this.onShowHistory,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 4, 6),
      child: Row(
        children: [
          Text(
            'Workspace',
            style: TextStyle(
              fontSize: 11,
              letterSpacing: 0.8,
              color: theme.mutedColor,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'Refresh workspace',
            icon: const Icon(Icons.refresh, size: 14),
            splashRadius: 12,
            padding: EdgeInsets.zero,
            onPressed: () => state.refreshWorkspace(),
          ),
          IconButton(
            tooltip: 'Request history',
            icon: const Icon(Icons.history, size: 14),
            splashRadius: 12,
            padding: EdgeInsets.zero,
            onPressed: () => onShowHistory(),
          ),
          PopupMenuButton<String>(
            tooltip: 'Add',
            icon: const Icon(Icons.add, size: 16),
            splashRadius: 14,
            padding: EdgeInsets.zero,
            position: PopupMenuPosition.under,
            popUpAnimationStyle: AnimationStyle.noAnimation,
            onSelected: (v) {
              switch (v) {
                case 'request':
                  state.newRequestTab();
                  break;
                case 'folder':
                  onNewFolder();
                  break;
                case 'env':
                  onNewEnv();
                  break;
                case 'markdown':
                  state.createMarkdownFile();
                  break;
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'request', child: Text('New request')),
              PopupMenuItem(value: 'folder', child: Text('New folder')),
              PopupMenuItem(value: 'env', child: Text('New .env file')),
              PopupMenuItem(value: 'markdown', child: Text('New .md file')),
            ],
          ),
          IconButton(
            tooltip: 'Collapse sidebar',
            icon: const Icon(Icons.keyboard_double_arrow_left, size: 14),
            splashRadius: 12,
            padding: EdgeInsets.zero,
            onPressed: onCollapse,
          ),
        ],
      ),
    );
  }
}

class _FolderRow extends StatelessWidget {
  final AppState state;
  final WorkspaceFolder node;
  final int depth;
  final bool isOpen;
  final VoidCallback onToggle;
  final VoidCallback onNewFolder;
  final VoidCallback onNewEnv;

  const _FolderRow({
    required this.state,
    required this.node,
    required this.depth,
    required this.isOpen,
    required this.onToggle,
    required this.onNewFolder,
    required this.onNewEnv,
  });

  List<PopupMenuEntry<String>> _items() => const [
        PopupMenuItem(value: 'request', child: Text('New request here')),
        PopupMenuItem(value: 'folder', child: Text('New folder here')),
        PopupMenuItem(value: 'env', child: Text('New .env file here')),
        PopupMenuItem(value: 'markdown', child: Text('New .md file here')),
        PopupMenuDivider(),
        PopupMenuItem(value: 'rename', child: Text('Rename…')),
        PopupMenuDivider(),
        PopupMenuItem(value: 'reveal', child: Text('Reveal')),
        PopupMenuDivider(),
        PopupMenuItem(value: 'delete', child: Text('Delete')),
      ];

  Future<void> _handle(BuildContext context, String v) async {
    state.selectNode(node.relativePath);
    switch (v) {
      case 'request':
        await state.newRequestTab();
        break;
      case 'folder':
        onNewFolder();
        break;
      case 'env':
        onNewEnv();
        break;
      case 'markdown':
        await state.createMarkdownFile();
        break;
      case 'rename':
        if (context.mounted) await _promptRename(context, state, node);
        break;
      case 'reveal':
        await state.revealNode(node);
        break;
      case 'delete':
        if (context.mounted) await _confirmAndDelete(context, state, node);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSelected = state.selectedPath == node.relativePath;
    final items = _items();
    return _RowGesture(
      onRightClick: (pos) => _showPointerMenu(context, pos, items, (v) { if (v != null) _handle(context, v); }),
      child: InkWell(
        onTap: () {
          state.selectNode(node.relativePath);
          onToggle();
        },
        child: Container(
          padding: EdgeInsets.only(left: 10.0 + depth * 14, right: 4, top: 6, bottom: 6),
          color: isSelected ? theme.accentColor.withValues(alpha: 0.12) : Colors.transparent,
          child: Row(
            children: [
              Icon(
                isOpen ? Icons.keyboard_arrow_down : Icons.chevron_right,
                size: 14,
                color: theme.mutedColor,
              ),
              const SizedBox(width: 2),
              Icon(
                isOpen ? Icons.folder_open : Icons.folder,
                size: 14,
                color: theme.mutedColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  node.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
                ),
              ),
              _RowMenu(items: items, onSelected: (v) => _handle(context, v)),
            ],
          ),
        ),
      ),
    );
  }
}

class _RequestRow extends StatelessWidget {
  final AppState state;
  final WorkspaceRequest node;
  final int depth;
  final bool showPath;
  final VoidCallback? onNewFolder;
  final VoidCallback? onNewEnv;

  const _RequestRow({
    required this.state,
    required this.node,
    required this.depth,
    this.showPath = false,
    this.onNewFolder,
    this.onNewEnv,
  });

  List<PopupMenuEntry<String>> _items() => [
        const PopupMenuItem(value: 'open', child: Text('Open')),
        const PopupMenuItem(value: 'curl', child: Text('Copy as cURL')),
        const PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
        const PopupMenuItem(value: 'rename', child: Text('Rename…')),
        const PopupMenuDivider(),
        if (onNewFolder != null)
          const PopupMenuItem(value: 'new-folder', child: Text('New folder in parent')),
        if (onNewEnv != null)
          const PopupMenuItem(value: 'new-env', child: Text('New .env in parent')),
        if (onNewFolder != null) const PopupMenuDivider(),
        const PopupMenuItem(value: 'reveal', child: Text('Reveal')),
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'delete', child: Text('Delete')),
      ];

  Future<void> _handle(BuildContext context, String v) async {
    switch (v) {
      case 'open':
        state.openRequest(node);
        break;
      case 'curl':
        final cmd = state.buildCurlForEntry(node.entry);
        await Clipboard.setData(ClipboardData(text: cmd));
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Copied curl (variables resolved)')),
          );
        }
        break;
      case 'duplicate':
        await state.duplicateNode(node);
        break;
      case 'rename':
        if (context.mounted) await _promptRename(context, state, node);
        break;
      case 'new-folder':
        state.selectNode(node.parent?.relativePath ?? '');
        onNewFolder?.call();
        break;
      case 'new-env':
        state.selectNode(node.parent?.relativePath ?? '');
        onNewEnv?.call();
        break;
      case 'reveal':
        await state.revealNode(node);
        break;
      case 'delete':
        if (context.mounted) await _confirmAndDelete(context, state, node);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final url = node.entry.request.url.isEmpty ? 'Untitled' : node.entry.request.url;
    final isSelected = state.selectedPath == node.relativePath;
    final isOpen = state.tabs
        .whereType<RequestTabItem>()
        .any((t) => t.sourcePath == node.relativePath);

    Color? bg;
    if (isSelected) {
      bg = theme.accentColor.withValues(alpha: 0.14);
    } else if (isOpen) {
      bg = theme.subtleColor;
    }

    final items = _items();
    return _RowGesture(
      onRightClick: (pos) => _showPointerMenu(context, pos, items, (v) { if (v != null) _handle(context, v); }),
      child: InkWell(
        onTap: () => state.openRequest(node),
        child: Container(
          padding: EdgeInsets.only(left: 10.0 + depth * 14, right: 4, top: 6, bottom: 6),
          color: bg,
          child: Row(
            children: [
              const SizedBox(width: 16),
              _MethodTag(method: node.entry.request.method),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      url,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5),
                    ),
                    if (showPath)
                      Text(
                        node.relativePath,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10.5, color: theme.mutedColor),
                      ),
                  ],
                ),
              ),
              _RowMenu(items: items, onSelected: (v) => _handle(context, v)),
            ],
          ),
        ),
      ),
    );
  }
}

class _FileRow extends StatelessWidget {
  final AppState state;
  final WorkspaceFile node;
  final int depth;
  final VoidCallback onNewFolder;
  final VoidCallback onNewEnv;

  const _FileRow({
    required this.state,
    required this.node,
    required this.depth,
    required this.onNewFolder,
    required this.onNewEnv,
  });

  List<PopupMenuEntry<String>> _items() => const [
        PopupMenuItem(value: 'open', child: Text('Open')),
        PopupMenuItem(value: 'rename', child: Text('Rename…')),
        PopupMenuDivider(),
        PopupMenuItem(value: 'new-folder', child: Text('New folder in parent')),
        PopupMenuItem(value: 'new-env', child: Text('New .env in parent')),
        PopupMenuDivider(),
        PopupMenuItem(value: 'reveal', child: Text('Reveal')),
        PopupMenuDivider(),
        PopupMenuItem(value: 'delete', child: Text('Delete')),
      ];

  IconData _icon() {
    switch (node.kind) {
      case WorkspaceFileKind.env:
        return Icons.key_outlined;
      case WorkspaceFileKind.markdown:
        return Icons.description_outlined;
      case WorkspaceFileKind.other:
        return Icons.insert_drive_file_outlined;
    }
  }

  Future<void> _handle(BuildContext context, String v) async {
    switch (v) {
      case 'open':
        state.selectNode(node.relativePath);
        if (node.kind == WorkspaceFileKind.markdown) {
          await state.openMarkdown(node);
        } else {
          if (!context.mounted) return;
          await showTextFileEditor(context, state.storage, node);
        }
        break;
      case 'rename':
        if (context.mounted) await _promptRename(context, state, node);
        break;
      case 'new-folder':
        state.selectNode(node.parent?.relativePath ?? '');
        onNewFolder();
        break;
      case 'new-env':
        state.selectNode(node.parent?.relativePath ?? '');
        onNewEnv();
        break;
      case 'reveal':
        await state.revealNode(node);
        break;
      case 'delete':
        if (context.mounted) await _confirmAndDelete(context, state, node);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSelected = state.selectedPath == node.relativePath;
    final items = _items();

    return _RowGesture(
      onRightClick: (pos) => _showPointerMenu(context, pos, items, (v) { if (v != null) _handle(context, v); }),
      child: InkWell(
        onTap: () => _handle(context, 'open'),
        child: Container(
          padding: EdgeInsets.only(left: 10.0 + depth * 14, right: 4, top: 6, bottom: 6),
          color: isSelected ? theme.accentColor.withValues(alpha: 0.12) : Colors.transparent,
          child: Row(
            children: [
              const SizedBox(width: 16),
              Icon(_icon(), size: 13, color: theme.mutedColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  node.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, fontFamily: 'monospace'),
                ),
              ),
              _RowMenu(items: items, onSelected: (v) => _handle(context, v)),
            ],
          ),
        ),
      ),
    );
  }
}

class _RowGesture extends StatelessWidget {
  final ValueChanged<Offset> onRightClick;
  final Widget child;
  const _RowGesture({required this.onRightClick, required this.child});

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (event) {
        final isRightClick = event.buttons & kSecondaryMouseButton != 0;
        if (isRightClick) onRightClick(event.position);
      },
      child: child,
    );
  }
}

Future<void> _showPointerMenu(
  BuildContext context,
  Offset globalPosition,
  List<PopupMenuEntry<String>> items,
  ValueChanged<String?> onSelected,
) async {
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
  final value = await showMenu<String>(
    context: context,
    position: RelativeRect.fromLTRB(
      globalPosition.dx,
      globalPosition.dy,
      overlay.size.width - globalPosition.dx,
      overlay.size.height - globalPosition.dy,
    ),
    items: items,
    popUpAnimationStyle: AnimationStyle.noAnimation,
  );
  onSelected(value);
}

class _RowMenu extends StatelessWidget {
  final List<PopupMenuEntry<String>> items;
  final ValueChanged<String> onSelected;
  const _RowMenu({required this.items, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopupMenuButton<String>(
      icon: Icon(Icons.more_horiz, size: 14, color: theme.mutedColor),
      splashRadius: 12,
      padding: EdgeInsets.zero,
      tooltip: '',
      popUpAnimationStyle: AnimationStyle.noAnimation,
      onSelected: onSelected,
      itemBuilder: (_) => items,
    );
  }
}

Future<void> _promptRename(BuildContext context, AppState state, WorkspaceNode node) async {
  final initial = node is WorkspaceRequest
      ? p.basenameWithoutExtension(node.name)
      : node.name;
  final controller = TextEditingController(text: initial);
  controller.selection = TextSelection(
    baseOffset: 0,
    extentOffset: controller.text.length,
  );
  final result = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(node is WorkspaceFolder
          ? 'Rename folder'
          : node is WorkspaceFile
              ? 'Rename file'
              : 'Rename request'),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: InputDecoration(
          hintText: 'New name',
          suffixText: node is WorkspaceRequest ? '.har' : null,
        ),
        onSubmitted: (v) => Navigator.of(ctx).pop(v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(null),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(ctx).pop(controller.text),
          child: const Text('Rename'),
        ),
      ],
    ),
  );
  final newName = result?.trim();
  if (newName == null || newName.isEmpty || newName == initial) return;
  try {
    await state.renameNode(node, newName);
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e is FormatException ? e.message : 'Rename failed: $e')),
      );
    }
  }
}

Future<void> _confirmAndDelete(BuildContext context, AppState state, WorkspaceNode node) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Move to trash?'),
      content: Text(
        node is WorkspaceFolder
            ? 'The folder and everything inside it will be moved to the .deleted folder in your workspace.'
            : 'This file will be moved to the .deleted folder in your workspace.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Move to trash'),
        ),
      ],
    ),
  );
  if (confirmed == true) {
    await state.deleteNode(node);
  }
}

class _MethodTag extends StatelessWidget {
  final String method;
  const _MethodTag({required this.method});

  static const _colors = {
    'GET': Color(0xFF2563EB),
    'POST': Color(0xFF16A34A),
    'PUT': Color(0xFFCA8A04),
    'PATCH': Color(0xFF9333EA),
    'DELETE': Color(0xFFDC2626),
    'HEAD': Color(0xFF6B7280),
    'OPTIONS': Color(0xFF6B7280),
  };

  @override
  Widget build(BuildContext context) {
    final color = _colors[method.toUpperCase()] ?? const Color(0xFF6B7280);
    return SizedBox(
      width: 46,
      child: Text(
        method.toUpperCase(),
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _StorageFooter extends StatelessWidget {
  final AppState state;
  const _StorageFooter({required this.state});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.folder_outlined, size: 14, color: theme.mutedColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Storage',
                  style: TextStyle(
                    fontSize: 10,
                    letterSpacing: 0.8,
                    color: theme.mutedColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              InkWell(
                onTap: () => state.revealWorkspace(),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(_revealIcon(), size: 12, color: theme.accentColor),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                onTap: state.pickStorageDirectory,
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Text(
                    'Change',
                    style: TextStyle(fontSize: 11, color: theme.accentColor),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            state.storage.currentDirectory,
            style: TextStyle(fontSize: 10.5, color: theme.mutedColor),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

IconData _revealIcon() {
  if (Platform.isMacOS) return Icons.folder_open;
  return Icons.open_in_new;
}
