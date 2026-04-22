import 'package:flutter/material.dart';

import '../../models/workspace.dart';
import '../../services/storage_service.dart';

Future<void> showTextFileEditor(
  BuildContext context,
  StorageService storage,
  WorkspaceFile file, {
  String? initialContent,
}) async {
  final controller = TextEditingController(
    text: initialContent ?? await storage.readTextFile(file.relativePath),
  );
  final originalText = controller.text;
  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(builder: (ctx, setLocal) {
        final dirty = controller.text != originalText;

        Future<void> save() async {
          await storage.writeTextFile(file.relativePath, controller.text);
          if (!ctx.mounted) return;
          Navigator.of(ctx).pop();
        }

        return AlertDialog(
          title: Row(
            children: [
              Icon(_iconFor(file.kind), size: 16),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  file.relativePath,
                  style: const TextStyle(fontSize: 13, fontFamily: 'monospace'),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 680,
            height: 420,
            child: TextField(
              controller: controller,
              maxLines: null,
              expands: true,
              textAlignVertical: TextAlignVertical.top,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                hintText: _hintFor(file.kind),
              ),
              onChanged: (_) => setLocal(() {}),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: dirty ? save : null,
              child: const Text('Save'),
            ),
          ],
        );
      });
    },
  );
}

IconData _iconFor(WorkspaceFileKind kind) {
  switch (kind) {
    case WorkspaceFileKind.env:
      return Icons.key_outlined;
    case WorkspaceFileKind.markdown:
      return Icons.description_outlined;
    case WorkspaceFileKind.other:
      return Icons.insert_drive_file_outlined;
  }
}

String _hintFor(WorkspaceFileKind kind) {
  switch (kind) {
    case WorkspaceFileKind.env:
      return 'KEY=value\nANOTHER_KEY=value';
    case WorkspaceFileKind.markdown:
      return '# Notes';
    case WorkspaceFileKind.other:
      return '';
  }
}
