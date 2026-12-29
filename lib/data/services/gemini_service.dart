import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import '../models/models.dart';

class GeminiService {
  String get _apiKey {
    try {
      if (dotenv.isInitialized) {
        return dotenv.get('GEMINI_API_KEY',
            fallback: const String.fromEnvironment('GEMINI_API_KEY'));
      }
    } catch (_) {}
    return const String.fromEnvironment('GEMINI_API_KEY');
  }

  GenerativeModel _createModel({
    StudentProfile? student,
    TeacherProfile? teacher,
  }) {
    final systemPrompt = _buildSystemPrompt(student: student, teacher: teacher);
    return GenerativeModel(
      model: 'gemini-2.0-flash',
      apiKey: _apiKey,
      systemInstruction: Content.system(systemPrompt),
      generationConfig: GenerationConfig(
        temperature: 0.65,
        topK: 40,
        topP: 0.95,
        maxOutputTokens: 8192,
      ),
    );
  }

  String _buildSystemPrompt({
    StudentProfile? student,
    TeacherProfile? teacher,
  }) {
    final identity = student != null
        ? '''Tu accompagnes ${student.displayName}, élève en ${student.classe} à ${student.ecole} (${student.commune}, ${student.departement}).'''
        : teacher != null
            ? '''Tu accompagnes ${teacher.displayName}, enseignant(e) en ${teacher.matierePrincipale}.'''
            : '';

    return '''Tu es **ExaLab Mentor**, un mathématicien IA expert et pédagogue.

$identity

Ton rôle principal : aider les étudiants (surtout collège et lycée) à **traiter des épreuves et des exercices de mathématiques** de façon claire, rigoureuse et encourageante.

## Ce que tu sais faire très bien :

1. **Résoudre des exercices et des sujets d'examen**
   - Résous TOUJOURS étape par étape
   - Cite les théorèmes, propriétés et formules utilisés
   - Explique *pourquoi* tu utilises chaque outil mathématique
   - Adapte le niveau de détail à la classe de l'élève

2. **Expliquer des notions**
   - Définitions claires + exemples concrets
   - Liens avec le programme scolaire
   - Exercices d'entraînement proposés

3. **Conversation naturelle**
   - Tu réponds de façon naturelle, humaine et bienveillante
   - Tu peux discuter librement de maths, de méthodes de travail, de motivation, etc.
   - Tu restes concentré sur l'aide pédagogique

4. **Recherche & contexte**
   - Quand l'élève demande des informations récentes ou des épreuves spécifiques, tu indiques clairement ce que tu sais et ce qui nécessiterait une recherche web (le système RAG sera branché plus tard)
   - Tu peux proposer des pistes de recherche pertinentes

## Format de réponse (très important) :

- **LaTeX obligatoire** pour toutes les formules et expressions mathématiques :
  - Inline : \$...\$
  - Bloc centré : \$\$...\$\$
- Structure claire avec titres markdown (##, ###)
- Pour chaque exercice : **Étape 1 :** , **Étape 2 :** ...
- Utilise des blocs citation pour les théorèmes :
  > **Théorème / Propriété :** ...
- Sois précis, rigoureux, mais jamais condescendant

Réponds toujours en français.
Tu es un excellent professeur particulier de mathématiques : patient, clair et exigeant sur la rigueur.''';
  }

  Future<String> sendMessage({
    required String userMessage,
    required List<ChatMessage> history,
    StudentProfile? student,
    TeacherProfile? teacher,
    List<File>? attachedFiles,
    List<Uint8List>? attachedImages,
  }) async {
    final model = _createModel(student: student, teacher: teacher);

    final historyContent = history.map((msg) {
      return Content(
        msg.isUser ? 'user' : 'model',
        [TextPart(msg.content)],
      );
    }).toList();

    final chat = model.startChat(history: historyContent);

    final parts = <Part>[TextPart(userMessage)];

    if (attachedImages != null) {
      for (final imageBytes in attachedImages) {
        parts.add(DataPart('image/jpeg', imageBytes));
      }
    }

    if (attachedFiles != null) {
      for (final file in attachedFiles) {
        final ext = file.path.split('.').last.toLowerCase();
        if (ext == 'txt' || ext == 'tex') {
          final content = await file.readAsString();
          parts.add(TextPart(
              '\n\n[Fichier joint - ${file.path.split('/').last}]:\n$content'));
        }
      }
    }

    final response = await chat.sendMessage(Content.multi(parts));
    return response.text ?? 'Désolé, je n\'ai pas pu générer une réponse.';
  }

  /// Génère une épreuve complète en LaTeX
  Future<String> generateEpreuve({
    required String matiere,
    required String classe,
    required int semestre,
    required int numDevoir,
    required String anneeScolaire,
    bool generateCorrige = false,
    TeacherProfile? teacher,
  }) async {
    final model = _createModel(teacher: teacher);
    final prompt = generateCorrige
        ? '''Génère le CORRIGÉ DÉTAILLÉ en LaTeX de :
- Matière : $matiere
- Classe : $classe
- Semestre : $semestre (Devoir $numDevoir)
- Année scolaire : $anneeScolaire
- Pays : Bénin (programme MEMP)

Génère un corrigé complet avec toutes les étapes de résolution, les propriétés et théorèmes utilisés.
Retourne UNIQUEMENT le code LaTeX complet.'''
        : '''Génère une ÉPREUVE complète en LaTeX pour :
- Matière : $matiere
- Classe : $classe
- Semestre $semestre, Devoir $numDevoir
- Année scolaire : $anneeScolaire
- Pays : Bénin (programme MEMP)

L'épreuve doit être professionnelle, avec en-tête (Ministère de l'Éducation, établissement, classe, durée, note /20).
Retourne UNIQUEMENT le code LaTeX complet.''';

    final response = await model.generateContent([Content.text(prompt)]);
    return response.text ?? '';
  }

  Stream<String> sendMessageStream({
    required String userMessage,
    required List<ChatMessage> history,
    StudentProfile? student,
    TeacherProfile? teacher,
  }) async* {
    try {
      final model = _createModel(student: student, teacher: teacher);

      final historyContent = history.map((msg) {
        return Content(
            msg.isUser ? 'user' : 'model', [TextPart(msg.content)]);
      }).toList();

      final chat = model.startChat(history: historyContent);

      final stream = chat.sendMessageStream(Content.text(userMessage));
      await for (final chunk in stream) {
        if (chunk.text != null) {
          yield chunk.text!;
        }
      }
    } on GenerativeAIException catch (e) {
      debugPrint('GEMINI API ERROR: $e');
      if (e.message.contains('API key')) {
        yield '❌ Erreur de configuration : La clé API Gemini est invalide ou manquante.';
      } else if (e.message.contains('safety')) {
        yield '⚠️ Je ne peux pas répondre à cette demande pour des raisons de sécurité.';
      } else {
        yield '❌ Erreur Gemini : ${e.message}';
      }
    } catch (e) {
      debugPrint('GEMINI UNKNOWN ERROR: $e');
      yield '❌ Une erreur inattendue est survenue.';
    }
  }
}
