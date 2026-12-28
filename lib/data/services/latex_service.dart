// ============================================================
// lib/data/services/latex_service.dart
// ============================================================
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;

class LatexCompileResult {
  final Uint8List? pdfBytes;
  final int? pageCount;
  final String? error;
  final bool success;

  const LatexCompileResult({
    this.pdfBytes,
    this.pageCount,
    this.error,
    required this.success,
  });
}

class LatexService {
  // Supabase Edge Function endpoint
  static const String _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String _supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  Future<LatexCompileResult> compile(String latexSource) async {
    try {
      final response = await http.post(
        Uri.parse('$_supabaseUrl/functions/v1/latex-compile'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_supabaseAnonKey',
        },
        body: jsonEncode({'latex': latexSource}),
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true && data['pdf'] != null) {
          final pdfBytes = base64Decode(data['pdf']);
          return LatexCompileResult(
            pdfBytes: pdfBytes,
            pageCount: data['pages'],
            success: true,
          );
        } else {
          return LatexCompileResult(
            error: data['error'] ?? 'Erreur de compilation',
            success: false,
          );
        }
      } else {
        return LatexCompileResult(
          error: 'Erreur serveur: ${response.statusCode}',
          success: false,
        );
      }
    } catch (e) {
      return LatexCompileResult(error: e.toString(), success: false);
    }
  }
}
