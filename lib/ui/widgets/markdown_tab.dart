import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../../state/app_state.dart';
import '../theme/app_theme.dart';
import 'split_view.dart';

class MarkdownTabView extends StatefulWidget {
  final MarkdownTabItem tab;
  final AppState state;
  const MarkdownTabView({super.key, required this.tab, required this.state});

  @override
  State<MarkdownTabView> createState() => _MarkdownTabViewState();
}

class _MarkdownTabViewState extends State<MarkdownTabView> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.tab.content);
  }

  @override
  void didUpdateWidget(covariant MarkdownTabView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tab.id != widget.tab.id) {
      _controller.text = widget.tab.content;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mode = widget.tab.viewMode;

    Widget editor = Padding(
      padding: const EdgeInsets.all(16),
      child: TextField(
        controller: _controller,
        maxLines: null,
        expands: true,
        textAlignVertical: TextAlignVertical.top,
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 13,
          color: theme.colorScheme.onSurface,
        ),
        decoration: const InputDecoration(
          hintText: '# Heading\n\nWrite markdown here.',
        ),
        onChanged: widget.state.setMarkdownContent,
      ),
    );

    Widget preview = Container(
      color: theme.scaffoldBackgroundColor,
      child: Markdown(
        data: widget.tab.content,
        padding: const EdgeInsets.all(20),
        selectable: true,
        styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
          p: theme.textTheme.bodyMedium,
          code: TextStyle(
            fontFamily: 'monospace',
            backgroundColor: theme.subtleColor,
            fontSize: 12.5,
          ),
          codeblockDecoration: BoxDecoration(
            color: theme.subtleColor,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      ),
    );

    Widget body;
    switch (mode) {
      case MarkdownViewMode.edit:
        body = editor;
        break;
      case MarkdownViewMode.preview:
        body = preview;
        break;
      case MarkdownViewMode.split:
        body = SplitView(
          axis: Axis.horizontal,
          initialFraction: 0.5,
          minFirst: 240,
          minSecond: 240,
          first: editor,
          second: preview,
        );
        break;
    }

    return Container(
      color: theme.scaffoldBackgroundColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Toolbar(
            tab: widget.tab,
            onModeChanged: widget.state.setMarkdownViewMode,
          ),
          Divider(height: 1, color: theme.dividerColor),
          Expanded(child: body),
        ],
      ),
    );
  }
}

class _Toolbar extends StatelessWidget {
  final MarkdownTabItem tab;
  final ValueChanged<MarkdownViewMode> onModeChanged;
  const _Toolbar({required this.tab, required this.onModeChanged});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Row(
        children: [
          Icon(Icons.description_outlined, size: 14, color: theme.mutedColor),
          const SizedBox(width: 6),
          Text(
            tab.sourcePath,
            style: TextStyle(
              fontSize: 11.5,
              fontFamily: 'monospace',
              color: theme.mutedColor,
            ),
          ),
          const SizedBox(width: 8),
          if (tab.dirty)
            Text('• unsaved',
                style: TextStyle(fontSize: 10.5, color: theme.accentColor)),
          const Spacer(),
          _ModeButton(
            label: 'Edit',
            icon: Icons.edit_outlined,
            active: tab.viewMode == MarkdownViewMode.edit,
            onTap: () => onModeChanged(MarkdownViewMode.edit),
          ),
          _ModeButton(
            label: 'Split',
            icon: Icons.vertical_split_outlined,
            active: tab.viewMode == MarkdownViewMode.split,
            onTap: () => onModeChanged(MarkdownViewMode.split),
          ),
          _ModeButton(
            label: 'Preview',
            icon: Icons.preview_outlined,
            active: tab.viewMode == MarkdownViewMode.preview,
            onTap: () => onModeChanged(MarkdownViewMode.preview),
          ),
        ],
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;
  const _ModeButton({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        margin: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          color: active ? theme.accentColor.withValues(alpha: 0.16) : null,
          border: Border.all(
            color: active ? theme.accentColor : theme.dividerColor,
          ),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: active ? theme.accentColor : theme.mutedColor),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: active ? theme.accentColor : theme.mutedColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
