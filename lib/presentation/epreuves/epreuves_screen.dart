// ============================================================
// presentation/epreuves/epreuves_screen.dart
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../core/constants/app_colors.dart';
import '../../data/models/models.dart';
import 'document_viewer_screen.dart';

class EpreuvesScreen extends StatefulWidget {
  const EpreuvesScreen({super.key});

  @override
  State<EpreuvesScreen> createState() => _EpreuvesScreenState();
}

class _EpreuvesScreenState extends State<EpreuvesScreen> {
  // Filters state
  String? _filterDept;
  String? _filterCommune;
  String? _filterEcole;
  String? _filterAnnee;
  int? _filterSemestre;
  int? _filterDevoir;
  String? _filterMatiere;
  String? _filterClasse;

  bool _showFilters = false;
  final _searchCtrl = TextEditingController();

  // Mock data for demo
  final List<EpreuveModel> _epreuves = _mockEpreuves();

  List<EpreuveModel> get _filtered {
    return _epreuves.where((e) {
      if (_filterDept != null && e.departement != _filterDept) return false;
      if (_filterSemestre != null && e.semestre != _filterSemestre) return false;
      if (_filterDevoir != null && e.numDevoir != _filterDevoir) return false;
      if (_filterMatiere != null && e.matiere != _filterMatiere) return false;
      if (_filterAnnee != null && e.anneeScolaire != _filterAnnee) return false;
      final q = _searchCtrl.text.toLowerCase();
      if (q.isNotEmpty) {
        return e.titre.toLowerCase().contains(q) ||
            e.matiere.toLowerCase().contains(q) ||
            e.ecole.toLowerCase().contains(q);
      }
      return true;
    }).toList();
  }

  int get _activeFiltersCount => [
    _filterDept, _filterCommune, _filterEcole,
    _filterAnnee, _filterSemestre, _filterDevoir,
    _filterMatiere, _filterClasse,
  ].where((f) => f != null).length;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        title: Text('Épreuves', style: theme.textTheme.headlineMedium),
        actions: [
          Stack(children: [
            IconButton(
              icon: const Icon(Icons.filter_list_rounded),
              onPressed: () => setState(() => _showFilters = !_showFilters),
            ),
            if (_activeFiltersCount > 0)
              Positioned(
                right: 8, top: 8,
                child: Container(
                  width: 16, height: 16,
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text('$_activeFiltersCount',
                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
          ]),
        ],
      ),
      body: Column(children: [
        // Search bar
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            controller: _searchCtrl,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Rechercher une épreuve...',
              prefixIcon: const Icon(Icons.search, color: AppColors.primaryMid, size: 20),
              suffixIcon: _searchCtrl.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () { _searchCtrl.clear(); setState(() {}); },
                    )
                  : null,
              filled: true,
              fillColor: AppColors.white,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.divider),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.divider),
              ),
            ),
          ),
        ),

        // Filters panel
        if (_showFilters)
          _FilterPanel(
            filterDept: _filterDept,
            filterSemestre: _filterSemestre,
            filterDevoir: _filterDevoir,
            filterMatiere: _filterMatiere,
            filterAnnee: _filterAnnee,
            filterClasse: _filterClasse,
            onChanged: (dept, sem, dev, mat, annee, classe) {
              setState(() {
                _filterDept = dept;
                _filterSemestre = sem;
                _filterDevoir = dev;
                _filterMatiere = mat;
                _filterAnnee = annee;
                _filterClasse = classe;
              });
            },
            onReset: () => setState(() {
              _filterDept = null; _filterSemestre = null;
              _filterDevoir = null; _filterMatiere = null;
              _filterAnnee = null; _filterClasse = null;
            }),
          ).animate().fadeIn(duration: 200.ms).slideY(begin: -0.1),

        // Quick filter chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(children: [
            _QuickChip(
              label: '1er Semestre',
              selected: _filterSemestre == 1,
              onTap: () => setState(() => _filterSemestre = _filterSemestre == 1 ? null : 1),
            ),
            _QuickChip(
              label: '2e Semestre',
              selected: _filterSemestre == 2,
              onTap: () => setState(() => _filterSemestre = _filterSemestre == 2 ? null : 2),
            ),
            _QuickChip(
              label: 'Maths',
              selected: _filterMatiere == 'Mathématiques',
              onTap: () => setState(() => _filterMatiere = _filterMatiere == 'Mathématiques' ? null : 'Mathématiques'),
            ),
            _QuickChip(
              label: 'Physique',
              selected: _filterMatiere == 'Sciences Physiques et Chimiques',
              onTap: () => setState(() => _filterMatiere = _filterMatiere == 'Sciences Physiques et Chimiques' ? null : 'Sciences Physiques et Chimiques'),
            ),
            _QuickChip(
              label: 'Français',
              selected: _filterMatiere == 'Français',
              onTap: () => setState(() => _filterMatiere = _filterMatiere == 'Français' ? null : 'Français'),
            ),
            _QuickChip(
              label: 'SVT',
              selected: _filterMatiere == 'Sciences de la Vie et de la Terre',
              onTap: () => setState(() => _filterMatiere = _filterMatiere == 'Sciences de la Vie et de la Terre' ? null : 'Sciences de la Vie et de la Terre'),
            ),
          ]),
        ),

        // Results count
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(children: [
            Text('${_filtered.length} épreuve(s)',
                style: theme.textTheme.bodySmall?.copyWith(color: AppColors.textSecondary)),
          ]),
        ),

        // Epreuves list
        Expanded(
          child: _filtered.isEmpty
              ? _EmptyState()
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: _filtered.length,
                  itemBuilder: (ctx, i) => Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: _EpreuveCard(epreuve: _filtered[i])
                        .animate(delay: Duration(milliseconds: i * 60))
                        .fadeIn()
                        .slideY(begin: 0.1),
                  ),
                ),
        ),
      ]),
    );
  }
}

// ─── Epreuve Card (swipeable) ─────────────────────────────────

class _EpreuveCard extends StatefulWidget {
  final EpreuveModel epreuve;

  const _EpreuveCard({required this.epreuve});

  @override
  State<_EpreuveCard> createState() => _EpreuveCardState();
}

class _EpreuveCardState extends State<_EpreuveCard> {
  bool _showingCorrige = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final e = widget.epreuve;
    final isCorrige = _showingCorrige;

    return GestureDetector(
      onHorizontalDragEnd: (details) {
        if (!e.hasCorrige) return;
        if (details.primaryVelocity != null) {
          if (details.primaryVelocity! < -200 && !_showingCorrige) {
            setState(() => _showingCorrige = true);
          } else if (details.primaryVelocity! > 200 && _showingCorrige) {
            setState(() => _showingCorrige = false);
          }
        }
      },
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        transitionBuilder: (child, anim) => SlideTransition(
          position: Tween<Offset>(
            begin: Offset(_showingCorrige ? 0.3 : -0.3, 0),
            end: Offset.zero,
          ).animate(anim),
          child: FadeTransition(opacity: anim, child: child),
        ),
        child: Container(
          key: ValueKey(_showingCorrige),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isCorrige ? AppColors.primaryLighter : AppColors.divider,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withOpacity(0.06),
                blurRadius: 12, offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // ── HAUT : Thumbnail + badge ──
            Stack(children: [
              ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                child: Container(
                  height: 140,
                  width: double.infinity,
                  color: isCorrige
                      ? AppColors.primarySurface
                      : AppColors.grey100,
                  child: isCorrige
                      ? Center(child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.check_circle_outline, size: 40,
                                color: AppColors.primaryMid),
                            const SizedBox(height: 8),
                            Text('CORRIGÉ', style: theme.textTheme.titleLarge?.copyWith(
                              color: AppColors.primary,
                              letterSpacing: 2,
                            )),
                          ],
                        ))
                      : Center(child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.description_outlined, size: 40,
                                color: AppColors.grey400),
                            const SizedBox(height: 8),
                            Text(e.matiere.substring(0, e.matiere.length.clamp(0, 15)),
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: AppColors.textSecondary,
                                )),
                          ],
                        )),
                ),
              ),
              // Badge épreuve/corrigé
              Positioned(top: 10, left: 10, child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isCorrige ? AppColors.primary : AppColors.grey900,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  isCorrige ? '✓ Corrigé' : 'Épreuve',
                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                ),
              )),
              // Swipe indicator
              if (e.hasCorrige)
                Positioned(
                  top: 10, right: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.5),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(children: [
                      Icon(
                        _showingCorrige ? Icons.arrow_back_ios : Icons.arrow_forward_ios,
                        color: Colors.white, size: 10,
                      ),
                      const SizedBox(width: 4),
                      Text(_showingCorrige ? 'Épreuve' : 'Corrigé',
                          style: const TextStyle(color: Colors.white, fontSize: 10)),
                    ]),
                  ),
                ),
            ]),

            // ── BAS : Informations ──
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e.titre, style: theme.textTheme.titleMedium,
                    maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 6),
                Row(children: [
                  _InfoChip(icon: Icons.school_outlined, label: e.classe),
                  const SizedBox(width: 6),
                  _InfoChip(icon: Icons.calendar_today_outlined, label: e.anneeScolaire),
                  const SizedBox(width: 6),
                  _InfoChip(
                    icon: Icons.quiz_outlined,
                    label: 'S${e.semestre}·D${e.numDevoir}',
                    color: AppColors.primarySurface,
                    textColor: AppColors.primary,
                  ),
                ]),
                const SizedBox(height: 8),
                Row(children: [
                  Icon(Icons.location_on_outlined, size: 12, color: AppColors.grey400),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text('${e.ecole} · ${e.commune}',
                        style: theme.textTheme.bodySmall,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  Text('${e.nbPages}p · ${e.fileSizeDisplay}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      )),
                ]),

                // ── Actions ──
                const SizedBox(height: 12),
                Row(children: [
                  _ActionBtn(
                    icon: Icons.open_in_new_rounded,
                    label: 'Ouvrir',
                    onTap: () => _openDocument(context, isCorrige),
                  ),
                  const SizedBox(width: 8),
                  _ActionBtn(
                    icon: Icons.download_outlined,
                    label: 'Télécharger',
                    onTap: () => _downloadDocument(context, isCorrige),
                  ),
                  if ((isCorrige ? e.hasLatexCorrige : e.hasLatexEpreuve)) ...[
                    const SizedBox(width: 8),
                    _ActionBtn(
                      icon: Icons.code_rounded,
                      label: 'LaTeX',
                      color: AppColors.primarySurface,
                      textColor: AppColors.primary,
                      onTap: () => _openLatex(context, isCorrige),
                    ),
                  ],
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  void _openDocument(BuildContext context, bool isCorrige) {
    final url = isCorrige ? widget.epreuve.corrigeUrl : widget.epreuve.fileUrl;
    if (url == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Fichier non disponible')),
      );
      return;
    }
    // Navigate to PDF viewer
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => DocumentViewerScreen(
        epreuve: widget.epreuve,
        showCorrige: isCorrige,
      ),
    ));
  }

  void _downloadDocument(BuildContext context, bool isCorrige) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Téléchargement démarré...'),
        backgroundColor: AppColors.primary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  void _openLatex(BuildContext context, bool isCorrige) {
    final latex = isCorrige
        ? widget.epreuve.latexCorrige
        : widget.epreuve.latexEpreuve;
    if (latex == null) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _LatexViewerSheet(
        latex: latex,
        title: isCorrige ? 'LaTeX Corrigé' : 'LaTeX Épreuve',
      ),
    );
  }
}

// ─── Filter Panel ─────────────────────────────────────────────

class _FilterPanel extends StatelessWidget {
  final String? filterDept;
  final int? filterSemestre;
  final int? filterDevoir;
  final String? filterMatiere;
  final String? filterAnnee;
  final String? filterClasse;
  final Function(String?, int?, int?, String?, String?, String?) onChanged;
  final VoidCallback onReset;

  const _FilterPanel({
    required this.filterDept, required this.filterSemestre,
    required this.filterDevoir, required this.filterMatiere,
    required this.filterAnnee, required this.filterClasse,
    required this.onChanged, required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.white,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('Filtres', style: Theme.of(context).textTheme.titleMedium),
          const Spacer(),
          TextButton(onPressed: onReset, child: const Text('Réinitialiser')),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          // Département
          _FilterDropdown(
            label: 'Département',
            value: filterDept,
            items: const ['Alibori', 'Atacora', 'Atlantique', 'Borgou', 'Collines',
                'Couffo', 'Donga', 'Littoral', 'Mono', 'Ouémé', 'Plateau', 'Zou'],
            onChanged: (v) => onChanged(v, filterSemestre, filterDevoir, filterMatiere, filterAnnee, filterClasse),
          ),
          // Semestre
          _FilterDropdown(
            label: 'Semestre',
            value: filterSemestre?.toString(),
            items: const ['1', '2'],
            onChanged: (v) => onChanged(filterDept, v != null ? int.parse(v) : null, filterDevoir, filterMatiere, filterAnnee, filterClasse),
          ),
          // Devoir
          _FilterDropdown(
            label: 'Devoir',
            value: filterDevoir?.toString(),
            items: const ['1', '2'],
            onChanged: (v) => onChanged(filterDept, filterSemestre, v != null ? int.parse(v) : null, filterMatiere, filterAnnee, filterClasse),
          ),
          // Matière
          _FilterDropdown(
            label: 'Matière',
            value: filterMatiere,
            items: const ['Mathématiques', 'Sciences Physiques et Chimiques',
                'Sciences de la Vie et de la Terre', 'Français', 'Histoire-Géographie',
                'Philosophie', 'Anglais', 'Allemand', 'Espagnol'],
            onChanged: (v) => onChanged(filterDept, filterSemestre, filterDevoir, v, filterAnnee, filterClasse),
          ),
          // Année
          _FilterDropdown(
            label: 'Année',
            value: filterAnnee,
            items: const ['2024-2025', '2023-2024', '2022-2023', '2021-2022'],
            onChanged: (v) => onChanged(filterDept, filterSemestre, filterDevoir, filterMatiere, v, filterClasse),
          ),
        ]),
      ]),
    );
  }
}

class _FilterDropdown extends StatelessWidget {
  final String label;
  final String? value;
  final List<String> items;
  final void Function(String?) onChanged;

  const _FilterDropdown({
    required this.label, required this.value,
    required this.items, required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        border: Border.all(color: value != null ? AppColors.primary : AppColors.divider),
        borderRadius: BorderRadius.circular(8),
        color: value != null ? AppColors.primarySurface : AppColors.grey50,
      ),
      child: DropdownButton<String>(
        value: value,
        hint: Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        isDense: true,
        underline: const SizedBox(),
        style: const TextStyle(fontSize: 12, color: AppColors.textPrimary),
        items: [
          DropdownMenuItem(value: null, child: Text('Tous - $label',
              style: const TextStyle(color: AppColors.textSecondary))),
          ...items.map((i) => DropdownMenuItem(value: i, child: Text(i))),
        ],
        onChanged: onChanged,
      ),
    );
  }
}

// ─── Helper widgets ───────────────────────────────────────────

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;
  final Color? textColor;

  const _InfoChip({
    required this.icon, required this.label, this.color, this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color ?? AppColors.grey100,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 11, color: textColor ?? AppColors.textSecondary),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(
          fontSize: 11, fontWeight: FontWeight.w500,
          color: textColor ?? AppColors.textSecondary,
        )),
      ]),
    );
  }
}

class _ActionBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  final Color? textColor;

  const _ActionBtn({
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

class _QuickChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _QuickChip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : AppColors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? AppColors.primary : AppColors.divider,
            ),
          ),
          child: Text(label, style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: selected ? Colors.white : AppColors.textSecondary,
          )),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.search_off_rounded, size: 56, color: AppColors.grey300),
        const SizedBox(height: 12),
        Text('Aucune épreuve trouvée', style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: AppColors.textSecondary,
        )),
        const SizedBox(height: 4),
        const Text('Essaie de modifier tes filtres', style: TextStyle(
          color: AppColors.textSecondary, fontSize: 13,
        )),
      ]),
    );
  }
}

class _LatexViewerSheet extends StatelessWidget {
  final String latex;
  final String title;

  const _LatexViewerSheet({required this.latex, required this.title});

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.8,
      expand: false,
      builder: (_, controller) => Column(children: [
        Container(
          margin: const EdgeInsets.only(top: 12),
          width: 40, height: 4,
          decoration: BoxDecoration(
            color: AppColors.grey200,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            const Icon(Icons.code_rounded, color: AppColors.primary),
            const SizedBox(width: 10),
            Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
            IconButton(
              icon: const Icon(Icons.copy_rounded),
              onPressed: () {
                // Copy to clipboard
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Code LaTeX copié !')),
                );
              },
            ),
          ]),
        ),
        const Divider(height: 1),
        Expanded(
          child: SingleChildScrollView(
            controller: controller,
            padding: const EdgeInsets.all(16),
            child: SelectableText(
              latex,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                color: AppColors.grey800,
                height: 1.6,
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

// Mock data for development
List<EpreuveModel> _mockEpreuves() {
  return [
    EpreuveModel(
      id: '1',
      titre: 'Devoir 1 - Mathématiques - Terminale C',
      matiere: 'Mathématiques',
      niveau: 'college',
      classe: 'Tle C',
      departement: 'Borgou',
      commune: 'Parakou',
      ecole: 'CEG Kpébié',
      anneeScolaire: '2024-2025',
      semestre: 1,
      numDevoir: 1,
      fileUrl: 'https://example.com/maths_tle_c.pdf',
      corrigeUrl: 'https://example.com/maths_tle_c_corrige.pdf',
      latexEpreuve: r'\documentclass{article}...',
      latexCorrige: r'\documentclass{article}...',
      nbPages: 4,
      fileSizeKb: 248,
      publishedBy: 'teacher_1',
      createdAt: DateTime.now().subtract(const Duration(days: 5)),
    ),
    EpreuveModel(
      id: '2',
      titre: 'Devoir 2 - Sciences Physiques - 1ère C',
      matiere: 'Sciences Physiques et Chimiques',
      niveau: 'college',
      classe: '1ère C',
      departement: 'Atlantique',
      commune: 'Cotonou',
      ecole: 'Lycée Béhanzin',
      anneeScolaire: '2024-2025',
      semestre: 1,
      numDevoir: 2,
      fileUrl: 'https://example.com/spc_1ere.pdf',
      corrigeUrl: null,
      nbPages: 3,
      fileSizeKb: 156,
      publishedBy: 'teacher_2',
      createdAt: DateTime.now().subtract(const Duration(days: 12)),
    ),
  ];
}
