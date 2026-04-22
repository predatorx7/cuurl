import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../state/app_state.dart';

/// Modal for pasting a curl command. Returns true if a tab was created.
Future<bool> showImportCurlDialog(BuildContext context, AppState state, {String? initialText}) async {
  final controller = TextEditingController(text: initialText ?? '');
  String? error;

  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(builder: (ctx, setLocal) {
        Future<void> submit() async {
          try {
            await state.importCurlString(controller.text);
            if (!ctx.mounted) return;
            Navigator.of(ctx).pop(true);
          } catch (e) {
            setLocal(() => error = e.toString());
          }
        }

        return AlertDialog(
          title: const Text('Import cURL'),
          content: SizedBox(
            width: 640,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Paste a curl command. Line continuations with \\ are supported.',
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    TextButton.icon(
                      icon: const Icon(Icons.content_paste, size: 14),
                      label: const Text('Paste from clipboard'),
                      onPressed: () async {
                        final data = await Clipboard.getData('text/plain');
                        if (data?.text != null) {
                          controller.text = data!.text!;
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280, minHeight: 140),
                  child: TextField(
                    controller: controller,
                    autofocus: true,
                    maxLines: null,
                    expands: true,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
                    decoration: const InputDecoration(
                      hintText: "curl 'https://...' -H 'Accept: application/json'",
                    ),
                  ),
                ),
                if (error != null) ...[
                  const SizedBox(height: 8),
                  Text(error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: submit,
              child: const Text('Import'),
            ),
          ],
        );
      });
    },
  );

  return result == true;
}

/// Attempt to import the clipboard content as a curl command. Shows a snackbar
/// on failure; returns true on success.
Future<bool> importCurlFromClipboard(BuildContext context, AppState state) async {
  final data = await Clipboard.getData('text/plain');
  final text = data?.text?.trim() ?? '';
  if (!context.mounted) return false;
  if (text.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Clipboard is empty')),
    );
    return false;
  }
  try {
    await state.importCurlString(text);
    if (!context.mounted) return true;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Imported curl from clipboard')),
    );
    return true;
  } catch (_) {
    if (!context.mounted) return false;
    return showImportCurlDialog(context, state, initialText: text);
  }
}

/// Reads a HAR file (JSON) and imports its entries.
Future<void> importHarFromFile(BuildContext context, AppState state) async {
  final result = await FilePicker.pickFiles(
    dialogTitle: 'Import HAR',
    type: FileType.custom,
    allowedExtensions: ['har', 'json'],
  );
  if (result == null || result.files.single.path == null) return;

  try {
    final file = File(result.files.single.path!);
    final content = await file.readAsString();
    final map = jsonDecode(content) as Map<String, dynamic>;
    final count = await state.importHarJson(map);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Imported $count request${count == 1 ? '' : 's'}')),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to import HAR: $e')),
      );
    }
  }
}
