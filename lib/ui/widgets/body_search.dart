import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:json_path/json_path.dart';
import 'package:xml/xml.dart';
import 'package:xml/xpath.dart';

enum BodyFormatHint { json, xml, plain }

enum SearchMode { text, regex, path }

class SearchOutcome {
  final String display;
  final int matchCount;
  final String? error;

  const SearchOutcome({
    required this.display,
    required this.matchCount,
    this.error,
  });

  bool get hasError => error != null;
}

SearchOutcome runBodySearch({
  required String source,
  required String query,
  required SearchMode mode,
  required BodyFormatHint format,
}) {
  if (query.isEmpty) {
    return const SearchOutcome(display: '', matchCount: 0);
  }

  switch (mode) {
    case SearchMode.text:
      return _searchText(source, query);
    case SearchMode.regex:
      return _searchRegex(source, query);
    case SearchMode.path:
      switch (format) {
        case BodyFormatHint.json:
          return _searchJsonPath(source, query);
        case BodyFormatHint.xml:
          return _searchXPath(source, query);
        case BodyFormatHint.plain:
          return const SearchOutcome(
            display: '',
            matchCount: 0,
            error: 'Path mode needs a JSON or XML body',
          );
      }
  }
}

SearchOutcome _searchText(String source, String query) {
  final q = query.toLowerCase();
  final lines = source.split('\n');
  final out = <String>[];
  int count = 0;
  for (var i = 0; i < lines.length; i++) {
    final occurrences = _countCaseInsensitive(lines[i], q);
    if (occurrences > 0) {
      count += occurrences;
      out.add('${(i + 1).toString().padLeft(6)} │ ${lines[i]}');
    }
  }
  return SearchOutcome(display: out.join('\n'), matchCount: count);
}

int _countCaseInsensitive(String line, String needleLower) {
  final hay = line.toLowerCase();
  int c = 0;
  int from = 0;
  while (true) {
    final idx = hay.indexOf(needleLower, from);
    if (idx < 0) break;
    c++;
    from = idx + needleLower.length;
  }
  return c;
}

SearchOutcome _searchRegex(String source, String query) {
  try {
    final re = RegExp(query, multiLine: true);
    final lines = source.split('\n');
    final out = <String>[];
    int count = 0;
    for (var i = 0; i < lines.length; i++) {
      final matches = re.allMatches(lines[i]).toList();
      if (matches.isNotEmpty) {
        count += matches.length;
        out.add('${(i + 1).toString().padLeft(6)} │ ${lines[i]}');
      }
    }
    return SearchOutcome(display: out.join('\n'), matchCount: count);
  } on FormatException catch (e) {
    return SearchOutcome(display: '', matchCount: 0, error: e.message);
  }
}

SearchOutcome _searchJsonPath(String source, String query) {
  dynamic parsed;
  try {
    parsed = jsonDecode(source);
  } catch (e) {
    return SearchOutcome(display: '', matchCount: 0, error: 'Body is not valid JSON');
  }
  try {
    final jp = JsonPath(query);
    final results = jp.read(parsed).toList();
    if (results.isEmpty) {
      return const SearchOutcome(display: '(no matches)', matchCount: 0);
    }
    final encoder = const JsonEncoder.withIndent('  ');
    final blocks = <String>[];
    for (final match in results) {
      blocks.add('// ${match.path}\n${encoder.convert(match.value)}');
    }
    return SearchOutcome(display: blocks.join('\n\n'), matchCount: results.length);
  } catch (e) {
    return SearchOutcome(display: '', matchCount: 0, error: e.toString());
  }
}

SearchOutcome _searchXPath(String source, String query) {
  XmlDocument doc;
  try {
    doc = XmlDocument.parse(source);
  } catch (e) {
    return SearchOutcome(display: '', matchCount: 0, error: 'Body is not valid XML');
  }
  try {
    // ignore: experimental_member_use
    final nodes = doc.xpath(query).toList();
    if (nodes.isEmpty) {
      return const SearchOutcome(display: '(no matches)', matchCount: 0);
    }
    final blocks = nodes.map((n) => n.toXmlString(pretty: true)).join('\n\n');
    return SearchOutcome(display: blocks, matchCount: nodes.length);
  } catch (e) {
    return SearchOutcome(display: '', matchCount: 0, error: e.toString());
  }
}

class BodySearchBar extends StatelessWidget {
  final TextEditingController controller;
  final SearchMode mode;
  final BodyFormatHint format;
  final ValueChanged<SearchMode> onModeChanged;
  final VoidCallback onClose;
  final int matchCount;
  final String? error;

  const BodySearchBar({
    super.key,
    required this.controller,
    required this.mode,
    required this.format,
    required this.onModeChanged,
    required this.onClose,
    required this.matchCount,
    required this.error,
  });

  String _pathLabel() {
    switch (format) {
      case BodyFormatHint.json:
        return 'JSONPath';
      case BodyFormatHint.xml:
        return 'XPath';
      case BodyFormatHint.plain:
        return 'Path';
    }
  }

  String _hint() {
    switch (mode) {
      case SearchMode.text:
        return 'Find text';
      case SearchMode.regex:
        return 'Regex pattern';
      case SearchMode.path:
        return format == BodyFormatHint.xml
            ? "e.g. //title or //book[@id='1']"
            : r"e.g. $..name or $.store.book[*]";
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      child: Row(
        children: [
          _ModePill(
            label: 'Text',
            active: mode == SearchMode.text,
            onTap: () => onModeChanged(SearchMode.text),
          ),
          const SizedBox(width: 4),
          _ModePill(
            label: 'Regex',
            active: mode == SearchMode.regex,
            onTap: () => onModeChanged(SearchMode.regex),
          ),
          if (format != BodyFormatHint.plain) ...[
            const SizedBox(width: 4),
            _ModePill(
              label: _pathLabel(),
              active: mode == SearchMode.path,
              onTap: () => onModeChanged(SearchMode.path),
            ),
          ],
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              style: const TextStyle(fontSize: 12.5, fontFamily: 'monospace'),
              decoration: InputDecoration(
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                hintText: _hint(),
                errorText: error,
                errorStyle: const TextStyle(fontSize: 10),
              ),
            ),
          ),
          const SizedBox(width: 10),
          if (controller.text.isNotEmpty && error == null)
            Text(
              matchCount == 0 ? 'no matches' : '$matchCount match${matchCount == 1 ? '' : 'es'}',
              style: TextStyle(fontSize: 11, color: theme.hintColor),
            ),
          IconButton(
            onPressed: onClose,
            icon: const Icon(Icons.close, size: 14),
            tooltip: 'Close search',
            splashRadius: 12,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
          ),
        ],
      ),
    );
  }
}

class _ModePill extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _ModePill({required this.label, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: active ? theme.colorScheme.primary.withValues(alpha: 0.16) : null,
          border: Border.all(
            color: active ? theme.colorScheme.primary : theme.dividerColor,
          ),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: active ? theme.colorScheme.primary : theme.hintColor,
          ),
        ),
      ),
    );
  }
}
