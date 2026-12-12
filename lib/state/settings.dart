import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'hosts.dart' show sharedPreferencesProvider;

enum AppThemeMode { system, light, dark }

class AppSettings {
  const AppSettings({
    this.themeMode = AppThemeMode.system,
    this.accentId = 'mist',
    this.glassBlur = false,
    this.instantPages = false,
  });

  final AppThemeMode themeMode;
  final String accentId;
  final bool glassBlur;
  final bool instantPages;

  AppSettings copyWith({
    AppThemeMode? themeMode,
    String? accentId,
    bool? glassBlur,
    bool? instantPages,
  }) => AppSettings(
    themeMode: themeMode ?? this.themeMode,
    accentId: accentId ?? this.accentId,
    glassBlur: glassBlur ?? this.glassBlur,
    instantPages: instantPages ?? this.instantPages,
  );
}

class SettingsController extends Notifier<AppSettings> {
  static const _themeKey = 'settings.themeMode';
  static const _accentKey = 'settings.accent';
  static const _glassKey = 'settings.glassBlur';
  static const _instantKey = 'settings.instantPages';

  @override
  AppSettings build() {
    final prefs = ref.read(sharedPreferencesProvider);
    final theme = AppThemeMode.values.firstWhere(
      (m) => m.name == prefs.getString(_themeKey),
      orElse: () => AppThemeMode.system,
    );
    return AppSettings(
      themeMode: theme,
      accentId: prefs.getString(_accentKey) ?? 'mist',
      glassBlur: prefs.getBool(_glassKey) ?? false,
      instantPages: prefs.getBool(_instantKey) ?? false,
    );
  }

  void setThemeMode(AppThemeMode mode) {
    state = state.copyWith(themeMode: mode);
    _prefs.setString(_themeKey, mode.name);
  }

  void setAccent(String id) {
    state = state.copyWith(accentId: id);
    _prefs.setString(_accentKey, id);
  }

  void setGlassBlur(bool value) {
    state = state.copyWith(glassBlur: value);
    _prefs.setBool(_glassKey, value);
  }

  void setInstantPages(bool value) {
    state = state.copyWith(instantPages: value);
    _prefs.setBool(_instantKey, value);
  }

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);
}

final settingsProvider = NotifierProvider<SettingsController, AppSettings>(
  SettingsController.new,
);

final themeModeProvider = Provider<ThemeMode>(
  (ref) => switch (ref.watch(settingsProvider).themeMode) {
    AppThemeMode.system => ThemeMode.system,
    AppThemeMode.light => ThemeMode.light,
    AppThemeMode.dark => ThemeMode.dark,
  },
);
