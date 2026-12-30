import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/models.dart';

class GeminiService {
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
    try {
      var requestMessage = userMessage;
      if (attachedFiles != null) {
        for (final file in attachedFiles) {
          final extension = file.path.split('.').last.toLowerCase();
          if (extension == 'txt' || extension == 'tex') {
            requestMessage += '\\n\\n[Document joint: ${file.path.split('/').last}]\\n${await file.readAsString()}';
          }
        }
      }
      final response = await Supabase.instance.client.functions.invoke(
        'math-agent',
        body: {
          'message': requestMessage,
          'systemPrompt': _buildSystemPrompt(student: student, teacher: teacher),
          'history': history.map((message) => {
            'role': message.isUser ? 'user' : 'model',
            'content': message.content,
          }).toList(),
        },
      );

      final payload = response.data;
      if (response.status < 200 || response.status >= 300) {
        throw Exception('Math agent returned HTTP ${response.status}');
      }
      if (payload is Map && payload['answer'] is String) {
        final answer = payload['answer'] as String;
        final rawSources = payload['sources'];
        final sources = rawSources is List ? rawSources : const [];
        if (sources.isEmpty) {
          yield answer;
        } else {
          final references = sources.whereType<Map>().map((source) {
            final title = source['title']?.toString() ?? 'Document pédagogique';
            final details = [
              source['type']?.toString(),
              source['level']?.toString(),
              source['institution']?.toString(),
              source['page'] == null ? null : 'p. ${source['page']}',
            ].where((value) => value != null && value.isNotEmpty).join(' · ');
            return '- **$title**${details.isEmpty ? '' : ' — $details'}';
          }).toList();
          yield '$answer\n\n---\n**Documents retrouvés dans la base ExaLab :**\n${references.join('\n')}';
        }
      } else {
        yield 'Le service mathématique a renvoyé une réponse inattendue. Réessaie.';
      }
    } catch (error, stack) {
      debugPrint('EXALAB MATH AGENT ERROR: $error');
      debugPrint('$stack');
      final message = error.toString();
      final normalized = message.toLowerCase();
      if (normalized.contains('429') || normalized.contains('quota') || normalized.contains('resource_exhausted')) {
        yield 'Le quota de requêtes IA est momentanément atteint. Patiente quelques instants puis réessaie.';
      } else if (normalized.contains('402') || normalized.contains('insufficient_funds') || normalized.contains('insufficient balance')) {
        yield 'Le crédit disponible est insuffisant pour cette requête. Recharge ton solde ou réessaie plus tard.';
      } else if (normalized.contains('401') || normalized.contains('unauthorized')) {
        yield 'Le service IA n’a pas accepté la requête. Réessaie plus tard ou contacte le support.';
      } else if (normalized.contains('timeout') || normalized.contains('timed out')) {
        yield 'Le service met trop de temps à répondre. Réessaie dans un instant.';
      } else if (normalized.contains('socketexception') || normalized.contains('failed host lookup') || normalized.contains('network')) {
        yield 'Connexion impossible au service mathématique. Vérifie ta connexion internet.';
      } else if (normalized.contains('500') || normalized.contains('502') || normalized.contains('503')) {
        yield 'Le service mathématique rencontre un problème temporaire. Réessaie dans quelques instants.';
      } else {
        yield 'Le service mathématique est momentanément indisponible. Réessaie dans un instant.';
      }
    }
  }
}
