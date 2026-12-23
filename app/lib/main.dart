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

class DownloadManagerApp extends StatelessWidget {
  const DownloadManagerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NJ Downloader Manager',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: BrandColors.primary,
        brightness: Brightness.light,
      ),
      darkTheme: ThemeData(
        colorSchemeSeed: BrandColors.primary,
        brightness: Brightness.dark,
      ),
      home: const HomePage(),
    );
  }
}
