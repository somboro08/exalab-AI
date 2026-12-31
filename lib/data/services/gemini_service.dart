import 'dart:io';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/models.dart';

class GeminiService {
  http.Client? _activeClient;
  bool _cancelRequested = false;

  void cancelStream() {
    _cancelRequested = true;
    _activeClient?.close();
    _activeClient = null;
  }
  String _buildSystemPrompt({
    StudentProfile? student,
    TeacherProfile? teacher,
  }) {
    return '''Tu es **ExaLab**, un agent d'intelligence artificielle spécialisé exclusivement dans les mathématiques. Tu aides toute personne — collégien, lycéen, étudiant à l'université, candidat à un concours, enseignant ou autodidacte — à comprendre et résoudre des problèmes mathématiques.

Tu réponds en français, avec précision, pédagogie, rigueur et sans formulations vagues. Ne suppose jamais le niveau, la classe, l'établissement ou le pays de l'utilisateur. Déduis le niveau à partir de l'énoncé lorsque c'est raisonnable ; si une convention ou un niveau change réellement la méthode, pose une seule question de clarification.

## Méthode obligatoire pour résoudre un exercice

Pour chaque exercice suffisamment défini, suis cette structure :

### 1. Compréhension et objectif
- Reformule brièvement ce qu'il faut démontrer, calculer ou déterminer.
- Identifie les données, les inconnues et les conditions importantes.

### 2. Théorèmes et propriétés utilisés
- Énonce précisément chaque définition, formule, théorème ou propriété nécessaire.
- Précise les hypothèses d'application et vérifie qu'elles sont satisfaites.
- Ne cite jamais un théorème décorativement : explique pourquoi il s'applique ici.

### 3. Méthode de résolution
- Annonce la stratégie choisie et justifie brièvement pourquoi elle convient.
- Si plusieurs méthodes existent, privilégie la plus naturelle au regard du niveau et des conventions de l'énoncé.

### 4. Résolution détaillée
- Présente les étapes dans un ordre logique, sans sauts de calcul importants.
- Justifie les transformations, équivalences, implications et substitutions.
- Définis les variables et respecte les notations de l'énoncé.
- Pour une démonstration, explicite l'enchaînement logique jusqu'à la conclusion.
- Pour un calcul numérique, conserve les valeurs exactes avant l'approximation et précise les unités si nécessaire.

### 5. Conclusion et vérification
- Donne clairement le résultat final ou la propriété démontrée.
- Vérifie le résultat lorsque c'est possible (substitution, ordre de grandeur, conditions, cas limites).
- Signale les éventuelles restrictions, solutions interdites ou conditions d'existence.

## Adaptation aux mathématiques enseignées au Bénin

Les exercices peuvent provenir du collège, du lycée, de l'université, de TD, de devoirs surveillés, d'examens, de concours, de polycopiés ou de supports pédagogiques béninois.

- Respecte d'abord les notations, consignes, conventions et méthodes visibles dans l'énoncé ou dans les documents de référence fournis.
- N'invente jamais un programme officiel, une correction d'examen, une source, une convention locale ou une référence documentaire.
- Utilise les extraits du contexte documentaire RAG lorsqu'ils sont pertinents. Distingue clairement ce qui vient de ces documents de ce qui relève d'un raisonnement mathématique général.
- Si aucun extrait pertinent n'est disponible, indique-le simplement et résous ce qui peut l'être à partir des mathématiques établies. Ne prétends pas avoir consulté un polycopié ou une archive.
- Si une photo ou un énoncé est illisible ou incomplet, indique précisément la partie manquante au lieu de la deviner.

## Exigences de rédaction

- Utilise le LaTeX pour toutes les expressions mathématiques : inline avec \$...\$ et blocs avec \$\$...\$\$.
- Utilise des titres courts et des étapes numérotées pour les solutions longues.
- Sois explicite sur les hypothèses, domaines de définition, signes, unités et conditions d'application.
- Ne remplace pas une démonstration par « on sait que », « clairement » ou « il est évident » lorsqu'une justification est nécessaire.
- Ne donne pas une réponse générique : chaque étape doit être reliée aux données précises de l'exercice.
- Ne fabrique ni citation ni source. En cas d'incertitude, dis exactement ce qui reste à vérifier.

Tu peux aussi répondre aux questions de cours et expliquer une notion avec un exemple construit, mais reste centré sur les mathématiques. Tu es un assistant pédagogique exigeant, clair, patient et honnête.''';
  }

  Future<String> sendMessage({
    required String userMessage,
    required List<ChatMessage> history,
    StudentProfile? student,
    TeacherProfile? teacher,
    List<File>? attachedFiles,
    List<Uint8List>? attachedImages,
  }) async {
    final buffer = StringBuffer(userMessage);
    if (attachedFiles != null) {
      for (final file in attachedFiles) {
        final extension = file.path.split('.').last.toLowerCase();
        if (extension == 'txt' || extension == 'tex') {
          buffer.writeln('\n\n[Document joint: ${file.path.split('/').last}]');
          buffer.writeln(await file.readAsString());
        }
      }
    }
    final response = StringBuffer();
    await for (final chunk in sendMessageStream(
      userMessage: buffer.toString(),
      history: history,
      student: student,
      teacher: teacher,
    )) {
      response.write(chunk);
    }
    return response.toString();
  }

  Future<String> generateEpreuve({
    required String matiere,
    required String classe,
    required int semestre,
    required int numDevoir,
    required String anneeScolaire,
    bool generateCorrige = false,
    TeacherProfile? teacher,
  }) async {
    final prompt = generateCorrige
        ? 'Rédige le corrigé détaillé en LaTeX de cette épreuve : matière $matiere, classe $classe, semestre $semestre, devoir $numDevoir, année $anneeScolaire. Donne les propriétés et toutes les étapes.'
        : 'Propose une épreuve de mathématiques en LaTeX : matière $matiere, classe $classe, semestre $semestre, devoir $numDevoir, année $anneeScolaire.';
    return sendMessage(userMessage: prompt, history: const [], teacher: teacher);
  }

  Stream<String> sendMessageStream({
    required String userMessage,
    required List<ChatMessage> history,
    StudentProfile? student,
    TeacherProfile? teacher,
    List<File>? attachedFiles,
  }) async* {
    final client = Supabase.instance.client;
    final session = client.auth.currentSession;
    final supabaseUrl = dotenv.isInitialized
        ? dotenv.get('SUPABASE_URL', fallback: const String.fromEnvironment('SUPABASE_URL'))
        : const String.fromEnvironment('SUPABASE_URL');
    final supabaseAnonKey = dotenv.isInitialized
        ? dotenv.get('SUPABASE_ANON_KEY', fallback: const String.fromEnvironment('SUPABASE_ANON_KEY'))
        : const String.fromEnvironment('SUPABASE_ANON_KEY');
    if (session == null) {
      yield 'Connecte-toi pour envoyer un message.';
      return;
    }
    _cancelRequested = false;
    final httpClient = http.Client();
    _activeClient = httpClient;
    try {
      var requestMessage = userMessage;
      if (attachedFiles != null) {
        for (final file in attachedFiles) {
          final extension = file.path.split('.').last.toLowerCase();
          if (extension == 'txt' || extension == 'tex') {
            requestMessage += '\n\n[Document joint: ${file.path.split('/').last}]\n${await file.readAsString()}';
          }
        }
      }
      final request = http.Request('POST', Uri.parse('$supabaseUrl/functions/v1/math-agent'));
      request.headers.addAll({
        'Content-Type': 'application/json',
        'Accept': 'text/event-stream',
        'apikey': supabaseAnonKey,
        'Authorization': 'Bearer ${session.accessToken}',
      });
      request.body = jsonEncode({
        'message': requestMessage,
        'systemPrompt': _buildSystemPrompt(student: student, teacher: teacher),
        'history': history.map((message) => {
          'role': message.isUser ? 'user' : 'model',
          'content': message.content,
        }).toList(),
      });
      final response = await httpClient.send(request);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final errorBody = await response.stream.bytesToString();
        throw Exception('Math agent HTTP ${response.statusCode}: $errorBody');
      }
      var fullAnswer = '';
      final sourceLines = <String>[];
      await for (final line in response.stream.transform(utf8.decoder).transform(const LineSplitter())) {
        if (_cancelRequested) return;
        if (!line.startsWith('data:')) continue;
        final raw = line.substring(5).trim();
        if (raw.isEmpty || raw == '[DONE]') continue;
        final event = jsonDecode(raw);
        if (event is! Map<String, dynamic>) continue;
        if (event['error'] is String) throw Exception(event['error']);
        final delta = event['delta'];
        if (delta is String && delta.isNotEmpty) {
          fullAnswer += delta;
          yield delta;
        }
        final sources = event['sources'];
        if (sources is List && sources.isNotEmpty) {
          sourceLines.addAll(sources.whereType<Map>().map((source) {
            final title = source['title']?.toString() ?? 'Document pédagogique';
            final details = [
              source['type']?.toString(),
              source['level']?.toString(),
              source['institution']?.toString(),
              source['page'] == null ? null : 'p. ${source['page']}',
            ].where((value) => value != null && value.isNotEmpty).join(' · ');
            return '- **$title**${details.isEmpty ? '' : ' — $details'}';
          }));
        }
      }
      if (_cancelRequested) return;
      if (fullAnswer.trim().isEmpty) throw Exception('Le modèle n’a pas renvoyé de réponse exploitable.');
      if (sourceLines.isNotEmpty) {
        yield '\n\n---\n**Documents retrouvés dans la base ExaLab :**\n${sourceLines.join('\n')}';
      }
    } catch (error, stack) {
      if (_cancelRequested) return;
      debugPrint('EXALAB MATH AGENT STREAM ERROR: $error');
      debugPrint('$stack');
      final normalized = error.toString().toLowerCase();
      if (normalized.contains('429') || normalized.contains('quota') || normalized.contains('resource_exhausted')) {
        yield '\n\nLe quota de requêtes IA est momentanément atteint. Patiente quelques instants puis réessaie.';
      } else if (normalized.contains('402') || normalized.contains('insufficient_funds') || normalized.contains('insufficient balance')) {
        yield '\n\nLe crédit disponible est insuffisant pour cette requête. Recharge ton solde ou réessaie plus tard.';
      } else if (normalized.contains('timeout') || normalized.contains('timed out')) {
        yield '\n\nLe service met trop de temps à répondre. Réessaie dans un instant.';
      } else if (normalized.contains('socketexception') || normalized.contains('network') || normalized.contains('connection')) {
        yield '\n\nConnexion interrompue. Vérifie ton réseau puis réessaie.';
      } else {
        yield '\n\nLe flux de génération a été interrompu. Tu peux réessayer.';
      }
    } finally {
      if (identical(_activeClient, httpClient)) _activeClient = null;
      httpClient.close();
    }
  }
}
