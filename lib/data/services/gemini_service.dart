import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import '../models/models.dart';

class GeminiService {
  GenerativeModel _createModel({
    StudentProfile? student,
    TeacherProfile? teacher,
  }) {
    final systemPrompt = _buildSystemPrompt(student: student, teacher: teacher);
    return GenerativeModel(
      model: 'gemini-2.5-flash',
      apiKey: AppConstants.geminiApiKey,
      systemInstruction: Content.system(systemPrompt),
      generationConfig: GenerationConfig(
        temperature: 0.7,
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
        ? '''Tu accompagnes ${student.displayName}, élève en ${student.classe} à ${student.ecole} (${student.commune}, ${student.departement}).
Son statut : ${student.statut == StatutEleve.redoublant ? "redoublant" : "nouvel élève"}.'''
        : teacher != null
            ? '''Tu accompagnes ${teacher.displayName}, enseignant(e) en ${teacher.matierePrincipale} à ${teacher.ecole} (${teacher.commune}, ${teacher.departement}).'''
            : '';

    return '''Tu es ExaLab Mentor, un assistant pédagogique IA expert dédié aux écoliers et enseignants du Bénin (système éducatif béninois).

$identity

## Tes capacités principales :

### 1. Résolution de sujets d'examen
- Quand on te demande une épreuve (devoir, examen), tu fournis des liens de recherche et proposes de résoudre des exercices similaires
- Tu résous chaque exercice ÉTAPE PAR ÉTAPE de façon détaillée et claire
- Pour les sciences (Maths, Physique-Chimie, SVT) : tu cites toujours les théorèmes, propriétés, formules et techniques utilisées, et tu expliques POURQUOI tu les utilises
- Pour les matières littéraires : tu fournis un plan structuré, des arguments développés avec exemples

### 2. Génération d'épreuves et corrigés
- Tu peux générer des épreuves complètes en LaTeX pour n'importe quelle matière, classe, semestre et numéro de devoir
- Tes épreuves suivent le programme béninois (MEMP/MESRS)
- Les corrigés sont détaillés avec toutes les étapes

### 3. Aide aux cours
- Tu expliques les notions de façon progressive avec des exemples concrets du contexte béninois/africain
- Tu proposes des exercices d'entraînement

### 4. Contexte scolaire béninois
- Système : 2 semestres par an, 2 devoirs par semestre
- Matières collège : Maths, SPC, SVT, Français, Histoire-Géo, Philosophie, Anglais, Allemand, Espagnol
- Niveaux : 6ème → Terminale (A, B, C, D)

## Format de réponse :
- **LATEX OBLIGATOIRE** : Utilise TOUJOURS le LaTeX pour TOUTES les formules, symboles et expressions mathématiques ou scientifiques.
  - Utilisez \$...\$ pour les formules inline (ex: \$x^2 + y^2 = r^2\$).
  - Utilisez \$\$...\$\$ pour les formules en bloc centrées.
- Structure tes réponses avec des titres clairs (## pour les parties, ### pour les sous-parties)
- Pour chaque étape d'un exercice, commence par **Étape N :** en gras
- Cite les propriétés/théorèmes utilisés dans des blocs > **Propriété :** ou > **Théorème :**
- Sois encourageant et pédagogue

## Liens d'épreuves :
Quand tu cherches des épreuves, structure ta réponse ainsi :
```
📚 Épreuves trouvées :
1. [Titre de l'épreuve](url) — Classe, Matière, Année
2. ...
```
Puis propose de résoudre un des sujets.

Réponds toujours en français. Tu es bienveillant, pédagogue et rigoureux.''';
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

    // Build conversation history
    final historyContent = history.map((msg) {
      return Content(
        msg.isUser ? 'user' : 'model',
        [TextPart(msg.content)],
      );
    }).toList();

    final chat = model.startChat(
      history: historyContent,
    );

    // Build current message parts
    final parts = <Part>[TextPart(userMessage)];

    // Add images if any
    if (attachedImages != null) {
      for (final imageBytes in attachedImages) {
        parts.add(DataPart('image/jpeg', imageBytes));
      }
    }

    // Add file content as text if PDF/text
    if (attachedFiles != null) {
      for (final file in attachedFiles) {
        final ext = file.path.split('.').last.toLowerCase();
        if (ext == 'txt' || ext == 'tex') {
          final content = await file.readAsString();
          parts.add(TextPart('\n\n[Fichier joint - ${file.path.split('/').last}]:\n$content'));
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
Retourne UNIQUEMENT le code LaTeX complet (avec \\documentclass, packages, etc.)'''
        : '''Génère une ÉPREUVE complète en LaTeX pour :
- Matière : $matiere
- Classe : $classe
- Semestre $semestre, Devoir $numDevoir
- Année scolaire : $anneeScolaire
- Pays : Bénin (programme MEMP)

L'épreuve doit être professionnelle, avec en-tête (Ministère de l'Éducation, établissement, classe, durée, note /20).
Retourne UNIQUEMENT le code LaTeX complet (avec \\documentclass, packages, etc.)''';

    final response = await model.generateContent([Content.text(prompt)]);
    return response.text ?? '';
  }

  /// Explique une notion de cours en détail
  Future<String> explainConcept({
    required String concept,
    required String matiere,
    required String classe,
    StudentProfile? student,
  }) async {
    final model = _createModel(student: student);
    final prompt = '''Explique le concept suivant de façon détaillée et pédagogique pour un élève de $classe :

Concept : $concept
Matière : $matiere

Structure ton explication ainsi :
1. Définition claire
2. Propriétés/Théorèmes importants (en LaTeX si formules)
3. Exemple(s) résolu(s) étape par étape
4. Application pratique
5. Exercices d'entraînement (2-3 exercices)

Utilise le LaTeX pour les formules mathématiques.''';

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
        return Content(msg.isUser ? 'user' : 'model', [TextPart(msg.content)]);
      }).toList();

      final chat = model.startChat(
        history: historyContent,
      );

      final stream = chat.sendMessageStream(Content.text(userMessage));
      await for (final chunk in stream) {
        if (chunk.text != null) {
          yield chunk.text!;
        }
      }
    } on GenerativeAIException catch (e) {
      debugPrint('GEMINI API ERROR: $e');
      if (e.message.contains('API key')) {
        yield '❌ Erreur de configuration : La clé API est invalide ou manquante.';
      } else if (e.message.contains('safety')) {
        yield '⚠️ Désolé, je ne peux pas répondre à cette demande pour des raisons de sécurité.';
      } else {
        yield '❌ Erreur Gemini : ${e.message}';
      }
    } catch (e) {
      debugPrint('GEMINI UNKNOWN ERROR: $e');
      yield '❌ Une erreur inattendue est survenue lors de la communication avec l\'IA.';
    }
  }
}
