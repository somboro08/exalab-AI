// ============================================================
// presentation/latex_editor/latex_editor_screen.dart
// ============================================================
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:uuid/uuid.dart';
import '../../core/constants/app_colors.dart';
import '../../data/models/models.dart';
import '../../data/services/gemini_service.dart';

class LatexEditorScreen extends StatefulWidget {
  final LatexDraft? existingDraft;
  final TeacherProfile? teacherProfile;

  const LatexEditorScreen({super.key, this.existingDraft, this.teacherProfile});

  @override
  State<LatexEditorScreen> createState() => _LatexEditorScreenState();
}

class _LatexEditorScreenState extends State<LatexEditorScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _editorCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();
  final _uuid = const Uuid();
  final _gemini = GeminiService();

  Timer? _autoSaveTimer;
  bool _isSaving = false;
  bool _isGenerating = false;
  bool _hasUnsaved = false;
  String _lastSaved = '';

  // Preview state
  String _previewContent = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);

    if (widget.existingDraft != null) {
      _titleCtrl.text = widget.existingDraft!.title;
      _editorCtrl.text = widget.existingDraft!.content;
      _previewContent = widget.existingDraft!.content;
      _lastSaved = _formatTime(widget.existingDraft!.lastSaved);
    } else {
      _editorCtrl.text = _defaultLatexTemplate();
      _previewContent = _editorCtrl.text;
    }

    _editorCtrl.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    setState(() => _hasUnsaved = true);
    // Auto-save after 3 seconds of inactivity
    _autoSaveTimer?.cancel();
    _autoSaveTimer = Timer(const Duration(seconds: 3), _autoSave);
  }

  void _autoSave() async {
    setState(() => _isSaving = true);
    await Future.delayed(const Duration(milliseconds: 500));
    setState(() {
      _isSaving = false;
      _hasUnsaved = false;
      _lastSaved = _formatTime(DateTime.now());
    });
  }

  String _formatTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  Future<void> _generateWithAI() async {
    // Show generation dialog
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => const _GenerateEpreuveDialog(),
    );

    if (result == null) return;

    setState(() => _isGenerating = true);

    try {
      final latex = await _gemini.generateEpreuve(
        matiere: result['matiere']!,
        classe: result['classe']!,
        semestre: int.parse(result['semestre']!),
        numDevoir: int.parse(result['devoir']!),
        anneeScolaire: result['annee']!,
        generateCorrige: result['corrige'] == 'true',
        teacher: widget.teacherProfile,
      );

      setState(() {
        _editorCtrl.text = latex;
        _previewContent = latex;
        _hasUnsaved = true;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: AppColors.error),
        );
      }
    } finally {
      setState(() => _isGenerating = false);
    }
  }

  void _updatePreview() {
    setState(() => _previewContent = _editorCtrl.text);
    _tabController.animateTo(1);
  }

  Future<void> _publishEpreuve() async {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _PublishSheet(
        latex: _editorCtrl.text,
        teacherProfile: widget.teacherProfile,
        onPublish: (data) {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('✅ Épreuve publiée avec succès !'),
              backgroundColor: AppColors.primary,
            ),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _autoSaveTimer?.cancel();
    _editorCtrl.dispose();
    _titleCtrl.dispose();
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        title: SizedBox(
          width: 200,
          child: TextField(
            controller: _titleCtrl,
            style: theme.textTheme.titleMedium,
            decoration: const InputDecoration(
              hintText: 'Titre du document',
              border: InputBorder.none,
              filled: false,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ),
        actions: [
          // Save status
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Center(child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (_isSaving) ...[
                const SizedBox(
                  width: 14, height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation(AppColors.primaryLight)),
                ),
                const SizedBox(width: 6),
                const Text('Sauvegarde...', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              ] else if (_hasUnsaved) ...[
                const Icon(Icons.circle, size: 8, color: AppColors.warning),
                const SizedBox(width: 6),
                const Text('Non sauvegardé', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              ] else if (_lastSaved.isNotEmpty) ...[
                const Icon(Icons.check_circle_outline, size: 14, color: AppColors.primaryLight),
                const SizedBox(width: 6),
                Text('Sauvegardé à $_lastSaved',
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              ],
            ])),
          ),
          // Generate with AI
          IconButton(
            icon: _isGenerating
                ? const SizedBox(width: 18, height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation(AppColors.primary)))
                : const Icon(Icons.auto_awesome_rounded, color: AppColors.primary),
            tooltip: 'Générer avec IA',
            onPressed: _isGenerating ? null : _generateWithAI,
          ),
          // Preview
          IconButton(
            icon: const Icon(Icons.preview_rounded),
            tooltip: 'Aperçu',
            onPressed: _updatePreview,
          ),
          // Publish
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ElevatedButton.icon(
              onPressed: _publishEpreuve,
              icon: const Icon(Icons.publish_rounded, size: 16),
              label: const Text('Publier'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              ),
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Éditeur LaTeX'),
            Tab(text: 'Aperçu'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          // ── Tab 1: Editor ──
          Column(children: [
            // Toolbar
            _EditorToolbar(
              onInsert: (snippet) {
                final sel = _editorCtrl.selection;
                final text = _editorCtrl.text;
                final newText = text.replaceRange(
                  sel.start < 0 ? text.length : sel.start,
                  sel.end < 0 ? text.length : sel.end,
                  snippet,
                );
                _editorCtrl.text = newText;
              },
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.grey900,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: TextField(
                    controller: _editorCtrl,
                    maxLines: null,
                    expands: true,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 13,
                      color: Color(0xFFD4D4D4),
                      height: 1.6,
                    ),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.all(16),
                      filled: false,
                    ),
                    keyboardType: TextInputType.multiline,
                  ),
                ),
              ),
            ),
            // Line count
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(children: [
                Text(
                  '${_editorCtrl.text.split('\n').length} lignes · ${_editorCtrl.text.length} caractères',
                  style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: _updatePreview,
                  icon: const Icon(Icons.play_arrow_rounded, size: 16),
                  label: const Text('Compiler', style: TextStyle(fontSize: 12)),
                ),
              ]),
            ),
          ]),

          // ── Tab 2: Preview ──
          _LatexPreviewPanel(latexContent: _previewContent),
        ],
      ),
    );
  }

  String _defaultLatexTemplate() {
    return r'''\documentclass[12pt,a4paper]{article}
\usepackage[utf8]{inputenc}
\usepackage[french]{babel}
\usepackage{amsmath, amssymb, amsthm}
\usepackage{geometry}
\geometry{margin=2cm}
\usepackage{fancyhdr}
\usepackage{graphicx}

\pagestyle{fancy}
\fancyhf{}
\rhead{Année scolaire 2024-2025}
\lhead{République du Bénin}
\cfoot{\thepage}

\begin{document}

\begin{center}
  {\large\textbf{MINISTÈRE DE L'ENSEIGNEMENT SECONDAIRE}}\\[0.3cm]
  \textbf{CEG / LYCÉE ...}\\
  \textbf{CLASSE :} ... \quad \textbf{MATIÈRE :} ... \quad \textbf{DURÉE :} ...\\[0.2cm]
  \rule{\textwidth}{0.5pt}\\[0.2cm]
  {\Large\textbf{DEVOIR N°... DU ... SEMESTRE}}\\
  \rule{\textwidth}{0.5pt}
\end{center}

\vspace{0.5cm}

\section*{Exercice 1 (... points)}

% Votre exercice ici

\section*{Exercice 2 (... points)}

% Votre exercice ici

\end{document}''';
  }
}

// ─── Editor Toolbar ───────────────────────────────────────────

class _EditorToolbar extends StatelessWidget {
  final void Function(String snippet) onInsert;

  const _EditorToolbar({required this.onInsert});

  static const _snippets = {
    'Frac': r'\frac{a}{b}',
    'Sqrt': r'\sqrt{x}',
    'Sum': r'\sum_{i=1}^{n} ',
    'Int': r'\int_{a}^{b} f(x)\,dx',
    'Vec': r'\vec{u}',
    'Lim': r'\lim_{x \to \infty}',
    'Align': '\\begin{align}\n  \n\\end{align}',
    'Enum': '\\begin{enumerate}\n  \\item \n\\end{enumerate}',
    'Exo': '\\section*{Exercice ... (... points)}\n\n',
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.white,
      height: 44,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        itemCount: _snippets.length,
        itemBuilder: (_, i) {
          final entry = _snippets.entries.elementAt(i);
          return Padding(
            padding: const EdgeInsets.only(right: 6),
            child: GestureDetector(
              onTap: () => onInsert(entry.value),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.grey100,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppColors.grey200),
                ),
                child: Text(entry.key, style: const TextStyle(
                  fontFamily: 'monospace', fontSize: 12, fontWeight: FontWeight.w600,
                  color: AppColors.primaryMid,
                )),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ─── LaTeX Preview Panel ──────────────────────────────────────

class _LatexPreviewPanel extends StatelessWidget {
  final String latexContent;

  const _LatexPreviewPanel({required this.latexContent});

  @override
  Widget build(BuildContext context) {
    // In production: use flutter_tex or a WebView with MathJax
    // Here we show a placeholder + the LaTeX source
    return Column(children: [
      Container(
        padding: const EdgeInsets.all(12),
        color: AppColors.primarySurface,
        child: Row(children: [
          const Icon(Icons.info_outline, size: 14, color: AppColors.primaryMid),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Aperçu LaTeX — Dans la version finale, le rendu PDF sera affiché via flutter_tex / MathJax',
              style: const TextStyle(fontSize: 11, color: AppColors.primaryMid),
            ),
          ),
        ]),
      ),
      Expanded(
        child: Container(
          margin: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.divider),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Render detected sections
              ..._renderLatexPreview(context, latexContent),
            ]),
          ),
        ),
      ),
    ]);
  }

  List<Widget> _renderLatexPreview(BuildContext context, String content) {
    final theme = Theme.of(context);
    final lines = content.split('\n');
    final widgets = <Widget>[];

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.startsWith(r'\section*{')) {
        final title = trimmed.replaceAll(RegExp(r'\\section\*\{|\}'), '');
        widgets.add(Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 8),
          child: Text(title, style: theme.textTheme.headlineMedium?.copyWith(
            color: AppColors.primary,
          )),
        ));
      } else if (trimmed.startsWith(r'\textbf{')) {
        final txt = trimmed.replaceAll(RegExp(r'\\textbf\{|\}'), '');
        widgets.add(Text(txt, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)));
      } else if (trimmed.isNotEmpty && !trimmed.startsWith('\\')) {
        widgets.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Text(trimmed, style: theme.textTheme.bodyMedium),
        ));
      }
    }

    return widgets.isEmpty
        ? [Center(child: Column(children: [
            const SizedBox(height: 40),
            const Icon(Icons.article_outlined, size: 56, color: AppColors.grey300),
            const SizedBox(height: 12),
            Text('L\'aperçu s\'affichera ici',
                style: theme.textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary)),
          ]))]
        : widgets;
  }
}

// ─── Generate Epreuve Dialog ──────────────────────────────────

class _GenerateEpreuveDialog extends StatefulWidget {
  const _GenerateEpreuveDialog();

  @override
  State<_GenerateEpreuveDialog> createState() => _GenerateEpreuveDialogState();
}

class _GenerateEpreuveDialogState extends State<_GenerateEpreuveDialog> {
  String _matiere = 'Mathématiques';
  String _classe = 'Tle C';
  String _semestre = '1';
  String _devoir = '1';
  String _annee = '2024-2025';
  bool _withCorrige = false;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.auto_awesome, color: AppColors.primary),
            const SizedBox(width: 10),
            Text('Générer une épreuve', style: Theme.of(context).textTheme.titleLarge),
          ]),
          const SizedBox(height: 20),
          DropdownButtonFormField<String>(
            value: _matiere,
            decoration: const InputDecoration(labelText: 'Matière'),
            items: ['Mathématiques', 'Sciences Physiques et Chimiques',
                'Sciences de la Vie et de la Terre', 'Français', 'Histoire-Géographie']
                .map((m) => DropdownMenuItem(value: m, child: Text(m, overflow: TextOverflow.ellipsis)))
                .toList(),
            onChanged: (v) => setState(() => _matiere = v!),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: DropdownButtonFormField<String>(
              value: _classe,
              decoration: const InputDecoration(labelText: 'Classe'),
              items: ['3ème', '2nde', '1ère A', '1ère C', '1ère D', 'Tle A', 'Tle C', 'Tle D']
                  .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                  .toList(),
              onChanged: (v) => setState(() => _classe = v!),
            )),
            const SizedBox(width: 8),
            Expanded(child: DropdownButtonFormField<String>(
              value: _annee,
              decoration: const InputDecoration(labelText: 'Année'),
              items: ['2024-2025', '2023-2024', '2022-2023']
                  .map((a) => DropdownMenuItem(value: a, child: Text(a)))
                  .toList(),
              onChanged: (v) => setState(() => _annee = v!),
            )),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: DropdownButtonFormField<String>(
              value: _semestre,
              decoration: const InputDecoration(labelText: 'Semestre'),
              items: ['1', '2'].map((s) => DropdownMenuItem(value: s, child: Text('Semestre $s'))).toList(),
              onChanged: (v) => setState(() => _semestre = v!),
            )),
            const SizedBox(width: 8),
            Expanded(child: DropdownButtonFormField<String>(
              value: _devoir,
              decoration: const InputDecoration(labelText: 'Devoir'),
              items: ['1', '2'].map((d) => DropdownMenuItem(value: d, child: Text('Devoir $d'))).toList(),
              onChanged: (v) => setState(() => _devoir = v!),
            )),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Switch(value: _withCorrige, onChanged: (v) => setState(() => _withCorrige = v),
                activeColor: AppColors.primary),
            const SizedBox(width: 8),
            const Text('Générer le corrigé aussi', style: TextStyle(fontSize: 14)),
          ]),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(child: OutlinedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler'),
            )),
            const SizedBox(width: 12),
            Expanded(child: ElevatedButton.icon(
              icon: const Icon(Icons.auto_awesome, size: 16),
              label: const Text('Générer'),
              onPressed: () => Navigator.pop(context, {
                'matiere': _matiere,
                'classe': _classe,
                'semestre': _semestre,
                'devoir': _devoir,
                'annee': _annee,
                'corrige': _withCorrige.toString(),
              }),
            )),
          ]),
        ]),
      ),
    );
  }
}

// ─── Publish Sheet ─────────────────────────────────────────────

class _PublishSheet extends StatefulWidget {
  final String latex;
  final TeacherProfile? teacherProfile;
  final void Function(Map<String, dynamic> data) onPublish;

  const _PublishSheet({required this.latex, this.teacherProfile, required this.onPublish});

  @override
  State<_PublishSheet> createState() => _PublishSheetState();
}

class _PublishSheetState extends State<_PublishSheet> {
  final _titreCtrl = TextEditingController();
  String _matiere = 'Mathématiques';
  String _classe = 'Tle C';
  String _semestre = '1';
  String _devoir = '1';
  String _annee = '2024-2025';
  bool _isPublishing = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: DraggableScrollableSheet(
        initialChildSize: 0.85,
        expand: false,
        builder: (_, ctrl) => Column(children: [
          Container(margin: const EdgeInsets.only(top: 12),
            width: 40, height: 4,
            decoration: BoxDecoration(color: AppColors.grey200, borderRadius: BorderRadius.circular(2))),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              const Icon(Icons.publish_rounded, color: AppColors.primary),
              const SizedBox(width: 10),
              Text('Publier l\'épreuve', style: Theme.of(context).textTheme.titleLarge),
            ]),
          ),
          const Divider(height: 1),
          Expanded(
            child: SingleChildScrollView(
              controller: ctrl,
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                TextField(
                  controller: _titreCtrl,
                  decoration: const InputDecoration(labelText: 'Titre de l\'épreuve *'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _matiere,
                  decoration: const InputDecoration(labelText: 'Matière'),
                  items: ['Mathématiques', 'Sciences Physiques et Chimiques',
                      'Sciences de la Vie et de la Terre', 'Français', 'Histoire-Géographie',
                      'Philosophie', 'Anglais', 'Allemand', 'Espagnol']
                      .map((m) => DropdownMenuItem(value: m, child: Text(m, overflow: TextOverflow.ellipsis)))
                      .toList(),
                  onChanged: (v) => setState(() => _matiere = v!),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: DropdownButtonFormField<String>(
                    value: _classe,
                    decoration: const InputDecoration(labelText: 'Classe'),
                    items: ['6ème','5ème','4ème','3ème','2nde','1ère A','1ère B','1ère C','1ère D','Tle A','Tle C','Tle D']
                        .map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                    onChanged: (v) => setState(() => _classe = v!),
                  )),
                  const SizedBox(width: 8),
                  Expanded(child: DropdownButtonFormField<String>(
                    value: _annee,
                    decoration: const InputDecoration(labelText: 'Année'),
                    items: ['2024-2025','2023-2024','2022-2023']
                        .map((a) => DropdownMenuItem(value: a, child: Text(a))).toList(),
                    onChanged: (v) => setState(() => _annee = v!),
                  )),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: DropdownButtonFormField<String>(
                    value: _semestre,
                    decoration: const InputDecoration(labelText: 'Semestre'),
                    items: ['1','2'].map((s) => DropdownMenuItem(value: s, child: Text('S$s'))).toList(),
                    onChanged: (v) => setState(() => _semestre = v!),
                  )),
                  const SizedBox(width: 8),
                  Expanded(child: DropdownButtonFormField<String>(
                    value: _devoir,
                    decoration: const InputDecoration(labelText: 'Devoir'),
                    items: ['1','2'].map((d) => DropdownMenuItem(value: d, child: Text('D$d'))).toList(),
                    onChanged: (v) => setState(() => _devoir = v!),
                  )),
                ]),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isPublishing ? null : () {
                      setState(() => _isPublishing = true);
                      Future.delayed(const Duration(seconds: 1), () {
                        widget.onPublish({
                          'titre': _titreCtrl.text,
                          'matiere': _matiere,
                          'classe': _classe,
                          'semestre': int.parse(_semestre),
                          'num_devoir': int.parse(_devoir),
                          'annee_scolaire': _annee,
                          'latex_epreuve': widget.latex,
                        });
                      });
                    },
                    icon: _isPublishing
                        ? const SizedBox(width: 16, height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation(Colors.white)))
                        : const Icon(Icons.publish_rounded, size: 18),
                    label: Text(_isPublishing ? 'Publication...' : 'Publier l\'épreuve'),
                  ),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
