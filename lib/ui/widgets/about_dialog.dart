import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// Keep these in sync with `pubspec.yaml`. Version is also reported in
/// HAR output as the `creator.version` field.
const String appDisplayName = 'cuUrl';
const String appVersion = '0.1.0';
const String appTagline = 'A desktop HTTP client on top of curl.';

Future<void> showCuurlAboutDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => const _AboutDialog(),
  );
}

class _AboutDialog extends StatelessWidget {
  const _AboutDialog();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.asset(
                  'assets/cuurl.png',
                  width: 84,
                  height: 84,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      color: theme.accentColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(Icons.bolt, size: 48, color: theme.accentColor),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                appDisplayName,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Version $appVersion',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.mutedColor,
                  fontFamily: 'monospace',
                ),
              ),
              const SizedBox(height: 14),
              Text(
                appTagline,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: theme.colorScheme.onSurface),
              ),
              const SizedBox(height: 18),
              Divider(height: 1, color: theme.dividerColor),
              const SizedBox(height: 12),
              _InfoRow(label: 'Built with', value: 'Flutter · Dart'),
              _InfoRow(label: 'HTTP engine', value: 'System curl'),
              _InfoRow(label: 'Storage', value: 'Per-request .har files on disk'),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(
                        text: '$appDisplayName $appVersion',
                      ));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Version copied')),
                      );
                    },
                    child: const Text('Copy version'),
                  ),
                  const SizedBox(width: 6),
                  ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: TextStyle(fontSize: 11.5, color: theme.mutedColor),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }
}
