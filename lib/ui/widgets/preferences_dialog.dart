import 'package:flutter/material.dart';

import '../../services/settings_service.dart';

Future<void> showPreferencesDialog(
  BuildContext context,
  SettingsService settings,
) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _PreferencesDialog(settings: settings),
  );
}

class _PreferencesDialog extends StatefulWidget {
  final SettingsService settings;
  const _PreferencesDialog({required this.settings});

  @override
  State<_PreferencesDialog> createState() => _PreferencesDialogState();
}

class _PreferencesDialogState extends State<_PreferencesDialog> {
  late final TextEditingController _thresholdCtrl;
  late final TextEditingController _maxRunsCtrl;

  @override
  void initState() {
    super.initState();
    _thresholdCtrl = TextEditingController(
      text: (widget.settings.externalizeThresholdBytes / 1024)
          .toStringAsFixed(0),
    );
    _maxRunsCtrl = TextEditingController(
      text: widget.settings.maxRunsPerRequest.toString(),
    );
  }

  @override
  void dispose() {
    _thresholdCtrl.dispose();
    _maxRunsCtrl.dispose();
    super.dispose();
  }

  void _commitNumbers() {
    final t = int.tryParse(_thresholdCtrl.text.trim());
    if (t != null) widget.settings.setExternalizeThresholdBytes(t * 1024);
    final r = int.tryParse(_maxRunsCtrl.text.trim());
    if (r != null) widget.settings.setMaxRunsPerRequest(r);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    return AlertDialog(
      title: const Text('Preferences'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: ListenableBuilder(
          listenable: s,
          builder: (ctx, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Show request progress'),
                subtitle: const Text('Live progress while a request runs'),
                value: s.showRequestProgress,
                onChanged: s.setShowRequestProgress,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Use platform menu bar'),
                subtitle: const Text('Native menu bar (macOS)'),
                value: s.usePlatformMenuBar,
                onChanged: s.setUsePlatformMenuBar,
              ),
              const Divider(),
              _numberRow(
                label: 'Externalize response body over',
                hint: 'Larger bodies move to a side file',
                suffix: 'KB',
                controller: _thresholdCtrl,
              ),
              const SizedBox(height: 8),
              _numberRow(
                label: 'Max runs kept per request',
                hint: 'Older runs are deleted',
                suffix: 'runs',
                controller: _maxRunsCtrl,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            _commitNumbers();
            Navigator.of(context).pop();
          },
          child: const Text('Close'),
        ),
      ],
    );
  }

  Widget _numberRow({
    required String label,
    required String hint,
    required String suffix,
    required TextEditingController controller,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 13)),
                Text(
                  hint,
                  style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 100,
            child: TextField(
              controller: controller,
              textAlign: TextAlign.end,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(suffixText: suffix),
              onSubmitted: (_) => _commitNumbers(),
            ),
          ),
        ],
      ),
    );
  }
}
