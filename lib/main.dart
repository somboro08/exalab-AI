import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Web builds receive public configuration through --dart-define.
  // Avoid a runtime request for /assets/.env in browsers.
  if (!kIsWeb) {
    try {
      await dotenv.load(fileName: ".env");
    } catch (e) {
      debugPrint("Warning: .env file not found or failed to load: $e");
    }
  }

  await Supabase.initialize(
    url: dotenv.isInitialized 
        ? dotenv.get('SUPABASE_URL', fallback: const String.fromEnvironment('SUPABASE_URL'))
        : const String.fromEnvironment('SUPABASE_URL'),
    anonKey: dotenv.isInitialized 
        ? dotenv.get('SUPABASE_ANON_KEY', fallback: const String.fromEnvironment('SUPABASE_ANON_KEY'))
        : const String.fromEnvironment('SUPABASE_ANON_KEY'),
  );

  runApp(const ProviderScope(child: ExaLabApp()));
}
