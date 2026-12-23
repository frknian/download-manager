import 'dart:async';
import 'dart:io';

import 'package:dm_core/dm_core.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import 'src/android_media_engine.dart';
import 'src/app_controller.dart';
import 'src/browser/browser_store.dart';
import 'src/settings.dart';
import 'src/ui/home_page.dart';
import 'src/ui/logo.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isAndroid) {
    final engine = AndroidMediaEngine();
    mediaEngine = engine;
    unawaited(engine.updateIfStale());
  }
  final controller = await AppController.create();
  final support = await getApplicationSupportDirectory();
  final browser = await BrowserStore.load(
    File(p.join(support.path, 'browser.json')),
  );
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: controller),
        ChangeNotifierProvider.value(value: browser),
      ],
      child: const DownloadManagerApp(),
    ),
  );
}

/// Saf beyaz açık tema ve saf siyah koyu tema üreticileri.
ThemeData buildLightTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: BrandColors.primary,
    brightness: Brightness.light,
  ).copyWith(
    primary: BrandColors.primary,
    onPrimary: BrandColors.pureWhite,
    surface: BrandColors.pureWhite,
    surfaceContainerLowest: BrandColors.pureWhite,
    surfaceContainerLow: const Color(0xFFFAFAFC),
    surfaceContainer: BrandColors.lightSurface,
    surfaceContainerHigh: const Color(0xFFECECEF),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: BrandColors.pureWhite,
    appBarTheme: const AppBarTheme(
      backgroundColor: BrandColors.pureWhite,
      foregroundColor: Color(0xFF111114),
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: const CardThemeData(color: BrandColors.lightSurface),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: BrandColors.pureWhite,
      surfaceTintColor: Colors.transparent,
    ),
    bottomAppBarTheme: const BottomAppBarThemeData(
      color: BrandColors.pureWhite,
      surfaceTintColor: Colors.transparent,
    ),
  );
}

ThemeData buildDarkTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: BrandColors.gradientTop,
    brightness: Brightness.dark,
  ).copyWith(
    primary: BrandColors.gradientTop,
    onPrimary: BrandColors.pureWhite,
    surface: BrandColors.pureBlack,
    surfaceContainerLowest: BrandColors.pureBlack,
    surfaceContainerLow: const Color(0xFF0A0A0C),
    surfaceContainer: BrandColors.darkSurface,
    surfaceContainerHigh: const Color(0xFF1A1A1E),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: BrandColors.pureBlack,
    appBarTheme: const AppBarTheme(
      backgroundColor: BrandColors.pureBlack,
      foregroundColor: BrandColors.pureWhite,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: const CardThemeData(color: BrandColors.darkSurface),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: BrandColors.pureBlack,
      surfaceTintColor: Colors.transparent,
    ),
    bottomAppBarTheme: const BottomAppBarThemeData(
      color: BrandColors.pureBlack,
      surfaceTintColor: Colors.transparent,
    ),
  );
}

class DownloadManagerApp extends StatelessWidget {
  const DownloadManagerApp({super.key});

  @override
  Widget build(BuildContext context) {
    final mode = context.select<AppController, AppThemeMode>(
      (c) => c.settings.themeMode,
    );
    return MaterialApp(
      title: 'NEJDownloader',
      debugShowCheckedModeBanner: false,
      themeMode: switch (mode) {
        AppThemeMode.system => ThemeMode.system,
        AppThemeMode.light => ThemeMode.light,
        AppThemeMode.dark => ThemeMode.dark,
      },
      theme: buildLightTheme(),
      darkTheme: buildDarkTheme(),
      home: const HomePage(),
    );
  }
}
