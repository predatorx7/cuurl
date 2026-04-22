import 'har_model.dart';

/// A node in the workspace tree. Every node has a relative path from the
/// workspace root ('' for the root folder itself).
sealed class WorkspaceNode {
  final String name;
  final String relativePath;
  WorkspaceFolder? parent;

  WorkspaceNode({
    required this.name,
    required this.relativePath,
    this.parent,
  });
}

class WorkspaceFolder extends WorkspaceNode {
  final List<WorkspaceNode> children;

  WorkspaceFolder({
    required super.name,
    required super.relativePath,
    super.parent,
    List<WorkspaceNode>? children,
  }) : children = children ?? [];
}

class WorkspaceRequest extends WorkspaceNode {
  HarEntry entry;

  WorkspaceRequest({
    required super.name,
    required super.relativePath,
    super.parent,
    required this.entry,
  });
}

enum WorkspaceFileKind { env, markdown, other }

class WorkspaceFile extends WorkspaceNode {
  final WorkspaceFileKind kind;

  WorkspaceFile({
    required super.name,
    required super.relativePath,
    super.parent,
    required this.kind,
  });
}

WorkspaceFileKind kindForFilename(String name) {
  final lower = name.toLowerCase();
  if (lower == '.env' || lower.startsWith('.env.')) return WorkspaceFileKind.env;
  if (lower.endsWith('.md') || lower.endsWith('.markdown')) return WorkspaceFileKind.markdown;
  return WorkspaceFileKind.other;
}

WorkspaceNode? findNodeByPath(WorkspaceFolder root, String relativePath) {
  if (relativePath.isEmpty) return root;
  for (final child in root.children) {
    if (child.relativePath == relativePath) return child;
    if (child is WorkspaceFolder) {
      final found = findNodeByPath(child, relativePath);
      if (found != null) return found;
    }
  }
  return null;
}
