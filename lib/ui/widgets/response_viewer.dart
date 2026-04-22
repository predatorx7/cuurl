import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/har_model.dart';
import '../../models/run_metadata.dart';
import '../../state/app_state.dart';
import '../theme/app_theme.dart';
import 'body_search.dart';

const int _bodyDisplayCapBytes = 256 * 1024;

class ResponseViewer extends StatefulWidget {
  final RequestTabItem tab;
  final AppState state;
  const ResponseViewer({super.key, required this.tab, required this.state});

  @override
  State<ResponseViewer> createState() => _ResponseViewerState();
}

class _ResponseViewerState extends State<ResponseViewer> with TickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final viewedRun = widget.tab.viewedRun;
    // If viewing a past run, synthesize a response from its metadata.
    final HarResponse? res = viewedRun != null
        ? viewedRun.metadata.toHarResponse(inlineBody: viewedRun.body)
        : widget.tab.entry.response;
    final bodyText = viewedRun?.body ?? widget.tab.run.responseBody;
    final consoleText = viewedRun != null
        ? 'Viewing cached run from ${viewedRun.metadata.ranAt.toLocal()}'
        : widget.tab.run.console;

    return Container(
      color: theme.panelColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ResponseHeader(
            response: res,
            run: widget.tab.run,
            viewedRun: viewedRun,
            onReturnToLatest: () => widget.state.viewLatestRun(),
          ),
          if (widget.tab.run.isRunning &&
              widget.state.settings.showRequestProgress)
            LinearProgressIndicator(
              minHeight: 2,
              value: widget.tab.run.contentLength != null &&
                      widget.tab.run.contentLength! > 0
                  ? (widget.tab.run.bytesReceived /
                          widget.tab.run.contentLength!)
                      .clamp(0.0, 1.0)
                  : null,
              backgroundColor: theme.dividerColor,
              color: theme.accentColor,
            ),
          Divider(height: 1, color: theme.dividerColor),
          TabBar(controller: _tabs, tabs: [
            const Tab(text: 'Body'),
            const Tab(text: 'Headers'),
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Runs'),
                  if (widget.tab.runsHistory.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: theme.mutedColor.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${widget.tab.runsHistory.length}',
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Tab(text: 'Console'),
          ]),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _BodyView(
                  text: bodyText,
                  mimeType: res?.content.mimeType ?? '',
                ),
                _HeadersView(headers: res?.headers ?? const []),
                _RunsView(
                  tab: widget.tab,
                  onSelect: widget.state.viewRun,
                  onReturnToLatest: () => widget.state.viewLatestRun(),
                ),
                _ConsoleView(text: consoleText),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ResponseHeader extends StatelessWidget {
  final HarResponse? response;
  final RunState run;
  final RunView? viewedRun;
  final VoidCallback onReturnToLatest;
  const _ResponseHeader({
    required this.response,
    required this.run,
    required this.viewedRun,
    required this.onReturnToLatest,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = response?.status ?? 0;
    final statusColor = status >= 200 && status < 300
        ? const Color(0xFF16A34A)
        : status >= 300 && status < 400
            ? const Color(0xFFCA8A04)
            : status >= 400
                ? const Color(0xFFDC2626)
                : theme.mutedColor;

    final bodySize = response?.content.size ?? 0;
    final isHistorical = viewedRun != null;
    final ranAt = viewedRun?.metadata.ranAt ?? run.ranAt;
    final elapsedMs = viewedRun != null
        ? viewedRun!.metadata.elapsedMs
        : run.elapsed.inMilliseconds;
    final exitCode = viewedRun?.metadata.exitCode ?? run.exitCode;
    final statusText = response?.statusText ?? '';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Text(
            isHistorical ? 'Cached run' : 'Response',
            style: TextStyle(
              fontSize: 11,
              letterSpacing: 0.8,
              color: isHistorical ? theme.accentColor : theme.mutedColor,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 14),
          if (ranAt != null) ...[
            Tooltip(
              message: status > 0
                  ? (statusText.isNotEmpty ? '$status $statusText' : '$status')
                  : 'No status line received',
              child: _Chip(
                color: statusColor,
                label: status > 0 ? '$status' : '—',
              ),
            ),
            const SizedBox(width: 8),
            _Chip(label: '$elapsedMs ms'),
            const SizedBox(width: 8),
            _Chip(label: _formatSize(bodySize)),
            if (exitCode != 0) ...[
              const SizedBox(width: 8),
              _Chip(color: Colors.redAccent, label: 'exit $exitCode'),
            ],
            if (isHistorical) ...[
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: onReturnToLatest,
                icon: const Icon(Icons.arrow_forward, size: 13),
                label: const Text('Latest'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ] else if (run.isRunning) ...[
            _Chip(
              color: theme.accentColor,
              label: run.contentLength != null
                  ? '${_formatSize(run.bytesReceived)} / ${_formatSize(run.contentLength!)}'
                  : _formatSize(run.bytesReceived),
            ),
          ] else
            Text(
              'Not yet run',
              style: TextStyle(color: theme.mutedColor, fontSize: 12),
            ),
        ],
      ),
    );
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(2)} MB';
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final Color? color;
  const _Chip({required this.label, this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = color ?? theme.mutedColor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, color: c, fontWeight: FontWeight.w600),
      ),
    );
  }
}

enum _BodyFormat { json, xml, plain }

BodyFormatHint _toHint(_BodyFormat f) {
  switch (f) {
    case _BodyFormat.json:
      return BodyFormatHint.json;
    case _BodyFormat.xml:
      return BodyFormatHint.xml;
    case _BodyFormat.plain:
      return BodyFormatHint.plain;
  }
}

class _BodyView extends StatefulWidget {
  final String text;
  final String mimeType;
  const _BodyView({required this.text, required this.mimeType});

  @override
  State<_BodyView> createState() => _BodyViewState();
}

class _BodyViewState extends State<_BodyView> {
  bool _pretty = true;
  bool _searchOpen = false;
  final TextEditingController _searchCtrl = TextEditingController();
  SearchMode _searchMode = SearchMode.text;

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final raw = widget.text;

    if (raw.isEmpty) {
      return Container(
        color: theme.scaffoldBackgroundColor,
        padding: const EdgeInsets.all(16),
        child: SelectableText(
          'No response yet.',
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 12.5,
            color: theme.mutedColor,
          ),
        ),
      );
    }

    final format = _detectFormat(widget.mimeType, raw);
    final truncated = raw.length > _bodyDisplayCapBytes;
    final visibleText = truncated ? raw.substring(0, _bodyDisplayCapBytes) : raw;
    final query = _searchCtrl.text;
    final searching = _searchOpen && query.isNotEmpty;

    SearchOutcome? outcome;
    if (searching) {
      outcome = runBodySearch(
        source: raw,
        query: query,
        mode: _searchMode,
        format: _toHint(format),
      );
    }

    // Don't attempt to pretty-print a truncated body — a cut-off JSON doc
    // would fail to parse and XML indentation could be misleading.
    final effectivePretty = _pretty && !truncated && !searching;
    final sourceForDisplay = searching ? (outcome!.display) : visibleText;
    final displayText = effectivePretty
        ? _prettyPrint(sourceForDisplay, format)
        : sourceForDisplay;
    final baseStyle = TextStyle(
      fontFamily: 'monospace',
      fontSize: 12.5,
      height: 1.45,
      color: theme.colorScheme.onSurface,
    );

    Widget content;
    if (!searching && effectivePretty && format == _BodyFormat.json) {
      content = SelectableText.rich(
        TextSpan(children: _highlightJson(displayText, baseStyle, theme)),
      );
    } else if (!searching && effectivePretty && format == _BodyFormat.xml) {
      content = SelectableText.rich(
        TextSpan(children: _highlightXml(displayText, baseStyle, theme)),
      );
    } else {
      content = SelectableText(displayText, style: baseStyle);
    }

    return Container(
      color: theme.scaffoldBackgroundColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _BodyToolbar(
            format: format,
            mimeType: widget.mimeType,
            pretty: _pretty,
            prettyAvailable: format != _BodyFormat.plain && !truncated && !searching,
            totalBytes: raw.length,
            searchOpen: _searchOpen,
            onToggle: (v) => setState(() => _pretty = v),
            onCopy: () => _copyFullBody(context, raw),
            onSave: () => _saveBodyToFile(context, raw, format),
            onToggleSearch: () => setState(() => _searchOpen = !_searchOpen),
          ),
          if (_searchOpen)
            BodySearchBar(
              controller: _searchCtrl,
              mode: _searchMode,
              format: _toHint(format),
              onModeChanged: (m) => setState(() => _searchMode = m),
              onClose: () => setState(() {
                _searchOpen = false;
                _searchCtrl.clear();
              }),
              matchCount: outcome?.matchCount ?? 0,
              error: outcome?.error,
            ),
          if (truncated)
            _TruncationBanner(
              shownBytes: visibleText.length,
              totalBytes: raw.length,
            ),
          Divider(height: 1, color: theme.dividerColor),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: content,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _copyFullBody(BuildContext context, String raw) async {
    await Clipboard.setData(ClipboardData(text: raw));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Copied ${_formatBytes(raw.length)} to clipboard')),
    );
  }

  Future<void> _saveBodyToFile(
    BuildContext context,
    String raw,
    _BodyFormat format,
  ) async {
    final suggested = switch (format) {
      _BodyFormat.json => 'response.json',
      _BodyFormat.xml => 'response.xml',
      _BodyFormat.plain => 'response.txt',
    };
    final path = await FilePicker.saveFile(
      dialogTitle: 'Save response',
      fileName: suggested,
    );
    if (path == null) return;
    try {
      await File(path).writeAsString(raw);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved ${_formatBytes(raw.length)} to $path')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to save: $e')),
      );
    }
  }
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / 1024 / 1024).toStringAsFixed(2)} MB';
}

class _TruncationBanner extends StatelessWidget {
  final int shownBytes;
  final int totalBytes;
  const _TruncationBanner({required this.shownBytes, required this.totalBytes});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      color: theme.accentColor.withValues(alpha: 0.08),
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 13, color: theme.accentColor),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Response is large — showing ${_formatBytes(shownBytes)} of ${_formatBytes(totalBytes)}. Use Copy or Save to get the full body.',
              style: TextStyle(fontSize: 11, color: theme.colorScheme.onSurface),
            ),
          ),
        ],
      ),
    );
  }
}

class _BodyToolbar extends StatelessWidget {
  final _BodyFormat format;
  final String mimeType;
  final bool pretty;
  final bool prettyAvailable;
  final int totalBytes;
  final bool searchOpen;
  final ValueChanged<bool> onToggle;
  final VoidCallback onCopy;
  final VoidCallback onSave;
  final VoidCallback onToggleSearch;

  const _BodyToolbar({
    required this.format,
    required this.mimeType,
    required this.pretty,
    required this.prettyAvailable,
    required this.totalBytes,
    required this.searchOpen,
    required this.onToggle,
    required this.onCopy,
    required this.onSave,
    required this.onToggleSearch,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = switch (format) {
      _BodyFormat.json => 'JSON',
      _BodyFormat.xml => 'XML',
      _BodyFormat.plain => mimeType.isEmpty ? 'TEXT' : mimeType,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: theme.mutedColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.6,
                color: theme.mutedColor,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            _formatBytes(totalBytes),
            style: TextStyle(fontSize: 11, color: theme.mutedColor),
          ),
          const Spacer(),
          IconButton(
            onPressed: onToggleSearch,
            icon: Icon(
              searchOpen ? Icons.search_off : Icons.search,
              size: 14,
              color: searchOpen ? theme.accentColor : null,
            ),
            tooltip: 'Search body',
            splashRadius: 12,
            padding: const EdgeInsets.all(4),
            constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
          ),
          IconButton(
            onPressed: onCopy,
            icon: const Icon(Icons.copy_outlined, size: 14),
            tooltip: 'Copy full body',
            splashRadius: 12,
            padding: const EdgeInsets.all(4),
            constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
          ),
          IconButton(
            onPressed: onSave,
            icon: const Icon(Icons.download_outlined, size: 14),
            tooltip: 'Save to file…',
            splashRadius: 12,
            padding: const EdgeInsets.all(4),
            constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
          ),
          if (prettyAvailable) ...[
            const SizedBox(width: 6),
            _SegToggle(
              leftLabel: 'Pretty',
              rightLabel: 'Raw',
              leftSelected: pretty,
              onChanged: (leftSelected) => onToggle(leftSelected),
            ),
          ],
        ],
      ),
    );
  }
}

class _SegToggle extends StatelessWidget {
  final String leftLabel;
  final String rightLabel;
  final bool leftSelected;
  final ValueChanged<bool> onChanged;

  const _SegToggle({
    required this.leftLabel,
    required this.rightLabel,
    required this.leftSelected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: theme.dividerColor),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _segButton(theme, leftLabel, leftSelected, () => onChanged(true)),
          Container(width: 1, height: 22, color: theme.dividerColor),
          _segButton(theme, rightLabel, !leftSelected, () => onChanged(false)),
        ],
      ),
    );
  }

  Widget _segButton(ThemeData theme, String label, bool selected, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        color: selected ? theme.accentColor.withValues(alpha: 0.14) : null,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: selected ? theme.accentColor : theme.mutedColor,
          ),
        ),
      ),
    );
  }
}

_BodyFormat _detectFormat(String mimeType, String text) {
  final m = mimeType.toLowerCase();
  if (m.contains('json')) return _BodyFormat.json;
  if (m.contains('xml') || m.contains('html')) return _BodyFormat.xml;
  final t = text.trimLeft();
  if (t.startsWith('{') || t.startsWith('[')) return _BodyFormat.json;
  if (t.startsWith('<')) return _BodyFormat.xml;
  return _BodyFormat.plain;
}

String _prettyPrint(String text, _BodyFormat format) {
  switch (format) {
    case _BodyFormat.json:
      try {
        return const JsonEncoder.withIndent('  ').convert(jsonDecode(text));
      } catch (_) {
        return text;
      }
    case _BodyFormat.xml:
      return _prettyXml(text);
    case _BodyFormat.plain:
      return text;
  }
}

String _prettyXml(String source) {
  // Split on tag boundaries, then indent based on open/close/self-close.
  final normalized = source.replaceAll(RegExp(r'>\s+<'), '><');
  final parts = <String>[];
  int i = 0;
  while (i < normalized.length) {
    if (normalized[i] == '<') {
      final end = normalized.indexOf('>', i);
      if (end < 0) {
        parts.add(normalized.substring(i));
        break;
      }
      parts.add(normalized.substring(i, end + 1));
      i = end + 1;
    } else {
      final next = normalized.indexOf('<', i);
      final segment = next < 0 ? normalized.substring(i) : normalized.substring(i, next);
      if (segment.trim().isNotEmpty) parts.add(segment);
      if (next < 0) break;
      i = next;
    }
  }

  final buf = StringBuffer();
  int indent = 0;
  for (final part in parts) {
    final isTag = part.startsWith('<') && part.endsWith('>');
    final isClose = isTag && part.startsWith('</');
    final isSelfClose = isTag && part.endsWith('/>');
    final isDecl = isTag && (part.startsWith('<?') || part.startsWith('<!'));
    if (isClose) indent = (indent - 1).clamp(0, 999);
    buf.write('  ' * indent);
    buf.writeln(part.trim());
    if (isTag && !isClose && !isSelfClose && !isDecl) indent++;
  }
  return buf.toString().trimRight();
}

class _JsonPalette {
  final Color key;
  final Color string;
  final Color number;
  final Color keyword;
  final Color brace;
  final Color punct;
  const _JsonPalette({
    required this.key,
    required this.string,
    required this.number,
    required this.keyword,
    required this.brace,
    required this.punct,
  });
}

_JsonPalette _jsonPalette(ThemeData theme) {
  final dark = theme.brightness == Brightness.dark;
  return _JsonPalette(
    key: dark ? const Color(0xFF7DD3FC) : const Color(0xFF0369A1),
    string: dark ? const Color(0xFF86EFAC) : const Color(0xFF15803D),
    number: dark ? const Color(0xFFFCA5A5) : const Color(0xFFB45309),
    keyword: dark ? const Color(0xFFC4B5FD) : const Color(0xFF7C3AED),
    brace: dark ? const Color(0xFFE5E7EB) : const Color(0xFF374151),
    punct: theme.mutedColor,
  );
}

class _XmlPalette {
  final Color bracket;
  final Color tag;
  final Color attr;
  final Color value;
  final Color comment;
  const _XmlPalette({
    required this.bracket,
    required this.tag,
    required this.attr,
    required this.value,
    required this.comment,
  });
}

_XmlPalette _xmlPalette(ThemeData theme) {
  final dark = theme.brightness == Brightness.dark;
  return _XmlPalette(
    bracket: theme.mutedColor,
    tag: dark ? const Color(0xFF7DD3FC) : const Color(0xFF0369A1),
    attr: dark ? const Color(0xFFFCA5A5) : const Color(0xFFB45309),
    value: dark ? const Color(0xFF86EFAC) : const Color(0xFF15803D),
    comment: theme.mutedColor,
  );
}

bool _isJsonDigit(String ch) => ch.codeUnitAt(0) >= 0x30 && ch.codeUnitAt(0) <= 0x39;

List<TextSpan> _highlightJson(String text, TextStyle base, ThemeData theme) {
  final c = _jsonPalette(theme);
  final spans = <TextSpan>[];
  int i = 0;
  final buf = StringBuffer();

  void flushPlain() {
    if (buf.isEmpty) return;
    spans.add(TextSpan(text: buf.toString(), style: base));
    buf.clear();
  }

  while (i < text.length) {
    final ch = text[i];
    if (ch == '"') {
      flushPlain();
      int j = i + 1;
      while (j < text.length) {
        if (text[j] == '\\' && j + 1 < text.length) {
          j += 2;
          continue;
        }
        if (text[j] == '"') {
          j++;
          break;
        }
        j++;
      }
      int k = j;
      while (k < text.length && (text[k] == ' ' || text[k] == '\t')) {
        k++;
      }
      final isKey = k < text.length && text[k] == ':';
      spans.add(TextSpan(
        text: text.substring(i, j),
        style: base.copyWith(color: isKey ? c.key : c.string),
      ));
      i = j;
    } else if (_isJsonDigit(ch) ||
        (ch == '-' && i + 1 < text.length && _isJsonDigit(text[i + 1]))) {
      flushPlain();
      int j = i + 1;
      while (j < text.length) {
        final cj = text[j];
        if (_isJsonDigit(cj) ||
            cj == '.' ||
            cj == 'e' ||
            cj == 'E' ||
            cj == '+' ||
            cj == '-') {
          j++;
        } else {
          break;
        }
      }
      spans.add(TextSpan(text: text.substring(i, j), style: base.copyWith(color: c.number)));
      i = j;
    } else if (_matchesKeyword(text, i, 'true') ||
        _matchesKeyword(text, i, 'false') ||
        _matchesKeyword(text, i, 'null')) {
      flushPlain();
      final kw = text.startsWith('true', i)
          ? 'true'
          : text.startsWith('false', i)
              ? 'false'
              : 'null';
      spans.add(TextSpan(text: kw, style: base.copyWith(color: c.keyword)));
      i += kw.length;
    } else if (ch == '{' || ch == '}' || ch == '[' || ch == ']') {
      flushPlain();
      spans.add(TextSpan(text: ch, style: base.copyWith(color: c.brace)));
      i++;
    } else if (ch == ',' || ch == ':') {
      flushPlain();
      spans.add(TextSpan(text: ch, style: base.copyWith(color: c.punct)));
      i++;
    } else {
      buf.write(ch);
      i++;
    }
  }
  flushPlain();
  return spans;
}

bool _matchesKeyword(String text, int index, String kw) {
  if (!text.startsWith(kw, index)) return false;
  final after = index + kw.length;
  if (after >= text.length) return true;
  final code = text.codeUnitAt(after);
  final isAlpha = (code >= 0x41 && code <= 0x5A) || (code >= 0x61 && code <= 0x7A) || code == 0x5F;
  return !isAlpha;
}

List<TextSpan> _highlightXml(String text, TextStyle base, ThemeData theme) {
  final c = _xmlPalette(theme);
  final spans = <TextSpan>[];
  int i = 0;
  while (i < text.length) {
    if (text.startsWith('<!--', i)) {
      final end = text.indexOf('-->', i);
      final j = end < 0 ? text.length : end + 3;
      spans.add(TextSpan(
        text: text.substring(i, j),
        style: base.copyWith(color: c.comment, fontStyle: FontStyle.italic),
      ));
      i = j;
    } else if (text.startsWith('<![CDATA[', i)) {
      final end = text.indexOf(']]>', i);
      final j = end < 0 ? text.length : end + 3;
      spans.add(TextSpan(text: text.substring(i, j), style: base.copyWith(color: c.value)));
      i = j;
    } else if (text[i] == '<') {
      int end = text.indexOf('>', i);
      if (end < 0) {
        spans.add(TextSpan(text: text.substring(i), style: base));
        break;
      }
      _emitXmlTag(text.substring(i, end + 1), base, c, spans);
      i = end + 1;
    } else {
      int next = text.indexOf('<', i);
      if (next < 0) next = text.length;
      spans.add(TextSpan(text: text.substring(i, next), style: base));
      i = next;
    }
  }
  return spans;
}

void _emitXmlTag(String tag, TextStyle base, _XmlPalette c, List<TextSpan> spans) {
  int i = 0;
  if (tag.startsWith('</')) {
    spans.add(TextSpan(text: '</', style: base.copyWith(color: c.bracket)));
    i = 2;
  } else if (tag.startsWith('<?') || tag.startsWith('<!')) {
    spans.add(TextSpan(text: tag, style: base.copyWith(color: c.tag, fontStyle: FontStyle.italic)));
    return;
  } else {
    spans.add(TextSpan(text: '<', style: base.copyWith(color: c.bracket)));
    i = 1;
  }
  int j = i;
  while (j < tag.length) {
    final ch = tag[j];
    if (ch == ' ' || ch == '\t' || ch == '\n' || ch == '>' || ch == '/') break;
    j++;
  }
  spans.add(TextSpan(
    text: tag.substring(i, j),
    style: base.copyWith(color: c.tag, fontWeight: FontWeight.w600),
  ));
  i = j;

  while (i < tag.length) {
    final ch = tag[i];
    if (ch == '>') {
      spans.add(TextSpan(text: '>', style: base.copyWith(color: c.bracket)));
      i++;
      continue;
    }
    if (ch == '/' && i + 1 < tag.length && tag[i + 1] == '>') {
      spans.add(TextSpan(text: '/>', style: base.copyWith(color: c.bracket)));
      i += 2;
      continue;
    }
    if (ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r') {
      spans.add(TextSpan(text: ch, style: base));
      i++;
      continue;
    }
    int k = i;
    while (k < tag.length) {
      final ck = tag[k];
      if (ck == '=' || ck == ' ' || ck == '\t' || ck == '>' || ck == '/') break;
      k++;
    }
    if (k > i) {
      spans.add(TextSpan(text: tag.substring(i, k), style: base.copyWith(color: c.attr)));
      i = k;
    }
    if (i < tag.length && tag[i] == '=') {
      spans.add(TextSpan(text: '=', style: base.copyWith(color: c.bracket)));
      i++;
      if (i < tag.length && (tag[i] == '"' || tag[i] == "'")) {
        final quote = tag[i];
        int m = i + 1;
        while (m < tag.length && tag[m] != quote) {
          m++;
        }
        if (m < tag.length) m++;
        spans.add(TextSpan(text: tag.substring(i, m), style: base.copyWith(color: c.value)));
        i = m;
      }
    }
  }
}

class _HeadersView extends StatelessWidget {
  final List<HarHeader> headers;
  const _HeadersView({required this.headers});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (headers.isEmpty) {
      return Center(
        child: Text('No response headers', style: TextStyle(color: theme.mutedColor, fontSize: 12)),
      );
    }
    return Container(
      color: theme.scaffoldBackgroundColor,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: headers.length,
        separatorBuilder: (context, index) => Divider(height: 1, color: theme.dividerColor),
        itemBuilder: (context, index) {
          final h = headers[index];
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 220,
                  child: SelectableText(
                    h.name,
                    style: const TextStyle(fontSize: 12.5, fontFamily: 'monospace', fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SelectableText(
                    h.value,
                    style: const TextStyle(fontSize: 12.5, fontFamily: 'monospace'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _RunsView extends StatelessWidget {
  final RequestTabItem tab;
  final Future<void> Function(RunRecord) onSelect;
  final VoidCallback onReturnToLatest;

  const _RunsView({
    required this.tab,
    required this.onSelect,
    required this.onReturnToLatest,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final runs = tab.runsHistory;
    final selectedTs = tab.viewedRun?.timestamp;

    if (runs.isEmpty) {
      return Container(
        color: theme.scaffoldBackgroundColor,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'No saved runs yet — run this request to start building history.',
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.mutedColor, fontSize: 12),
            ),
          ),
        ),
      );
    }

    return Container(
      color: theme.scaffoldBackgroundColor,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        itemCount: runs.length,
        separatorBuilder: (ctx, _) => Divider(height: 1, color: theme.dividerColor),
        itemBuilder: (ctx, i) {
          final r = runs[i];
          final meta = r.metadata;
          final isSelected = r.timestamp == selectedTs;
          final isCurrent = selectedTs == null && i == 0;
          final statusColor = meta.status >= 200 && meta.status < 300
              ? const Color(0xFF16A34A)
              : meta.status >= 300 && meta.status < 400
                  ? const Color(0xFFCA8A04)
                  : meta.status >= 400
                      ? const Color(0xFFDC2626)
                      : theme.mutedColor;
          return InkWell(
            onTap: () {
              if (isCurrent) {
                onReturnToLatest();
              } else {
                onSelect(r);
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              color: isSelected || isCurrent
                  ? theme.accentColor.withValues(alpha: 0.10)
                  : null,
              child: Row(
                children: [
                  Tooltip(
                    message: meta.status > 0
                        ? (meta.statusText.isNotEmpty
                            ? '${meta.status} ${meta.statusText}'
                            : '${meta.status}')
                        : 'No status line received',
                    child: _Chip(
                      color: statusColor,
                      label: meta.status > 0 ? '${meta.status}' : '—',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              _formatTimestamp(meta.ranAt),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                fontFamily: 'monospace',
                              ),
                            ),
                            if (isCurrent) ...[
                              const SizedBox(width: 6),
                              Text(
                                'latest',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: theme.accentColor,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${meta.elapsedMs} ms · ${_formatSizeStandalone(meta.size)}'
                          '${meta.mimeType.isNotEmpty ? ' · ${meta.mimeType}' : ''}'
                          '${meta.bodyExternalized ? ' · externalized' : ''}',
                          style: TextStyle(fontSize: 11, color: theme.mutedColor),
                        ),
                      ],
                    ),
                  ),
                  if (meta.exitCode != 0)
                    _Chip(color: Colors.redAccent, label: 'exit ${meta.exitCode}'),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  String _formatTimestamp(DateTime t) {
    final d = t.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
  }
}

String _formatSizeStandalone(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / 1024 / 1024).toStringAsFixed(2)} MB';
}

class _ConsoleView extends StatelessWidget {
  final String text;
  const _ConsoleView({required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      color: theme.scaffoldBackgroundColor,
      padding: const EdgeInsets.all(16),
      child: SingleChildScrollView(
        child: SelectableText(
          text.isEmpty ? 'No console output.' : text,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 12,
            color: text.isEmpty ? theme.mutedColor : theme.colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}
