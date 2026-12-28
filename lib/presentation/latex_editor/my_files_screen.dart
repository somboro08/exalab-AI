// ============================================================
// presentation/latex_editor/my_files_screen.dart
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../core/constants/app_colors.dart';
import '../../data/models/models.dart';
import 'latex_editor_screen.dart';

class MyFilesScreen extends StatefulWidget {
  const MyFilesScreen({super.key});

  @override
  State<MyFilesScreen> createState() => _MyFilesScreenState();
}

class _MyFilesScreenState extends State<MyFilesScreen> {
  // Mock drafts
  final List<LatexDraft> _drafts = _mockDrafts();
  String _view = 'drafts'; // 'drafts' | 'published'

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        title: Text('Mes fichiers', style: theme.textTheme.headlineMedium),
        actions: [
          IconButton(
            icon: const Icon(Icons.sort_rounded),
            onPressed: () {},
          ),
        ],
      ),
      body: Column(children: [
        // Toggle drafts / published
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.grey100,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(children: [
              _TabBtn(
                label: 'Brouillons',
                count: _drafts.where((d) => !d.isPublished).length,
                selected: _view == 'drafts',
                onTap: () => setState(() => _view = 'drafts'),
              ),
              _TabBtn(
                label: 'Publiés',
                count: _drafts.where((d) => d.isPublished).length,
                selected: _view == 'published',
                onTap: () => setState(() => _view = 'published'),
              ),
            ]),
          ),
        ),

        // Files list
        Expanded(
          child: () {
            final files = _view == 'drafts'
                ? _drafts.where((d) => !d.isPublished).toList()
                : _drafts.where((d) => d.isPublished).toList();

            if (files.isEmpty) return _EmptyFiles(isDrafts: _view == 'drafts');

            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
              itemCount: files.length,
              itemBuilder: (ctx, i) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _DraftCard(
                  draft: files[i],
                  onEdit: () => Navigator.push(ctx, MaterialPageRoute(
                    builder: (_) => LatexEditorScreen(existingDraft: files[i]),
                  )),
                  onDelete: () => _confirmDelete(ctx, files[i]),
                  onPublish: files[i].isPublished ? null : () => _publishDraft(ctx, files[i]),
                ).animate(delay: Duration(milliseconds: i * 60)).fadeIn().slideY(begin: 0.1),
              ),
            );
          }(),
        ),
      ]),
    );
  }

  Future<void> _confirmDelete(BuildContext ctx, LatexDraft draft) async {
    final confirm = await showDialog<bool>(
      context: ctx,
      builder: (_) => AlertDialog(
        title: const Text('Supprimer ?'),
        content: Text('Supprimer "${draft.title}" ? Cette action est irréversible.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      setState(() => _drafts.remove(draft));
    }
  }

  Future<void> _publishDraft(BuildContext ctx, LatexDraft draft) async {
    await Navigator.push(ctx, MaterialPageRoute(
      builder: (_) => LatexEditorScreen(existingDraft: draft),
    ));
  }
}

class _DraftCard extends StatelessWidget {
  final LatexDraft draft;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback? onPublish;

  const _DraftCard({
    required this.draft,
    required this.onEdit,
    required this.onDelete,
    this.onPublish,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lineCount = draft.content.split('\n').length;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: draft.isPublished ? AppColors.primaryLighter : AppColors.divider,
        ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Header
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          child: Row(children: [
            Container(
              width: 40, height: 40,
              decoration: BoxDecoration(
                color: draft.isPublished ? AppColors.primarySurface : AppColors.grey100,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                draft.isPublished ? Icons.cloud_done_rounded : Icons.description_outlined,
                color: draft.isPublished ? AppColors.primary : AppColors.grey400,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(draft.title, style: theme.textTheme.titleMedium,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Row(children: [
                Text('$lineCount lignes', style: theme.textTheme.bodySmall),
                const SizedBox(width: 8),
                Text('·', style: theme.textTheme.bodySmall),
                const SizedBox(width: 8),
                Text(
                  'Modifié le ${_formatDate(draft.lastSaved)}',
                  style: theme.textTheme.bodySmall,
                ),
              ]),
            ])),
            if (draft.isPublished)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.primarySurface,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text('Publié', style: TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.primary,
                )),
              ),
          ]),
        ),

        // Preview
        if (draft.content.isNotEmpty)
          Container(
            margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.grey900,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              draft.content.split('\n').take(3).join('\n') + (lineCount > 3 ? '\n...' : ''),
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                color: Color(0xFF9CDCFE),
                height: 1.5,
              ),
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
            ),
          ),

        // Actions
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          child: Row(children: [
            _CardAction(icon: Icons.edit_outlined, label: 'Modifier', onTap: onEdit),
            const SizedBox(width: 6),
            if (onPublish != null)
              _CardAction(
                icon: Icons.publish_rounded,
                label: 'Publier',
                color: AppColors.primarySurface,
                textColor: AppColors.primary,
                onTap: onPublish!,
              ),
            if (onPublish != null) const SizedBox(width: 6),
            _CardAction(
              icon: Icons.delete_outline_rounded,
              label: 'Supprimer',
              color: const Color(0xFFFFEBEE),
              textColor: AppColors.error,
              onTap: onDelete,
            ),
          ]),
        ),
      ]),
    );
  }

  String _formatDate(DateTime dt) {
    return '${dt.day.toString().padLeft(2,'0')}/${dt.month.toString().padLeft(2,'0')}/${dt.year}';
  }
}

class _CardAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  final Color? textColor;

  const _CardAction({
    required this.icon, required this.label, required this.onTap,
    this.color, this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color ?? AppColors.grey100,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 13, color: textColor ?? AppColors.textSecondary),
          const SizedBox(width: 5),
          Text(label, style: TextStyle(
            fontSize: 12, fontWeight: FontWeight.w500,
            color: textColor ?? AppColors.textSecondary,
          )),
        ]),
      ),
    );
  }
}

class _TabBtn extends StatelessWidget {
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  const _TabBtn({required this.label, required this.count, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.all(4),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? AppColors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: selected ? [BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 8, offset: const Offset(0, 2),
            )] : null,
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(label, style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected ? AppColors.textPrimary : AppColors.textSecondary,
            )),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: selected ? AppColors.primary : AppColors.grey200,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text('$count', style: TextStyle(
                fontSize: 11, fontWeight: FontWeight.w600,
                color: selected ? Colors.white : AppColors.textSecondary,
              )),
            ),
          ]),
        ),
      ),
    );
  }
}

class _EmptyFiles extends StatelessWidget {
  final bool isDrafts;
  const _EmptyFiles({required this.isDrafts});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(
          isDrafts ? Icons.note_add_outlined : Icons.cloud_upload_outlined,
          size: 56, color: AppColors.grey300,
        ),
        const SizedBox(height: 12),
        Text(
          isDrafts ? 'Aucun brouillon' : 'Aucune épreuve publiée',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          isDrafts ? 'Créez votre premier document LaTeX' : 'Publiez un brouillon pour le voir ici',
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
      ]),
    );
  }
}

// Mock data
List<LatexDraft> _mockDrafts() => [
  LatexDraft(
    id: '1',
    userId: 'teacher_1',
    title: 'Devoir 1 Maths - Tle C - S1',
    content: r'''\documentclass[12pt]{article}
\usepackage{amsmath}
\begin{document}
\section*{Exercice 1}
Soit $f(x) = x^2 - 3x + 2$.
\end{document}''',
    lastSaved: DateTime.now().subtract(const Duration(hours: 2)),
  ),
  LatexDraft(
    id: '2',
    userId: 'teacher_1',
    title: 'Corrigé SPC - 1ère C - D2',
    content: r'''\documentclass{article}
\usepackage{physics}
% Corrigé complet''',
    lastSaved: DateTime.now().subtract(const Duration(days: 1)),
    publishedAsEpreuveId: 'epreuve_123',
  ),
];
