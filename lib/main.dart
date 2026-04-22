import 'package:flutter/material.dart';

import 'services/curl_service.dart';
import 'services/env_service.dart';
import 'services/settings_service.dart';
import 'services/storage_service.dart';
import 'services/theme_service.dart';
import 'state/app_state.dart';
import 'ui/app_shell.dart';
import 'ui/theme/app_theme.dart';

late final StorageService storageService;
late final ThemeService themeService;
late final SettingsService settingsService;
late final AppState appState;

void main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  final cliWorkspace = _firstPositional(args);

  storageService = StorageService();
  themeService = ThemeService();
  settingsService = SettingsService();
  await Future.wait([
    storageService.init(cliWorkspace: cliWorkspace),
    themeService.init(),
    settingsService.init(),
  ]);

  appState = AppState(
    storage: storageService,
    curl: CurlService(),
    env: EnvService(),
    settings: settingsService,
  );
  await appState.load();

  runApp(CuurlApp(
    themeService: themeService,
    settingsService: settingsService,
    appState: appState,
  ));
}

String? _firstPositional(List<String> args) {
  for (final a in args) {
    if (a.startsWith('-')) continue;
    return a;
  }
  return null;
}

class CuurlApp extends StatelessWidget {
  final ThemeService themeService;
  final SettingsService settingsService;
  final AppState appState;

  const CuurlApp({
    super.key,
    required this.themeService,
    required this.settingsService,
    required this.appState,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: themeService,
      builder: (context, _) {
        return MaterialApp(
          title: 'cuUrl',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: themeService.mode,
          home: AppShell(
            appState: appState,
            themeService: themeService,
            settingsService: settingsService,
          ),
        );
      },
    );
  }
}
