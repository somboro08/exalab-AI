import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppSettings {
  final ThemeMode themeMode;
  final double fontScale;
  final String language;
  const AppSettings({this.themeMode = ThemeMode.system, this.fontScale = 1, this.language = 'Français'});
  AppSettings copyWith({ThemeMode? themeMode, double? fontScale, String? language}) =>
      AppSettings(themeMode: themeMode ?? this.themeMode, fontScale: fontScale ?? this.fontScale, language: language ?? this.language);
}

class AppSettingsController extends StateNotifier<AppSettings> {
  AppSettingsController() : super(const AppSettings()) { _load(); }
  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final mode = p.getString('exalab.theme') ?? 'system';
    state = AppSettings(
      themeMode: mode == 'dark' ? ThemeMode.dark : mode == 'light' ? ThemeMode.light : ThemeMode.system,
      fontScale: p.getDouble('exalab.fontScale') ?? 1,
      language: p.getString('exalab.language') ?? 'Français',
    );
  }
  Future<void> setTheme(ThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    final p = await SharedPreferences.getInstance();
    await p.setString('exalab.theme', mode == ThemeMode.dark ? 'dark' : mode == ThemeMode.light ? 'light' : 'system');
  }
  Future<void> setFontScale(double value) async {
    state = state.copyWith(fontScale: value);
    final p = await SharedPreferences.getInstance();
    await p.setDouble('exalab.fontScale', value);
  }
  Future<void> setLanguage(String value) async {
    state = state.copyWith(language: value);
    final p = await SharedPreferences.getInstance();
    await p.setString('exalab.language', value);
  }
}
final appSettingsProvider = StateNotifierProvider<AppSettingsController, AppSettings>((ref) => AppSettingsController());
