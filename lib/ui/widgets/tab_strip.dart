import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../state/app_state.dart';
import '../theme/app_theme.dart';

class TabStrip extends StatelessWidget {
  final AppState state;
  final int paneIndex;
  const TabStrip({super.key, required this.state, required this.paneIndex});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pane = state.panes[paneIndex];
    final isFocused = state.focusedPaneIndex == paneIndex;
    return Container(
      height: 34,
      decoration: BoxDecoration(
        color: theme.panelColor,
        border: Border(
          bottom: BorderSide(color: theme.dividerColor),
          top: BorderSide(
            color: isFocused ? theme.accentColor.withValues(alpha: 0.32) : Colors.transparent,
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: ReorderableListView.builder(
              scrollDirection: Axis.horizontal,
              buildDefaultDragHandles: false,
              physics: const ClampingScrollPhysics(),
              itemCount: pane.tabs.length,
              onReorder: (oldIndex, newIndex) =>
                  state.reorderTab(paneIndex, oldIndex, newIndex),
              proxyDecorator: (child, index, animation) => Material(
                elevation: 3,
                color: Colors.transparent,
                child: child,
              ),
              itemBuilder: (ctx, i) {
                final tab = pane.tabs[i];
                return ReorderableDragStartListener(
                  key: ValueKey('tab-${tab.id}'),
                  index: i,
                  enabled: true,
                  child: _TabChip(
                    tab: tab,
                    active: tab.id == pane.activeTabId && isFocused,
                    onSelect: () => state.selectTab(tab.id),
                    onClose: () => state.closeTab(tab.id),
                    onCloseOthers: () => state.closeOtherTabs(tab.id),
                    onCloseRight: () => state.closeTabsToRight(tab.id),
                    onCloseLeft: () => state.closeTabsToLeft(tab.id),
                    onSplitRight: () {
                      state.focusPane(paneIndex);
                      state.selectTab(tab.id);
                      state.splitActiveTabTo(right: true);
                    },
                    onSplitLeft: () {
                      state.focusPane(paneIndex);
                      state.selectTab(tab.id);
                      state.splitActiveTabTo(right: false);
                    },
                    canCloseRight: i < pane.tabs.length - 1,
                    canCloseLeft: i > 0,
                    canCloseOthers: pane.tabs.length > 1,
                    canSplit: pane.tabs.length > 1 || state.panes.length > 1,
                  ),
                );
              },
            ),
          ),
          IconButton(
            tooltip: 'New request',
            splashRadius: 14,
            icon: const Icon(Icons.add, size: 16),
            onPressed: () {
              state.focusPane(paneIndex);
              state.newRequestTab();
            },
          ),
          const SizedBox(width: 6),
        ],
      ),
    );
  }
}

class _TabChip extends StatefulWidget {
  final TabItem tab;
  final bool active;
  final VoidCallback onSelect;
  final VoidCallback onClose;
  final VoidCallback onCloseOthers;
  final VoidCallback onCloseRight;
  final VoidCallback onCloseLeft;
  final VoidCallback onSplitRight;
  final VoidCallback onSplitLeft;
  final bool canCloseOthers;
  final bool canCloseRight;
  final bool canCloseLeft;
  final bool canSplit;
  const _TabChip({
    required this.tab,
    required this.active,
    required this.onSelect,
    required this.onClose,
    required this.onCloseOthers,
    required this.onCloseRight,
    required this.onCloseLeft,
    required this.onSplitRight,
    required this.onSplitLeft,
    required this.canCloseOthers,
    required this.canCloseRight,
    required this.canCloseLeft,
    required this.canSplit,
  });

  @override
  State<_TabChip> createState() => _TabChipState();
}

class _TabChipState extends State<_TabChip> {
  bool _hover = false;

  Future<void> _showContextMenu(BuildContext context, Offset position) async {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final value = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy,
        overlay.size.width - position.dx,
        overlay.size.height - position.dy,
      ),
      items: [
        const PopupMenuItem(value: 'close', child: Text('Close')),
        PopupMenuItem(
          value: 'close-others',
          enabled: widget.canCloseOthers,
          child: const Text('Close other tabs'),
        ),
        PopupMenuItem(
          value: 'close-right',
          enabled: widget.canCloseRight,
          child: const Text('Close tabs to the right'),
        ),
        PopupMenuItem(
          value: 'close-left',
          enabled: widget.canCloseLeft,
          child: const Text('Close tabs to the left'),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'split-left',
          enabled: widget.canSplit,
          child: const Text('Split left'),
        ),
        PopupMenuItem(
          value: 'split-right',
          enabled: widget.canSplit,
          child: const Text('Split right'),
        ),
      ],
      popUpAnimationStyle: AnimationStyle.noAnimation,
    );
    if (!mounted) return;
    switch (value) {
      case 'close':
        widget.onClose();
        break;
      case 'close-others':
        widget.onCloseOthers();
        break;
      case 'close-right':
        widget.onCloseRight();
        break;
      case 'close-left':
        widget.onCloseLeft();
        break;
      case 'split-left':
        widget.onSplitLeft();
        break;
      case 'split-right':
        widget.onSplitRight();
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (prefix, label) = _labelFor(widget.tab);
    final bg = widget.active
        ? theme.scaffoldBackgroundColor
        : _hover
            ? theme.subtleColor
            : Colors.transparent;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Listener(
        onPointerDown: (event) {
          if (event.buttons & kSecondaryMouseButton != 0) {
            _showContextMenu(context, event.position);
          }
        },
        child: GestureDetector(
          onTap: widget.onSelect,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 220, minWidth: 120),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: bg,
              border: Border(
                right: BorderSide(color: theme.dividerColor),
                bottom: BorderSide(
                  color: widget.active ? theme.accentColor : Colors.transparent,
                  width: 2,
                ),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  prefix,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                    color: theme.mutedColor,
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: widget.active ? theme.colorScheme.onSurface : theme.mutedColor,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  onTap: widget.onClose,
                  borderRadius: BorderRadius.circular(3),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(Icons.close, size: 12, color: theme.mutedColor),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  (String, String) _labelFor(TabItem tab) {
    if (tab is RequestTabItem) {
      final req = tab.entry.request;
      final label = req.url.isEmpty ? 'Untitled' : _shortUrlLabel(req.url);
      return (req.method, label);
    }
    if (tab is MarkdownTabItem) {
      final label = '${p.basename(tab.sourcePath)}${tab.dirty ? ' •' : ''}';
      return ('MD', label);
    }
    return ('', '');
  }

  String _shortUrlLabel(String url) {
    try {
      final u = Uri.parse(url);
      if (u.host.isNotEmpty) {
        final path = u.path.isEmpty ? '' : u.path;
        return '${u.host}$path';
      }
    } catch (_) {}
    return url;
  }
}
