import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/settings_service.dart';
import '../services/theme_service.dart';
import '../state/app_state.dart';
import 'theme/app_theme.dart';
import 'widgets/about_dialog.dart';
import 'widgets/global_history_dialog.dart';
import 'widgets/history_sidebar.dart';
import 'widgets/import_curl_dialog.dart';
import 'widgets/markdown_tab.dart';
import 'widgets/preferences_dialog.dart';
import 'widgets/request_editor.dart';
import 'widgets/response_viewer.dart';
import 'widgets/split_view.dart';
import 'widgets/status_bar.dart';
import 'widgets/tab_strip.dart';

class AppShell extends StatefulWidget {
  final AppState appState;
  final ThemeService themeService;
  final SettingsService settingsService;

  const AppShell({
    super.key,
    required this.appState,
    required this.themeService,
    required this.settingsService,
  });

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  @override
  void initState() {
    super.initState();
    widget.appState.addListener(_onChange);
    widget.themeService.addListener(_onChange);
    widget.settingsService.addListener(_onChange);
  }

  @override
  void dispose() {
    widget.appState.removeListener(_onChange);
    widget.themeService.removeListener(_onChange);
    widget.settingsService.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  void _copyCurl() {
    final cmd = widget.appState.buildCurlForActive();
    if (cmd.isEmpty) return;
    Clipboard.setData(ClipboardData(text: cmd));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Copied curl (variables resolved)')),
    );
  }

  Future<void> _pasteCurl() => importCurlFromClipboard(context, widget.appState);
  Future<void> _pasteCurlDialog() => showImportCurlDialog(context, widget.appState);
  Future<void> _importHar() => importHarFromFile(context, widget.appState);
  Future<void> _openPreferences() =>
      showPreferencesDialog(context, widget.settingsService);
  Future<void> _openGlobalHistory() =>
      showGlobalHistoryDialog(context, widget.appState);
  Future<void> _openAbout() => showCuurlAboutDialog(context);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = widget.appState;
    final settings = widget.settingsService;
    final useNativeMenu = settings.usePlatformMenuBar && Platform.isMacOS;

    final scaffold = Shortcuts(
      shortcuts: _shortcuts(),
      child: Actions(
        actions: _actions(),
        child: Focus(
          autofocus: true,
          child: Scaffold(
            backgroundColor: theme.scaffoldBackgroundColor,
            body: Column(
              children: [
                if (!useNativeMenu)
                  _MenuBar(
                    state: state,
                    themeService: widget.themeService,
                    onPasteCurl: _pasteCurl,
                    onPasteCurlDialog: _pasteCurlDialog,
                    onImportHar: _importHar,
                    onPreferences: _openPreferences,
                    onGlobalHistory: _openGlobalHistory,
                    onAbout: _openAbout,
                    onQuit: _quitApp,
                  ),
                Expanded(child: _mainBody(state, settings)),
                StatusBar(state: state),
              ],
            ),
          ),
        ),
      ),
    );

    if (useNativeMenu) {
      return PlatformMenuBar(
        menus: _platformMenus(state),
        child: scaffold,
      );
    }
    return scaffold;
  }

  Widget _mainBody(AppState state, SettingsService settings) {
    final workspace = _WorkspaceArea(
      state: state,
      onCopyCurl: _copyCurl,
      onImportCurl: _pasteCurlDialog,
    );
    if (settings.sidebarCollapsed) {
      return Row(
        children: [
          _CollapsedRail(
            onExpand: () => settings.setSidebarCollapsed(false),
            onShowHistory: _openGlobalHistory,
            onRefresh: state.refreshWorkspace,
          ),
          Expanded(child: workspace),
        ],
      );
    }
    return SplitView(
      axis: Axis.horizontal,
      initialFraction: 0.22,
      minFirst: 200,
      minSecond: 420,
      first: HistorySidebar(
        state: state,
        settings: settings,
        onShowHistory: _openGlobalHistory,
      ),
      second: workspace,
    );
  }

  Map<ShortcutActivator, Intent> _shortcuts() => const {
        SingleActivator(LogicalKeyboardKey.keyT, meta: true): _NewTabIntent(),
        SingleActivator(LogicalKeyboardKey.keyT, control: true): _NewTabIntent(),
        SingleActivator(LogicalKeyboardKey.keyW, meta: true): _CloseTabIntent(),
        SingleActivator(LogicalKeyboardKey.keyW, control: true): _CloseTabIntent(),
        SingleActivator(LogicalKeyboardKey.enter, meta: true): _RunIntent(),
        SingleActivator(LogicalKeyboardKey.enter, control: true): _RunIntent(),
        SingleActivator(LogicalKeyboardKey.keyV, meta: true, shift: true): _PasteCurlIntent(),
        SingleActivator(LogicalKeyboardKey.keyV, control: true, shift: true): _PasteCurlIntent(),
        SingleActivator(LogicalKeyboardKey.comma, meta: true): _PreferencesIntent(),
        SingleActivator(LogicalKeyboardKey.comma, control: true): _PreferencesIntent(),
        SingleActivator(LogicalKeyboardKey.keyH, meta: true, shift: true): _HistoryIntent(),
        SingleActivator(LogicalKeyboardKey.keyH, control: true, shift: true): _HistoryIntent(),
        SingleActivator(LogicalKeyboardKey.keyR, meta: true, shift: true): _RefreshIntent(),
        SingleActivator(LogicalKeyboardKey.keyR, control: true, shift: true): _RefreshIntent(),
        SingleActivator(LogicalKeyboardKey.keyQ, meta: true): _QuitIntent(),
        SingleActivator(LogicalKeyboardKey.keyQ, control: true): _QuitIntent(),
      };

  Map<Type, Action<Intent>> _actions() => {
        _NewTabIntent: CallbackAction<_NewTabIntent>(onInvoke: (_) {
          widget.appState.newRequestTab();
          return null;
        }),
        _CloseTabIntent: CallbackAction<_CloseTabIntent>(onInvoke: (_) {
          final id = widget.appState.activeTabId;
          if (id != null) widget.appState.closeTab(id);
          return null;
        }),
        _RunIntent: CallbackAction<_RunIntent>(onInvoke: (_) {
          widget.appState.runActive();
          return null;
        }),
        _PasteCurlIntent: CallbackAction<_PasteCurlIntent>(onInvoke: (_) {
          _pasteCurl();
          return null;
        }),
        _PreferencesIntent: CallbackAction<_PreferencesIntent>(onInvoke: (_) {
          _openPreferences();
          return null;
        }),
        _HistoryIntent: CallbackAction<_HistoryIntent>(onInvoke: (_) {
          _openGlobalHistory();
          return null;
        }),
        _RefreshIntent: CallbackAction<_RefreshIntent>(onInvoke: (_) {
          widget.appState.refreshWorkspace();
          return null;
        }),
        _QuitIntent: CallbackAction<_QuitIntent>(onInvoke: (_) {
          _quitApp();
          return null;
        }),
      };

  void _quitApp() {
    // On desktop exits the process cleanly; on other platforms SystemNavigator.pop
    // is the closest thing to a quit.
    if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
      exit(0);
    } else {
      SystemNavigator.pop();
    }
  }

  List<PlatformMenuItem> _platformMenus(AppState state) {
    return [
      PlatformMenu(label: 'File', menus: [
        PlatformMenuItem(
          label: 'New request',
          shortcut: const SingleActivator(LogicalKeyboardKey.keyT, meta: true),
          onSelected: () => state.newRequestTab(),
        ),
        PlatformMenuItem(
          label: 'Import cURL…',
          onSelected: _pasteCurlDialog,
        ),
        PlatformMenuItem(
          label: 'Paste cURL from clipboard',
          shortcut: const SingleActivator(LogicalKeyboardKey.keyV, meta: true, shift: true),
          onSelected: _pasteCurl,
        ),
        PlatformMenuItem(
          label: 'Import HAR file…',
          onSelected: _importHar,
        ),
        const PlatformMenuItemGroup(members: [
          PlatformMenuItem(label: ''),
        ]),
        PlatformMenuItem(
          label: 'Change storage folder…',
          onSelected: state.pickStorageDirectory,
        ),
        const PlatformMenuItemGroup(members: [
          PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.quit),
        ]),
      ]),
      PlatformMenu(label: 'Edit', menus: [
        PlatformMenuItem(
          label: 'Duplicate tab',
          onSelected: state.duplicateActiveTab,
        ),
        PlatformMenuItem(
          label: 'Close tab',
          shortcut: const SingleActivator(LogicalKeyboardKey.keyW, meta: true),
          onSelected: () {
            final id = state.activeTabId;
            if (id != null) state.closeTab(id);
          },
        ),
      ]),
      PlatformMenu(label: 'View', menus: [
        PlatformMenuItem(
          label: 'Light theme',
          onSelected: () => widget.themeService.set(ThemeMode.light),
        ),
        PlatformMenuItem(
          label: 'Dark theme',
          onSelected: () => widget.themeService.set(ThemeMode.dark),
        ),
        PlatformMenuItem(
          label: 'System theme',
          onSelected: () => widget.themeService.set(ThemeMode.system),
        ),
        PlatformMenuItem(
          label: 'Refresh workspace',
          shortcut: const SingleActivator(LogicalKeyboardKey.keyR, meta: true, shift: true),
          onSelected: state.refreshWorkspace,
        ),
        PlatformMenuItem(
          label: 'Request history…',
          shortcut: const SingleActivator(LogicalKeyboardKey.keyH, meta: true, shift: true),
          onSelected: _openGlobalHistory,
        ),
      ]),
      PlatformMenu(label: 'Settings', menus: [
        PlatformMenuItem(
          label: 'Preferences…',
          shortcut: const SingleActivator(LogicalKeyboardKey.comma, meta: true),
          onSelected: _openPreferences,
        ),
      ]),
      PlatformMenu(label: 'Help', menus: [
        PlatformMenuItem(
          label: 'About cuUrl…',
          onSelected: _openAbout,
        ),
      ]),
    ];
  }
}

class _NewTabIntent extends Intent {
  const _NewTabIntent();
}

class _CloseTabIntent extends Intent {
  const _CloseTabIntent();
}

class _RunIntent extends Intent {
  const _RunIntent();
}

class _PasteCurlIntent extends Intent {
  const _PasteCurlIntent();
}

class _PreferencesIntent extends Intent {
  const _PreferencesIntent();
}

class _HistoryIntent extends Intent {
  const _HistoryIntent();
}

class _RefreshIntent extends Intent {
  const _RefreshIntent();
}

class _QuitIntent extends Intent {
  const _QuitIntent();
}

class _MenuBar extends StatelessWidget {
  final AppState state;
  final ThemeService themeService;
  final Future<void> Function() onPasteCurl;
  final Future<void> Function() onPasteCurlDialog;
  final Future<void> Function() onImportHar;
  final Future<void> Function() onPreferences;
  final Future<void> Function() onGlobalHistory;
  final Future<void> Function() onAbout;
  final VoidCallback onQuit;

  const _MenuBar({
    required this.state,
    required this.themeService,
    required this.onPasteCurl,
    required this.onPasteCurlDialog,
    required this.onImportHar,
    required this.onPreferences,
    required this.onGlobalHistory,
    required this.onAbout,
    required this.onQuit,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: theme.panelColor,
        border: Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                Icon(Icons.bolt, size: 16, color: theme.accentColor),
                const SizedBox(width: 6),
                Text(
                  'cuUrl',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          _MenuButton(
            label: 'File',
            itemsBuilder: () => [
              PopupMenuItem(
                onTap: state.newRequestTab,
                child: const _MenuRow(label: 'New request', shortcut: '⌘T'),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                onTap: () => Future.microtask(onPasteCurlDialog),
                child: const _MenuRow(label: 'Import cURL…'),
              ),
              PopupMenuItem(
                onTap: () => Future.microtask(onPasteCurl),
                child: const _MenuRow(label: 'Paste cURL from clipboard', shortcut: '⇧⌘V'),
              ),
              PopupMenuItem(
                onTap: () => Future.microtask(onImportHar),
                child: const _MenuRow(label: 'Import HAR file…'),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                onTap: state.pickStorageDirectory,
                child: const _MenuRow(label: 'Change storage folder…'),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                onTap: () => Future.microtask(onPreferences),
                child: const _MenuRow(label: 'Preferences…', shortcut: '⌘,'),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                onTap: onQuit,
                child: _MenuRow(
                  label: 'Quit',
                  shortcut: Platform.isMacOS ? '⌘Q' : 'Ctrl+Q',
                ),
              ),
            ],
          ),
          _MenuButton(
            label: 'Edit',
            itemsBuilder: () => [
              PopupMenuItem(
                onTap: state.duplicateActiveTab,
                child: const _MenuRow(label: 'Duplicate tab'),
              ),
              PopupMenuItem(
                onTap: () {
                  final id = state.activeTabId;
                  if (id != null) state.closeTab(id);
                },
                child: const _MenuRow(label: 'Close tab', shortcut: '⌘W'),
              ),
            ],
          ),
          _MenuButton(
            label: 'View',
            itemsBuilder: () => [
              PopupMenuItem(
                onTap: () => themeService.set(ThemeMode.light),
                child: _MenuRow(
                  label: 'Light theme',
                  trailing: themeService.mode == ThemeMode.light ? Icons.check : null,
                ),
              ),
              PopupMenuItem(
                onTap: () => themeService.set(ThemeMode.dark),
                child: _MenuRow(
                  label: 'Dark theme',
                  trailing: themeService.mode == ThemeMode.dark ? Icons.check : null,
                ),
              ),
              PopupMenuItem(
                onTap: () => themeService.set(ThemeMode.system),
                child: _MenuRow(
                  label: 'System default',
                  trailing: themeService.mode == ThemeMode.system ? Icons.check : null,
                ),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                onTap: () => Future.microtask(() => state.refreshWorkspace()),
                child: const _MenuRow(label: 'Refresh workspace', shortcut: '⇧⌘R'),
              ),
              PopupMenuItem(
                onTap: () => Future.microtask(onGlobalHistory),
                child: const _MenuRow(label: 'Request history…', shortcut: '⇧⌘H'),
              ),
            ],
          ),
          _MenuButton(
            label: 'Help',
            itemsBuilder: () => [
              PopupMenuItem(
                onTap: () => Future.microtask(onAbout),
                child: const _MenuRow(label: 'About cuUrl…'),
              ),
            ],
          ),
          const Spacer(),
          IconButton(
            tooltip: 'Toggle theme',
            splashRadius: 14,
            onPressed: themeService.toggle,
            icon: Icon(
              switch (themeService.mode) {
                ThemeMode.light => Icons.light_mode_outlined,
                ThemeMode.dark => Icons.dark_mode_outlined,
                ThemeMode.system => Icons.brightness_auto_outlined,
              },
              size: 16,
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuButton extends StatelessWidget {
  final String label;
  final List<PopupMenuEntry<void>> Function() itemsBuilder;
  const _MenuButton({required this.label, required this.itemsBuilder});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: PopupMenuButton<void>(
        tooltip: '',
        position: PopupMenuPosition.under,
        popUpAnimationStyle: AnimationStyle.noAnimation,
        itemBuilder: (_) => itemsBuilder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Text(label, style: const TextStyle(fontSize: 13)),
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  final String label;
  final String? shortcut;
  final IconData? trailing;
  const _MenuRow({required this.label, this.shortcut, this.trailing});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.max,
      children: [
        Text(label, style: const TextStyle(fontSize: 13)),
        const Spacer(),
        if (trailing != null) Icon(trailing, size: 14, color: theme.accentColor),
        if (shortcut != null)
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Text(shortcut!, style: TextStyle(fontSize: 11, color: theme.mutedColor)),
          ),
      ],
    );
  }
}

class _EmptyPane extends StatelessWidget {
  final VoidCallback onNewRequest;
  final VoidCallback onNewMarkdown;
  const _EmptyPane({required this.onNewRequest, required this.onNewMarkdown});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      color: theme.scaffoldBackgroundColor,
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(
              Icons.bolt_outlined,
              size: 54,
              color: theme.mutedColor.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 14),
            Text(
              'No tabs open',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Open something from the sidebar, or start a new one here.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: theme.mutedColor),
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                ElevatedButton.icon(
                  onPressed: onNewRequest,
                  icon: const Icon(Icons.add, size: 14),
                  label: const Text('New request'),
                ),
                OutlinedButton.icon(
                  onPressed: onNewMarkdown,
                  icon: const Icon(Icons.description_outlined, size: 14),
                  label: const Text('New note'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              '⌘T  new request   ·   ⇧⌘H  history',
              style: TextStyle(
                fontSize: 10.5,
                fontFamily: 'monospace',
                color: theme.mutedColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CollapsedRail extends StatelessWidget {
  final VoidCallback onExpand;
  final Future<void> Function() onShowHistory;
  final Future<void> Function() onRefresh;
  const _CollapsedRail({
    required this.onExpand,
    required this.onShowHistory,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 36,
      decoration: BoxDecoration(
        color: theme.panelColor,
        border: Border(right: BorderSide(color: theme.dividerColor)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const SizedBox(height: 6),
          IconButton(
            tooltip: 'Expand sidebar',
            icon: const Icon(Icons.keyboard_double_arrow_right, size: 14),
            splashRadius: 12,
            onPressed: onExpand,
          ),
          IconButton(
            tooltip: 'Refresh workspace',
            icon: const Icon(Icons.refresh, size: 14),
            splashRadius: 12,
            onPressed: () => onRefresh(),
          ),
          IconButton(
            tooltip: 'Request history',
            icon: const Icon(Icons.history, size: 14),
            splashRadius: 12,
            onPressed: () => onShowHistory(),
          ),
          const Spacer(),
          RotatedBox(
            quarterTurns: 3,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'WORKSPACE',
                style: TextStyle(
                  fontSize: 10,
                  letterSpacing: 1.2,
                  color: theme.mutedColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }
}

class _WorkspaceArea extends StatelessWidget {
  final AppState state;
  final VoidCallback onCopyCurl;
  final Future<void> Function() onImportCurl;

  const _WorkspaceArea({
    required this.state,
    required this.onCopyCurl,
    required this.onImportCurl,
  });

  @override
  Widget build(BuildContext context) {
    final panes = state.panes;
    if (panes.length == 1) {
      return _buildPane(context, 0);
    }
    return SplitView(
      axis: Axis.horizontal,
      initialFraction: 0.5,
      minFirst: 320,
      minSecond: 320,
      first: _buildPane(context, 0),
      second: _buildPane(context, 1),
    );
  }

  Widget _buildPane(BuildContext context, int paneIndex) {
    final pane = state.panes[paneIndex];
    TabItem? activeTab;
    if (pane.activeTabId != null) {
      for (final t in pane.tabs) {
        if (t.id == pane.activeTabId) {
          activeTab = t;
          break;
        }
      }
    }
    activeTab ??= pane.tabs.isEmpty ? null : pane.tabs.last;

    Widget content;
    if (activeTab == null) {
      content = _EmptyPane(
        onNewRequest: () {
          state.focusPane(paneIndex);
          state.newRequestTab();
        },
        onNewMarkdown: () {
          state.focusPane(paneIndex);
          state.createMarkdownFile();
        },
      );
    } else if (activeTab is RequestTabItem) {
      final reqTab = activeTab;
      content = SplitView(
        axis: Axis.vertical,
        initialFraction: 0.55,
        minFirst: 200,
        minSecond: 160,
        first: RequestEditor(
          key: ValueKey('editor-${reqTab.id}'),
          state: state,
          tab: reqTab,
          onRun: state.runActive,
          onCopyCurl: onCopyCurl,
          onImportCurl: () => onImportCurl(),
        ),
        second: ResponseViewer(
          key: ValueKey('viewer-${reqTab.id}'),
          tab: reqTab,
          state: state,
        ),
      );
    } else if (activeTab is MarkdownTabItem) {
      final mdTab = activeTab;
      content = MarkdownTabView(
        key: ValueKey('md-${mdTab.id}'),
        tab: mdTab,
        state: state,
      );
    } else {
      content = const SizedBox.shrink();
    }

    return Listener(
      onPointerDown: (_) {
        if (state.focusedPaneIndex != paneIndex) {
          state.focusPane(paneIndex);
        }
      },
      child: Column(
        children: [
          TabStrip(state: state, paneIndex: paneIndex),
          Expanded(child: content),
        ],
      ),
    );
  }
}
