import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import '../../services/env_service.dart';
import '../../state/app_state.dart';
import '../theme/app_theme.dart';

class VariablesPanel extends StatelessWidget {
  final AppState state;
  final RequestTabItem tab;

  const VariablesPanel({super.key, required this.state, required this.tab});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lookup = state.variablesForActive();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionLabel(
            label: 'Resolution root',
            trailing: TextButton.icon(
              icon: const Icon(Icons.folder_open, size: 14),
              label: const Text('Change'),
              onPressed: () async {
                final path = await FilePicker.getDirectoryPath();
                if (path != null) state.setActiveWorkingDir(path);
              },
            ),
          ),
          const SizedBox(height: 4),
          SelectableText(
            tab.workingDir ?? '(none — using storage directory)',
            style: TextStyle(fontSize: 12, fontFamily: 'monospace', color: theme.mutedColor),
          ),
          const SizedBox(height: 18),
          _SectionLabel(label: '.env files searched (nearest first)'),
          const SizedBox(height: 4),
          if (lookup.candidatePaths.isEmpty)
            Text('None found', style: TextStyle(fontSize: 12, color: theme.mutedColor))
          else
            ...lookup.candidatePaths.map((p) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Icon(Icons.description_outlined, size: 14, color: theme.mutedColor),
                      const SizedBox(width: 6),
                      Expanded(
                        child: SelectableText(
                          p,
                          style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                        ),
                      ),
                    ],
                  ),
                )),
          const SizedBox(height: 18),
          _SectionLabel(label: 'Variables used'),
          const SizedBox(height: 6),
          Expanded(
            child: lookup.vars.isEmpty
                ? Text(
                    'No {{VARIABLES}} detected in this request.',
                    style: TextStyle(color: theme.mutedColor, fontSize: 12),
                  )
                : ListView.builder(
                    itemCount: lookup.vars.length,
                    itemBuilder: (context, index) => _VarRow(v: lookup.vars[index]),
                  ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String label;
  final Widget? trailing;
  const _SectionLabel({required this.label, this.trailing});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Text(
          label.toUpperCase(),
          style: TextStyle(
            fontSize: 10,
            letterSpacing: 0.8,
            color: theme.mutedColor,
            fontWeight: FontWeight.w600,
          ),
        ),
        const Spacer(),
        ?trailing,
      ],
    );
  }
}

class _VarRow extends StatelessWidget {
  final ResolvedVar v;
  const _VarRow({required this.v});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final resolved = v.isResolved;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: theme.subtleColor,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            resolved ? Icons.check_circle_outline : Icons.error_outline,
            size: 14,
            color: resolved ? theme.accentColor : Colors.redAccent,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(
                  v.name,
                  style: const TextStyle(fontSize: 13, fontFamily: 'monospace', fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                SelectableText(
                  resolved ? v.value! : 'unresolved',
                  style: TextStyle(
                    fontSize: 12,
                    fontFamily: 'monospace',
                    color: resolved ? theme.colorScheme.onSurface : Colors.redAccent,
                  ),
                ),
                if (resolved && v.sourcePath != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    v.sourcePath!,
                    style: TextStyle(fontSize: 10, color: theme.mutedColor),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
