import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/har_model.dart';
import '../../state/app_state.dart';
import '../theme/app_theme.dart';
import 'body_search.dart';
import 'header_name_field.dart';
import 'variables_panel.dart';

class RequestEditor extends StatefulWidget {
  final AppState state;
  final RequestTabItem tab;
  final VoidCallback onRun;
  final VoidCallback onCopyCurl;
  final VoidCallback onImportCurl;

  const RequestEditor({
    super.key,
    required this.state,
    required this.tab,
    required this.onRun,
    required this.onCopyCurl,
    required this.onImportCurl,
  });

  @override
  State<RequestEditor> createState() => _RequestEditorState();
}

class _RequestEditorState extends State<RequestEditor> with TickerProviderStateMixin {
  late final TabController _tabs;
  late final TextEditingController _urlController;
  late final TextEditingController _bodyController;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    _urlController = TextEditingController(text: widget.tab.entry.request.url);
    _bodyController = TextEditingController(text: widget.tab.entry.request.postData?.text ?? '');
  }

  @override
  void didUpdateWidget(covariant RequestEditor old) {
    super.didUpdateWidget(old);
    if (old.tab.id != widget.tab.id) {
      _urlController.text = widget.tab.entry.request.url;
      _bodyController.text = widget.tab.entry.request.postData?.text ?? '';
    } else {
      // Same tab, but underlying values may have changed (e.g. via import).
      if (_urlController.text != widget.tab.entry.request.url) {
        _urlController.text = widget.tab.entry.request.url;
      }
      final body = widget.tab.entry.request.postData?.text ?? '';
      if (_bodyController.text != body) {
        _bodyController.text = body;
      }
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    _urlController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final req = widget.tab.entry.request;
    final isRunning = widget.tab.run.isRunning;

    return Container(
      color: theme.scaffoldBackgroundColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                _MethodDropdown(
                  value: req.method,
                  onChanged: (v) => widget.state.setActiveMethod(v),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _urlController,
                    style: const TextStyle(fontSize: 13, fontFamily: 'monospace'),
                    decoration: const InputDecoration(hintText: 'https://example.com/api'),
                    onChanged: widget.state.setActiveUrl,
                    onSubmitted: (_) => widget.onRun(),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: isRunning ? null : widget.onRun,
                  child: isRunning
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Send'),
                ),
                const SizedBox(width: 6),
                PopupMenuButton<String>(
                  tooltip: 'More',
                  icon: Icon(Icons.more_vert, size: 18, color: theme.mutedColor),
                  popUpAnimationStyle: AnimationStyle.noAnimation,
                  onSelected: (v) {
                    switch (v) {
                      case 'copy-curl':
                        widget.onCopyCurl();
                        break;
                      case 'import-curl':
                        widget.onImportCurl();
                        break;
                      case 'copy-raw':
                        Clipboard.setData(ClipboardData(text: widget.state.buildCurlForActive(substitute: false)));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Copied curl with variables unresolved')),
                        );
                        break;
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'copy-curl', child: Text('Copy as cURL (resolved)')),
                    PopupMenuItem(value: 'copy-raw', child: Text('Copy as cURL (unresolved)')),
                    PopupMenuItem(value: 'import-curl', child: Text('Paste cURL…')),
                  ],
                ),
              ],
            ),
          ),
          Divider(height: 1, color: theme.dividerColor),
          TabBar(controller: _tabs, tabs: const [
            Tab(text: 'Headers'),
            Tab(text: 'Body'),
            Tab(text: 'Variables'),
          ]),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _HeadersTab(state: widget.state, tab: widget.tab),
                _BodyTab(controller: _bodyController, state: widget.state),
                VariablesPanel(state: widget.state, tab: widget.tab),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MethodDropdown extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const _MethodDropdown({required this.value, required this.onChanged});

  static const _methods = ['GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'HEAD', 'OPTIONS'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.subtleColor,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: theme.dividerColor),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _methods.contains(value) ? value : 'GET',
          isDense: true,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          items: _methods
              .map((m) => DropdownMenuItem(value: m, child: Text(m)))
              .toList(),
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }
}

class _HeadersTab extends StatefulWidget {
  final AppState state;
  final RequestTabItem tab;
  const _HeadersTab({required this.state, required this.tab});

  @override
  State<_HeadersTab> createState() => _HeadersTabState();
}

class _HeadersTabState extends State<_HeadersTab> {
  List<HarHeader> get _headers => widget.tab.entry.request.headers;

  void _commit() {
    widget.state.setActiveHeaders(List.from(_headers));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Expanded(
          child: _headers.isEmpty
              ? Center(
                  child: Text(
                    'No headers yet — click "Add header" below',
                    style: TextStyle(color: theme.mutedColor, fontSize: 12),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  itemCount: _headers.length,
                  separatorBuilder: (context, index) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final h = _headers[index];
                    return Row(
                      children: [
                        SizedBox(
                          width: 220,
                          child: HeaderNameField(
                            key: ValueKey('name-$index-${widget.tab.id}'),
                            initialValue: h.name,
                            onChanged: (v) {
                              h.name = v;
                              _commit();
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            key: ValueKey('value-$index-${widget.tab.id}'),
                            initialValue: h.value,
                            style: const TextStyle(fontSize: 13, fontFamily: 'monospace'),
                            decoration: const InputDecoration(hintText: 'Value'),
                            onChanged: (v) {
                              h.value = v;
                              _commit();
                            },
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.close, size: 16, color: theme.mutedColor),
                          splashRadius: 14,
                          onPressed: () {
                            setState(() => _headers.removeAt(index));
                            _commit();
                          },
                        ),
                      ],
                    );
                  },
                ),
        ),
        Divider(height: 1, color: theme.dividerColor),
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: TextButton.icon(
              icon: const Icon(Icons.add, size: 14),
              label: const Text('Add header'),
              onPressed: () {
                setState(() => _headers.add(HarHeader(name: '', value: '')));
                _commit();
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _BodyTab extends StatefulWidget {
  final TextEditingController controller;
  final AppState state;
  const _BodyTab({required this.controller, required this.state});

  @override
  State<_BodyTab> createState() => _BodyTabState();
}

class _BodyTabState extends State<_BodyTab> {
  bool _searchOpen = false;
  final TextEditingController _searchCtrl = TextEditingController();
  SearchMode _mode = SearchMode.text;

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(() => setState(() {}));
    widget.controller.addListener(_onBodyChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onBodyChanged);
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onBodyChanged() {
    if (_searchOpen && _searchCtrl.text.isNotEmpty && mounted) {
      setState(() {});
    }
  }

  BodyFormatHint _guessFormat(String text) {
    final t = text.trimLeft();
    if (t.startsWith('{') || t.startsWith('[')) return BodyFormatHint.json;
    if (t.startsWith('<')) return BodyFormatHint.xml;
    return BodyFormatHint.plain;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = widget.controller.text;
    final format = _guessFormat(body);
    final searching = _searchOpen && _searchCtrl.text.isNotEmpty;
    final outcome = searching
        ? runBodySearch(
            source: body,
            query: _searchCtrl.text,
            mode: _mode,
            format: format,
          )
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 8, 0),
          child: Row(
            children: [
              const Spacer(),
              IconButton(
                tooltip: 'Search body',
                icon: Icon(
                  _searchOpen ? Icons.search_off : Icons.search,
                  size: 14,
                  color: _searchOpen ? theme.accentColor : null,
                ),
                onPressed: () => setState(() => _searchOpen = !_searchOpen),
                splashRadius: 12,
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
              ),
            ],
          ),
        ),
        if (_searchOpen)
          BodySearchBar(
            controller: _searchCtrl,
            mode: _mode,
            format: format,
            onModeChanged: (m) => setState(() => _mode = m),
            onClose: () => setState(() {
              _searchOpen = false;
              _searchCtrl.clear();
            }),
            matchCount: outcome?.matchCount ?? 0,
            error: outcome?.error,
          ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: widget.controller,
              maxLines: null,
              expands: true,
              textAlignVertical: TextAlignVertical.top,
              style: TextStyle(
                fontSize: 13,
                fontFamily: 'monospace',
                color: theme.colorScheme.onSurface,
              ),
              decoration: const InputDecoration(
                hintText: 'Raw body (JSON, form, etc.)',
                alignLabelWithHint: true,
              ),
              onChanged: widget.state.setActiveBody,
            ),
          ),
        ),
        if (searching)
          Container(
            constraints: const BoxConstraints(maxHeight: 220),
            decoration: BoxDecoration(
              color: theme.scaffoldBackgroundColor,
              border: Border(top: BorderSide(color: theme.dividerColor)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  child: Text(
                    outcome!.hasError
                        ? outcome.error!
                        : outcome.matchCount == 0
                            ? 'No matches'
                            : '${outcome.matchCount} match${outcome.matchCount == 1 ? '' : 'es'}',
                    style: TextStyle(
                      fontSize: 11,
                      color: outcome.hasError ? Colors.redAccent : theme.mutedColor,
                    ),
                  ),
                ),
                if (!outcome.hasError && outcome.display.isNotEmpty)
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: SelectableText(
                        outcome.display,
                        style: const TextStyle(
                          fontSize: 12,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
