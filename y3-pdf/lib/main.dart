import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import 'screens/library_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await pdfrxFlutterInitialize();
  runApp(const Y3PdfApp());
}

class Y3PdfApp extends StatelessWidget {
  const Y3PdfApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFFE53935); // Y3 red
    return MaterialApp(
      title: 'Y3-PDF',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
        scaffoldBackgroundColor: const Color(0xFFF7F7F8),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
        ),
      ),
      themeMode: ThemeMode.system,
      home: const LibraryScreen(),
      // Files opened via "Open with" arrive as an intent URI; we handle them
      // through a platform channel, so any unknown route just shows the library.
      onUnknownRoute: (settings) =>
          MaterialPageRoute(builder: (_) => const LibraryScreen()),
    );
  }
}
