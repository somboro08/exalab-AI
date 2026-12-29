// ============================================================
// providers/latex_provider.dart
// ============================================================
import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../data/models/models.dart';
import '../data/services/supabase_service.dart';
import '../data/services/gemini_service.dart';
import 'auth_provider.dart';
import 'chat_provider.dart';

const _latexUuid = Uuid();

final latexDraftsProvider =
    FutureProvider.family.autoDispose<List<LatexDraft>, String>((ref, userId) async {
  return ref.read(supabaseServiceProvider).getLatexDrafts(userId);
});

class LatexEditorState {
  final String id;
  final String title;
  final String content;
  final bool hasUnsaved;
  final bool isSaving;
  final bool isGenerating;
  final DateTime? lastSaved;

  const LatexEditorState({
    required this.id,
    this.title = 'Nouveau document',
    this.content = '',
    this.hasUnsaved = false,
    this.isSaving = false,
    this.isGenerating = false,
    this.lastSaved,
  });

  LatexEditorState copyWith({
    String? title,
    String? content,
    bool? hasUnsaved,
    bool? isSaving,
    bool? isGenerating,
    DateTime? lastSaved,
  }) {
    return LatexEditorState(
      id: id,
      title: title ?? this.title,
      content: content ?? this.content,
      hasUnsaved: hasUnsaved ?? this.hasUnsaved,
      isSaving: isSaving ?? this.isSaving,
      isGenerating: isGenerating ?? this.isGenerating,
      lastSaved: lastSaved ?? this.lastSaved,
    );
  }
}

class LatexEditorNotifier extends StateNotifier<LatexEditorState> {
  final SupabaseService _supabase;
  final GeminiService _gemini;
  final String userId;
  Timer? _autoSaveTimer;

  LatexEditorNotifier(this._supabase, this._gemini, this.userId,
      {LatexDraft? existing})
      : super(LatexEditorState(
          id: existing?.id ?? _latexUuid.v4(),
          title: existing?.title ?? 'Nouveau document',
          content: existing?.content ?? _defaultTemplate(),
          lastSaved: existing?.lastSaved,
        ));

  void updateContent(String content) {
    state = state.copyWith(content: content, hasUnsaved: true);
    _scheduleAutoSave();
  }

  void updateTitle(String title) {
    state = state.copyWith(title: title, hasUnsaved: true);
    _scheduleAutoSave();
  }

  void _scheduleAutoSave() {
    _autoSaveTimer?.cancel();
    _autoSaveTimer = Timer(const Duration(seconds: 3), _autoSave);
  }

  Future<void> _autoSave() async {
    state = state.copyWith(isSaving: true);
    try {
      await _supabase.saveLatexDraft(LatexDraft(
        id: state.id,
        userId: userId,
        title: state.title,
        content: state.content,
        lastSaved: DateTime.now(),
      ));
      state = state.copyWith(
          isSaving: false, hasUnsaved: false, lastSaved: DateTime.now());
    } catch (_) {
      state = state.copyWith(isSaving: false);
    }
  }

  Future<void> generateEpreuve({
    required String matiere,
    required String classe,
    required int semestre,
    required int numDevoir,
    required String anneeScolaire,
    bool withCorrige = false,
    TeacherProfile? teacher,
  }) async {
    state = state.copyWith(isGenerating: true);
    try {
      final latex = await _gemini.generateEpreuve(
        matiere: matiere,
        classe: classe,
        semestre: semestre,
        numDevoir: numDevoir,
        anneeScolaire: anneeScolaire,
        generateCorrige: withCorrige,
        teacher: teacher,
      );
      state = state.copyWith(
          content: latex, hasUnsaved: true, isGenerating: false);
    } catch (e) {
      state = state.copyWith(isGenerating: false);
      rethrow;
    }
  }

  Future<void> saveNow() => _autoSave();

  @override
  void dispose() {
    _autoSaveTimer?.cancel();
    super.dispose();
  }

  static String _defaultTemplate() => r'''\documentclass[12pt,a4paper]{article}
\usepackage[utf8]{inputenc}
\usepackage[french]{babel}
\usepackage{amsmath, amssymb, amsthm}
\usepackage{geometry}
\geometry{margin=2cm}

\begin{document}

\begin{center}
  {\large\textbf{MINIST\`ERE DE L'ENSEIGNEMENT SECONDAIRE}}\\[0.3cm]
  \textbf{CEG / LYC\'EE ...} \hfill \textbf{Ann\'ee scolaire : 2024-2025}\\
  \textbf{CLASSE :} ... \quad \textbf{MATI\`ERE :} ... \quad \textbf{DUR\'EE :} ...h\\[0.2cm]
  \rule{\textwidth}{1pt}\\[0.2cm]
  {\Large\textbf{DEVOIR N°... — ...ème SEMESTRE}}\\
  \rule{\textwidth}{1pt}
\end{center}

\vspace{0.5cm}

\section*{Exercice 1 \hfill (\ldots\ points)}

% Votre exercice ici

\vspace{1cm}

\section*{Exercice 2 \hfill (\ldots\ points)}

% Votre exercice ici

\end{document}''';
}

final latexEditorProvider = StateNotifierProvider.autoDispose
    .family<LatexEditorNotifier, LatexEditorState, String>((ref, userId) {
  return LatexEditorNotifier(
    ref.read(supabaseServiceProvider),
    ref.read(geminiServiceProvider),
    userId,
  );
});
