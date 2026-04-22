import 'package:flutter/material.dart';

import '../../models/run_metadata.dart';
import '../../state/app_state.dart';
import '../theme/app_theme.dart';

Future<void> showGlobalHistoryDialog(BuildContext context, AppState state) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _GlobalHistoryDialog(state: state),
  );
}

class _GlobalHistoryDialog extends StatefulWidget {
  final AppState state;
  const _GlobalHistoryDialog({required this.state});

  @override
  State<_GlobalHistoryDialog> createState() => _GlobalHistoryDialogState();
}

class _GlobalHistoryDialogState extends State<_GlobalHistoryDialog> {
  late Future<List<GlobalRunRecord>> _future;
  String _filter = '';

  @override
  void initState() {
    super.initState();
    _future = widget.state.loadAllRuns();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820, maxHeight: 600),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
              child: Row(
                children: [
                  Icon(Icons.history, size: 16, color: theme.mutedColor),
                  const SizedBox(width: 8),
                  const Text(
                    'Request history',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Refresh',
                    icon: const Icon(Icons.refresh, size: 16),
                    splashRadius: 14,
                    onPressed: () => setState(() {
                      _future = widget.state.loadAllRuns();
                    }),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close, size: 16),
                    splashRadius: 14,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Filter by URL, method, file path, or status',
                  prefixIcon: Icon(Icons.search, size: 16, color: theme.mutedColor),
                  prefixIconConstraints: const BoxConstraints(minWidth: 30),
                ),
                onChanged: (v) => setState(() => _filter = v.trim().toLowerCase()),
              ),
            ),
            Divider(height: 1, color: theme.dividerColor),
            Expanded(
              child: FutureBuilder<List<GlobalRunRecord>>(
                future: _future,
                builder: (ctx, snapshot) {
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final all = snapshot.data!;
                  final filtered = _filter.isEmpty
                      ? all
                      : all.where((r) {
                          final meta = r.metadata;
                          final bag = '${r.requestRelativePath} '
                              '${meta.status} ${meta.statusText} '
                              '${meta.mimeType}';
                          return bag.toLowerCase().contains(_filter);
                        }).toList();
                  if (filtered.isEmpty) {
                    return Center(
                      child: Text(
                        all.isEmpty
                            ? 'No runs yet — send a request to start building history.'
                            : 'No matching runs.',
                        style: TextStyle(color: theme.mutedColor, fontSize: 12),
                      ),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => Divider(height: 1, color: theme.dividerColor),
                    itemBuilder: (_, i) => _GlobalRunRow(
                      record: filtered[i],
                      onTap: () async {
                        Navigator.of(context).pop();
                        await widget.state.jumpToRun(filtered[i]);
                      },
                    ),
                  );
                },
              ),
            ),
            Divider(height: 1, color: theme.dividerColor),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
              child: Row(
                children: [
                  Icon(Icons.info_outline, size: 12, color: theme.mutedColor),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Runs are cached under each request\'s .har.runs folder. Limit per request is set in Preferences.',
                      style: TextStyle(fontSize: 11, color: theme.mutedColor),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GlobalRunRow extends StatelessWidget {
  final GlobalRunRecord record;
  final VoidCallback onTap;
  const _GlobalRunRow({required this.record, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meta = record.metadata;
    final statusColor = meta.status >= 200 && meta.status < 300
        ? const Color(0xFF16A34A)
        : meta.status >= 300 && meta.status < 400
            ? const Color(0xFFCA8A04)
            : meta.status >= 400
                ? const Color(0xFFDC2626)
                : theme.mutedColor;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Tooltip(
              message: meta.status > 0
                  ? (meta.statusText.isNotEmpty
                      ? '${meta.status} ${meta.statusText}'
                      : '${meta.status}')
                  : 'No status line received',
              child: Container(
                width: 42,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  meta.status > 0 ? '${meta.status}' : '—',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    record.requestRelativePath,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${_formatTimestamp(meta.ranAt)} · ${meta.elapsedMs} ms · ${_formatSize(meta.size)}'
                    '${meta.mimeType.isNotEmpty ? ' · ${meta.mimeType}' : ''}',
                    style: TextStyle(fontSize: 11, color: theme.mutedColor),
                  ),
                ],
              ),
            ),
            if (meta.exitCode != 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'exit ${meta.exitCode}',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Colors.redAccent,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _formatTimestamp(DateTime t) {
    final d = t.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(2)} MB';
  }
}
