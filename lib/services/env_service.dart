import 'dart:io';
import 'package:path/path.dart' as p;

final _varPattern = RegExp(r'\{\{\s*([A-Za-z_][A-Za-z0-9_]*)\s*\}\}');

class ResolvedVar {
  final String name;
  final String? value;
  final String? sourcePath; // absolute path to the .env that supplied it

  ResolvedVar({required this.name, this.value, this.sourcePath});

  bool get isResolved => value != null;
}

class EnvLookup {
  /// Every distinct var used (in first-seen order).
  final List<ResolvedVar> vars;

  /// All .env files checked, from nearest to furthest.
  final List<String> candidatePaths;

  EnvLookup({required this.vars, required this.candidatePaths});

  Map<String, String> get map => {
        for (final v in vars)
          if (v.isResolved) v.name: v.value!,
      };
}

class EnvService {
  /// Extract all `{{NAME}}` tokens from any of the given strings.
  static Set<String> extractNames(Iterable<String> strings) {
    final names = <String>{};
    for (final s in strings) {
      if (s.isEmpty) continue;
      for (final m in _varPattern.allMatches(s)) {
        names.add(m.group(1)!);
      }
    }
    return names;
  }

  /// Walk from [startDir] up to the filesystem root, collecting .env paths.
  static List<String> findEnvFiles(String? startDir) {
    if (startDir == null || startDir.isEmpty) return const [];
    final results = <String>[];
    Directory dir = Directory(startDir);
    while (true) {
      final candidate = File(p.join(dir.path, '.env'));
      if (candidate.existsSync()) {
        results.add(candidate.path);
      }
      final parent = dir.parent;
      if (parent.path == dir.path) break;
      dir = parent;
    }
    return results;
  }

  /// Parse simple KEY=VALUE lines. Supports `export KEY=VALUE`, quoted values
  /// (single or double), and `#` comments. No variable interpolation inside.
  static Map<String, String> parseEnvFile(String path) {
    final out = <String, String>{};
    final file = File(path);
    if (!file.existsSync()) return out;
    final lines = file.readAsLinesSync();
    for (var raw in lines) {
      var line = raw.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      if (line.startsWith('export ')) line = line.substring(7).trim();
      final idx = line.indexOf('=');
      if (idx <= 0) continue;
      final key = line.substring(0, idx).trim();
      var value = line.substring(idx + 1);
      // Strip trailing inline comments only if value is unquoted
      if (!(value.startsWith('"') || value.startsWith("'"))) {
        final hash = value.indexOf(' #');
        if (hash != -1) value = value.substring(0, hash);
        value = value.trim();
      } else {
        final quote = value[0];
        final end = value.lastIndexOf(quote);
        if (end > 0) value = value.substring(1, end);
      }
      if (!out.containsKey(key)) out[key] = value;
    }
    return out;
  }

  /// Given a list of strings containing `{{VAR}}` tokens and a starting
  /// directory, resolve each var from the closest .env file upward.
  EnvLookup resolveFor({
    required Iterable<String> strings,
    required String? startDir,
  }) {
    final names = extractNames(strings);
    final envFiles = findEnvFiles(startDir);

    // Merge env files nearest-first; nearest wins.
    final merged = <String, String>{};
    final sourceOf = <String, String>{};
    for (final path in envFiles) {
      final parsed = parseEnvFile(path);
      parsed.forEach((k, v) {
        if (!merged.containsKey(k)) {
          merged[k] = v;
          sourceOf[k] = path;
        }
      });
    }

    final results = names
        .map((n) => ResolvedVar(
              name: n,
              value: merged[n],
              sourcePath: sourceOf[n],
            ))
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    return EnvLookup(vars: results, candidatePaths: envFiles);
  }

  /// Substitute `{{VAR}}` tokens in [s] using [values]. Missing vars are
  /// left in place so the user can see what failed to resolve.
  static String substitute(String s, Map<String, String> values) {
    return s.replaceAllMapped(_varPattern, (m) {
      final name = m.group(1)!;
      return values[name] ?? m.group(0)!;
    });
  }
}
