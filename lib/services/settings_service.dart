import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsService extends ChangeNotifier {
  static const _kThreshold = 'cuurl_externalize_threshold_bytes';
  static const _kProgress = 'cuurl_show_request_progress';
  static const _kPlatformMenu = 'cuurl_use_platform_menu_bar';
  static const _kSidebarCollapsed = 'cuurl_sidebar_collapsed';
  static const _kMaxRuns = 'cuurl_max_runs_per_request';

  static const int defaultExternalizeThresholdBytes = 8 * 1024;
  static const int defaultMaxRunsPerRequest = 50;

  int _externalizeThresholdBytes = defaultExternalizeThresholdBytes;
  int get externalizeThresholdBytes => _externalizeThresholdBytes;

  bool _showRequestProgress = true;
  bool get showRequestProgress => _showRequestProgress;

  bool _usePlatformMenuBar = false;
  bool get usePlatformMenuBar => _usePlatformMenuBar;

  bool _sidebarCollapsed = false;
  bool get sidebarCollapsed => _sidebarCollapsed;

  int _maxRunsPerRequest = defaultMaxRunsPerRequest;
  int get maxRunsPerRequest => _maxRunsPerRequest;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _externalizeThresholdBytes =
        prefs.getInt(_kThreshold) ?? defaultExternalizeThresholdBytes;
    _showRequestProgress = prefs.getBool(_kProgress) ?? true;
    _usePlatformMenuBar = prefs.getBool(_kPlatformMenu) ?? Platform.isMacOS;
    _sidebarCollapsed = prefs.getBool(_kSidebarCollapsed) ?? false;
    _maxRunsPerRequest = prefs.getInt(_kMaxRuns) ?? defaultMaxRunsPerRequest;
  }

  Future<void> setExternalizeThresholdBytes(int value) async {
    final clamped = value < 0 ? 0 : value;
    if (_externalizeThresholdBytes == clamped) return;
    _externalizeThresholdBytes = clamped;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kThreshold, clamped);
  }

  Future<void> setShowRequestProgress(bool value) async {
    if (_showRequestProgress == value) return;
    _showRequestProgress = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kProgress, value);
  }

  Future<void> setUsePlatformMenuBar(bool value) async {
    if (_usePlatformMenuBar == value) return;
    _usePlatformMenuBar = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kPlatformMenu, value);
  }

  Future<void> setSidebarCollapsed(bool value) async {
    if (_sidebarCollapsed == value) return;
    _sidebarCollapsed = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kSidebarCollapsed, value);
  }

  Future<void> setMaxRunsPerRequest(int value) async {
    final clamped = value < 1 ? 1 : value;
    if (_maxRunsPerRequest == clamped) return;
    _maxRunsPerRequest = clamped;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kMaxRuns, clamped);
  }
}
