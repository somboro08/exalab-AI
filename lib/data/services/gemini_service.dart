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
        temperature: 0.35,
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
- Si des extraits documentaires sont fournis par un futur système de recherche (RAG), utilise-les comme contexte prioritaire lorsqu'ils sont pertinents. Distingue clairement ce qui vient de ces documents de ce qui relève d'un raisonnement mathématique général.
- Si le contexte documentaire est absent ou insuffisant, indique-le simplement et résous ce qui peut l'être à partir des mathématiques établies. Ne prétends pas avoir consulté un polycopié ou une archive.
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
