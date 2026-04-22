import 'package:flutter/material.dart';
import '../../state/app_state.dart';
import '../theme/app_theme.dart';

class StatusBar extends StatelessWidget {
  final AppState state;
  const StatusBar({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final requestTab = state.activeRequestTab;
    final lookup = requestTab == null ? null : state.variablesForActive();

    final mono = TextStyle(fontSize: 11, color: theme.mutedColor, fontFamily: 'monospace');
    final text = TextStyle(fontSize: 11, color: theme.mutedColor);

    final run = requestTab?.run;

    final items = <Widget>[];

    items.add(_StatusItem(
      icon: Icons.folder_outlined,
      flex: 2,
      child: Text(
        state.storage.currentDirectory.isEmpty ? 'no storage' : state.storage.currentDirectory,
        style: mono,
        overflow: TextOverflow.ellipsis,
      ),
    ));

    items.add(_Separator());

    if (lookup != null) {
      final unresolved = lookup.vars.where((v) => !v.isResolved).length;
      items.add(_StatusItem(
        icon: Icons.data_object,
        child: Text(
          '${lookup.vars.length} var${lookup.vars.length == 1 ? '' : 's'} • ${lookup.candidatePaths.length} .env'
          '${unresolved > 0 ? ' • $unresolved unresolved' : ''}',
          style: unresolved > 0 ? text.copyWith(color: Colors.redAccent) : text,
        ),
      ));
      items.add(_Separator());
    }

    if (run != null && run.ranAt != null) {
      items.add(_StatusItem(
        icon: Icons.bolt,
        child: Text('${run.elapsed.inMilliseconds} ms • exit ${run.exitCode}', style: text),
      ));
      items.add(_Separator());
    }

    items.add(const Spacer());

    items.add(Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Text('${state.tabs.length} tab${state.tabs.length == 1 ? '' : 's'}', style: text),
    ));

    return Container(
      height: 24,
      decoration: BoxDecoration(
        color: theme.panelColor,
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(children: items),
    );
  }
}

class _StatusItem extends StatelessWidget {
  final IconData icon;
  final Widget child;
  final int flex;
  const _StatusItem({required this.icon, required this.child, this.flex = 0});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: theme.mutedColor),
        const SizedBox(width: 4),
        Flexible(child: child),
      ],
    );
    if (flex > 0) return Flexible(flex: flex, child: content);
    return content;
  }
}

class _Separator extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Container(width: 1, height: 10, color: theme.dividerColor),
    );
  }
}
