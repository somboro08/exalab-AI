import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/theme/app_theme.dart';
import 'core/router/app_router.dart';
import 'providers/app_settings_provider.dart';

class ExaLabApp extends ConsumerWidget {
  const ExaLabApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final base = AppTheme.light.copyWith(colorScheme: ColorScheme.fromSeed(seedColor: Color(settings.accentColor), brightness: Brightness.light));
    final dark = ThemeData.dark(useMaterial3: true).copyWith(
      colorScheme: ColorScheme.fromSeed(seedColor: Color(settings.accentColor), brightness: Brightness.dark),
      scaffoldBackgroundColor: const Color(0xFF111214),
      cardColor: const Color(0xFF202226),
      appBarTheme: const AppBarTheme(backgroundColor: Color(0xFF17181B), foregroundColor: Colors.white, elevation: 0, centerTitle: true),
      inputDecorationTheme: const InputDecorationTheme(filled: true, fillColor: Color(0xFF292B30), border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none),
    );
    return MaterialApp.router(
      title: 'ExaLab', debugShowCheckedModeBanner: false,
      theme: base.copyWith(inputDecorationTheme: base.inputDecorationTheme.copyWith(
        border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none,
        disabledBorder: InputBorder.none, errorBorder: InputBorder.none, focusedErrorBorder: InputBorder.none,
      )),
      darkTheme: dark, themeMode: settings.themeMode,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(settings.fontScale)),
        child: child ?? const SizedBox.shrink(),
      ),
      routerConfig: appRouter,
    );
  }
}