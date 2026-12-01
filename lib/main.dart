import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'database_helper.dart';
import 'src/rust/api/engine.dart';
import 'src/rust/api/user.dart';
import 'src/rust/frb_generated.dart';
import 'ui/camera_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await RustLib.init();
  // OCR rotation math assumes portrait (see CameraSession._toInputImage).
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const KanjiOcrApp());
}

/// Copies the dictionary (first launch / version bump), loads the Rust engine
/// and opens history/bookmarks in Documents (never replaced on dictionary updates).
Future<void> bootstrapEngine() async {
  final dbPath = await DatabaseHelper.ensureDatabase();
  await initEngine(dbPath: dbPath);
  final docs = await getApplicationDocumentsDirectory();
  await initUserData(path: '${docs.path}/user_data.db');
}

class KanjiOcrApp extends StatefulWidget {
  const KanjiOcrApp({super.key});

  @override
  State<KanjiOcrApp> createState() => _KanjiOcrAppState();
}

class _KanjiOcrAppState extends State<KanjiOcrApp> {
  final Future<void> _ready = bootstrapEngine();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Toki',
      theme: inkTheme(),
      home: FutureBuilder<void>(
        future: _ready,
        builder: (context, snap) {
          if (snap.hasError) {
            return Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('Failed to load dictionary:\n${snap.error}'),
                ),
              ),
            );
          }
          if (snap.connectionState != ConnectionState.done) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          return const CameraScreen();
        },
      ),
    );
  }
}
