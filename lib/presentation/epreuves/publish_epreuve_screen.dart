// ============================================================
// presentation/epreuves/publish_epreuve_screen.dart
// ============================================================
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:file_picker/file_picker.dart';
import '../../core/constants/app_colors.dart';
import '../../data/models/models.dart';
import '../../data/services/supabase_service.dart';
import '../../data/services/latex_service.dart';

class PublishEpreuveScreen extends StatefulWidget {
  final TeacherProfile teacherProfile;
  final String? latexEpreuve;
  final String? latexCorrige;
  final String? draftId;

  const PublishEpreuveScreen({
    super.key,
    required this.teacherProfile,
    this.latexEpreuve,
    this.latexCorrige,
    this.draftId,
  });

  @override
  State<PublishEpreuveScreen> createState() => _PublishEpreuveScreenState();
}

class _PublishEpreuveScreenState extends State<PublishEpreuveScreen> {
  final _formKey = GlobalKey<FormState>();
  final _service = SupabaseService();
  final _latexService = LatexService();

  // Form fields
  final _titreCtrl = TextEditingController();
  final _ecoleCtrl = TextEditingController();
  final _communeCtrl = TextEditingController();
  String? _departement;
  String _matiere = 'Mathématiques';
  String _niveau = 'college';
  String _classe = 'Tle C';
  String _anneeScolaire = '2024-2025';
  int _semestre = 1;
  int _numDevoir = 1;

  // Files
  File? _pdfEpreuve;
  File? _pdfCorrige;

  // LaTeX from editor
  late String? _latexEpreuve;
  late String? _latexCorrige;

  bool _isPublishing = false;
  int _step = 0; // 0 = infos, 1 = fichiers, 2 = confirmation

  @override
  void initState() {
    super.initState();
    _latexEpreuve = widget.latexEpreuve;
    _latexCorrige = widget.latexCorrige;
    // Pre-fill teacher info
    _ecoleCtrl.text = widget.teacherProfile.ecole;
    _communeCtrl.text = widget.teacherProfile.commune;
    _departement = widget.teacherProfile.departement;
    _matiere = widget.teacherProfile.matierePrincipale;
  }

  Future<void> _pickPdf(bool isCorrige) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (result != null && result.files.first.path != null) {
      setState(() {
        if (isCorrige) {
          _pdfCorrige = File(result.files.first.path!);
        } else {
          _pdfEpreuve = File(result.files.first.path!);
        }
      });
    }
  }

  Future<void> _publish() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isPublishing = true);

    try {
      String? fileUrl;
      String? corrigeUrl;
      int nbPages = 0;
      double fileSizeKb = 0;

      final userId = _service.currentUser?.id ?? '';

      // Upload PDF épreuve (si fourni directement)
      if (_pdfEpreuve != null) {
        final bytes = await _pdfEpreuve!.readAsBytes();
        fileSizeKb = bytes.length / 1024;
        final path = 'epreuves/${userId}_${DateTime.now().millisecondsSinceEpoch}.pdf';
        fileUrl = await _service.uploadFile(
          bucket: 'epreuves',
          path: path,
          bytes: bytes,
          contentType: 'application/pdf',
        );
      } else if (_latexEpreuve != null && _latexEpreuve!.isNotEmpty) {
        // Compile LaTeX → PDF via service
        final result = await _latexService.compile(_latexEpreuve!);
        if (result.pdfBytes != null) {
          fileSizeKb = result.pdfBytes!.length / 1024;
          nbPages = result.pageCount ?? 0;
          final path = 'epreuves/${userId}_epreuve_${DateTime.now().millisecondsSinceEpoch}.pdf';
          fileUrl = await _service.uploadFile(
            bucket: 'epreuves',
            path: path,
            bytes: result.pdfBytes!,
            contentType: 'application/pdf',
          );
        }
      }

      // Upload corrigé
      if (_pdfCorrige != null) {
        final bytes = await _pdfCorrige!.readAsBytes();
        final path = 'epreuves/${userId}_corrige_${DateTime.now().millisecondsSinceEpoch}.pdf';
        corrigeUrl = await _service.uploadFile(
          bucket: 'epreuves',
          path: path,
          bytes: bytes,
          contentType: 'application/pdf',
        );
      } else if (_latexCorrige != null && _latexCorrige!.isNotEmpty) {
        final result = await _latexService.compile(_latexCorrige!);
        if (result.pdfBytes != null) {
          final path = 'epreuves/${userId}_corrige_${DateTime.now().millisecondsSinceEpoch}.pdf';
          corrigeUrl = await _service.uploadFile(
            bucket: 'epreuves',
            path: path,
            bytes: result.pdfBytes!,
            contentType: 'application/pdf',
          );
        }
      }

      // Publish to DB
      await _service.publishEpreuve({
        'titre': _titreCtrl.text.trim(),
        'matiere': _matiere,
        'niveau': _niveau,
        'classe': _classe,
        'departement': _departement,
        'commune': _communeCtrl.text.trim(),
        'ecole': _ecoleCtrl.text.trim(),
        'annee_scolaire': _anneeScolaire,
        'semestre': _semestre,
        'num_devoir': _numDevoir,
        'file_url': fileUrl,
        'corrige_url': corrigeUrl,
        'latex_epreuve': _latexEpreuve,
        'latex_corrige': _latexCorrige,
        'nb_pages': nbPages,
        'file_size_kb': fileSizeKb,
        'published_by': userId,
      });

      if (mounted) {
        Navigator.pop(context, true); // success
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Row(children: [
              Icon(Icons.check_circle, color: Colors.white),
              SizedBox(width: 10),
              Text('Épreuve publiée avec succès !'),
            ]),
            backgroundColor: AppColors.primary,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur : $e'), backgroundColor: AppColors.error),
        );
      }
    } finally {
      setState(() => _isPublishing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        title: Text('Publier une épreuve', style: theme.textTheme.titleLarge),
        actions: [
          if (_step > 0)
            TextButton(
              onPressed: () => setState(() => _step--),
              child: const Text('Retour'),
            ),
        ],
      ),
      body: Column(children: [
        // Step indicator
        _PublishStepIndicator(currentStep: _step),

        Expanded(
          child: Form(
            key: _formKey,
            child: IndexedStack(
              index: _step,
              children: [
                // Step 0: Informations
                _InfoStep(
                  titreCtrl: _titreCtrl,
                  ecoleCtrl: _ecoleCtrl,
                  communeCtrl: _communeCtrl,
                  departement: _departement,
                  matiere: _matiere,
                  niveau: _niveau,
                  classe: _classe,
                  anneeScolaire: _anneeScolaire,
                  semestre: _semestre,
                  numDevoir: _numDevoir,
                  onDeptChanged: (v) => setState(() => _departement = v),
                  onMatiereChanged: (v) => setState(() => _matiere = v),
                  onNiveauChanged: (v) => setState(() { _niveau = v; _classe = v == 'college' ? 'Tle C' : 'CM2'; }),
                  onClasseChanged: (v) => setState(() => _classe = v),
                  onAnneeChanged: (v) => setState(() => _anneeScolaire = v),
                  onSemestreChanged: (v) => setState(() => _semestre = v),
                  onDevoirChanged: (v) => setState(() => _numDevoir = v),
                  onNext: () => setState(() => _step = 1),
                ),

                // Step 1: Fichiers
                _FilesStep(
                  pdfEpreuve: _pdfEpreuve,
                  pdfCorrige: _pdfCorrige,
                  hasLatexEpreuve: _latexEpreuve?.isNotEmpty == true,
                  hasLatexCorrige: _latexCorrige?.isNotEmpty == true,
                  onPickEpreuve: () => _pickPdf(false),
                  onPickCorrige: () => _pickPdf(true),
                  onNext: () => setState(() => _step = 2),
                ),

                // Step 2: Confirmation
                _ConfirmStep(
                  titre: _titreCtrl.text,
                  matiere: _matiere,
                  classe: _classe,
                  semestre: _semestre,
                  numDevoir: _numDevoir,
                  anneeScolaire: _anneeScolaire,
                  ecole: _ecoleCtrl.text,
                  hasEpreuve: _pdfEpreuve != null || (_latexEpreuve?.isNotEmpty == true),
                  hasCorrige: _pdfCorrige != null || (_latexCorrige?.isNotEmpty == true),
                  isPublishing: _isPublishing,
                  onPublish: _publish,
                ),
              ],
            ),
          ),
        ),
      ]),
    );
  }
}

// ─── Step Indicator ───────────────────────────────────────────

class _PublishStepIndicator extends StatelessWidget {
  final int currentStep;
  const _PublishStepIndicator({required this.currentStep});

  static const _labels = ['Informations', 'Fichiers', 'Publication'];

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.white,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      child: Row(children: List.generate(_labels.length, (i) {
        final active = i <= currentStep;
        final current = i == currentStep;
        return Expanded(
          child: Row(children: [
            if (i > 0) Expanded(child: Container(
              height: 2, color: i <= currentStep ? AppColors.primary : AppColors.grey200,
            )),
            Column(children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                width: current ? 30 : 24, height: current ? 30 : 24,
                decoration: BoxDecoration(
                  color: active ? AppColors.primary : AppColors.grey200,
                  shape: BoxShape.circle,
                ),
                child: Center(child: active && !current
                    ? const Icon(Icons.check, color: Colors.white, size: 13)
                    : Text('${i + 1}', style: TextStyle(
                        color: active ? Colors.white : AppColors.grey400,
                        fontSize: current ? 13 : 11, fontWeight: FontWeight.w700))),
              ),
              const SizedBox(height: 4),
              Text(_labels[i], style: TextStyle(
                fontSize: 10,
                color: active ? AppColors.primary : AppColors.grey400,
                fontWeight: current ? FontWeight.w600 : FontWeight.w400,
              )),
            ]),
          ]),
        );
      })),
    );
  }
}

// ─── Step 0: Info ─────────────────────────────────────────────

class _InfoStep extends StatelessWidget {
  final TextEditingController titreCtrl;
  final TextEditingController ecoleCtrl;
  final TextEditingController communeCtrl;
  final String? departement;
  final String matiere;
  final String niveau;
  final String classe;
  final String anneeScolaire;
  final int semestre;
  final int numDevoir;
  final void Function(String?) onDeptChanged;
  final void Function(String) onMatiereChanged;
  final void Function(String) onNiveauChanged;
  final void Function(String) onClasseChanged;
  final void Function(String) onAnneeChanged;
  final void Function(int) onSemestreChanged;
  final void Function(int) onDevoirChanged;
  final VoidCallback onNext;

  const _InfoStep({
    required this.titreCtrl, required this.ecoleCtrl, required this.communeCtrl,
    required this.departement, required this.matiere, required this.niveau,
    required this.classe, required this.anneeScolaire, required this.semestre,
    required this.numDevoir, required this.onDeptChanged, required this.onMatiereChanged,
    required this.onNiveauChanged, required this.onClasseChanged, required this.onAnneeChanged,
    required this.onSemestreChanged, required this.onDevoirChanged, required this.onNext,
  });

  static const _depts = ['Alibori','Atacora','Atlantique','Borgou','Collines',
      'Couffo','Donga','Littoral','Mono','Ouémé','Plateau','Zou'];
  static const _matieres = ['Mathématiques','Sciences Physiques et Chimiques',
      'Sciences de la Vie et de la Terre','Français','Histoire-Géographie',
      'Philosophie','Anglais','Allemand','Espagnol'];
  static const _classesCollege = ['6ème','5ème','4ème','3ème','2nde',
      '1ère A','1ère B','1ère C','1ère D','Tle A','Tle B','Tle C','Tle D'];
  static const _classesPrimaire = ['CP1','CP2','CE1','CE2','CM1','CM2'];
  static const _annees = ['2024-2025','2023-2024','2022-2023','2021-2022'];

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(children: [
        TextFormField(
          controller: titreCtrl,
          decoration: const InputDecoration(
            labelText: 'Titre de l\'épreuve *',
            prefixIcon: Icon(Icons.title, color: AppColors.primaryMid, size: 20),
          ),
          validator: (v) => v?.isEmpty == true ? 'Requis' : null,
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          value: matiere,
          decoration: const InputDecoration(labelText: 'Matière *',
              prefixIcon: Icon(Icons.book_outlined, color: AppColors.primaryMid, size: 20)),
          items: _matieres.map((m) => DropdownMenuItem(value: m,
              child: Text(m, overflow: TextOverflow.ellipsis))).toList(),
          onChanged: (v) => onMatiereChanged(v!),
        ),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: DropdownButtonFormField<String>(
            value: niveau,
            decoration: const InputDecoration(labelText: 'Niveau'),
            items: const [
              DropdownMenuItem(value: 'college', child: Text('Collège/Lycée')),
              DropdownMenuItem(value: 'primaire', child: Text('Primaire')),
            ],
            onChanged: (v) => onNiveauChanged(v!),
          )),
          const SizedBox(width: 10),
          Expanded(child: DropdownButtonFormField<String>(
            value: classe,
            decoration: const InputDecoration(labelText: 'Classe *'),
            items: (niveau == 'college' ? _classesCollege : _classesPrimaire)
                .map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
            onChanged: (v) => onClasseChanged(v!),
          )),
        ]),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          value: departement,
          decoration: const InputDecoration(labelText: 'Département *',
              prefixIcon: Icon(Icons.location_city_outlined, color: AppColors.primaryMid, size: 20)),
          items: _depts.map((d) => DropdownMenuItem(value: d, child: Text(d))).toList(),
          onChanged: onDeptChanged,
          validator: (v) => v == null ? 'Requis' : null,
        ),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: TextFormField(
            controller: communeCtrl,
            decoration: const InputDecoration(labelText: 'Commune *'),
            validator: (v) => v?.isEmpty == true ? 'Requis' : null,
          )),
          const SizedBox(width: 10),
          Expanded(child: TextFormField(
            controller: ecoleCtrl,
            decoration: const InputDecoration(labelText: 'Établissement *'),
            validator: (v) => v?.isEmpty == true ? 'Requis' : null,
          )),
        ]),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          value: anneeScolaire,
          decoration: const InputDecoration(labelText: 'Année scolaire *',
              prefixIcon: Icon(Icons.calendar_today_outlined, color: AppColors.primaryMid, size: 20)),
          items: _annees.map((a) => DropdownMenuItem(value: a, child: Text(a))).toList(),
          onChanged: (v) => onAnneeChanged(v!),
        ),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: DropdownButtonFormField<int>(
            value: semestre,
            decoration: const InputDecoration(labelText: 'Semestre *'),
            items: [1, 2].map((s) => DropdownMenuItem(value: s,
                child: Text('${s}er Semestre'))).toList(),
            onChanged: (v) => onSemestreChanged(v!),
          )),
          const SizedBox(width: 10),
          Expanded(child: DropdownButtonFormField<int>(
            value: numDevoir,
            decoration: const InputDecoration(labelText: 'Devoir *'),
            items: [1, 2].map((d) => DropdownMenuItem(value: d,
                child: Text('Devoir $d'))).toList(),
            onChanged: (v) => onDevoirChanged(v!),
          )),
        ]),
        const SizedBox(height: 28),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: onNext,
            child: const Text('Suivant : Fichiers'),
          ),
        ),
      ]),
    );
  }
}

// ─── Step 1: Files ────────────────────────────────────────────

class _FilesStep extends StatelessWidget {
  final File? pdfEpreuve;
  final File? pdfCorrige;
  final bool hasLatexEpreuve;
  final bool hasLatexCorrige;
  final VoidCallback onPickEpreuve;
  final VoidCallback onPickCorrige;
  final VoidCallback onNext;

  const _FilesStep({
    required this.pdfEpreuve, required this.pdfCorrige,
    required this.hasLatexEpreuve, required this.hasLatexCorrige,
    required this.onPickEpreuve, required this.onPickCorrige,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(children: [
        const SizedBox(height: 8),
        Text('Fichiers de l\'épreuve', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 6),
        Text('Ajoutez les PDFs ou utilisez le LaTeX déjà saisi dans l\'éditeur.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
            textAlign: TextAlign.center),
        const SizedBox(height: 28),

        // Épreuve card
        _FileCard(
          label: 'Épreuve (PDF)',
          icon: Icons.description_outlined,
          file: pdfEpreuve,
          hasLatex: hasLatexEpreuve,
          latexLabel: '✓ LaTeX épreuve disponible — sera compilé en PDF',
          onPick: onPickEpreuve,
        ),
        const SizedBox(height: 16),

        // Corrigé card
        _FileCard(
          label: 'Corrigé (optionnel)',
          icon: Icons.check_circle_outline_rounded,
          file: pdfCorrige,
          hasLatex: hasLatexCorrige,
          latexLabel: '✓ LaTeX corrigé disponible — sera compilé en PDF',
          onPick: onPickCorrige,
          optional: true,
        ),

        const SizedBox(height: 28),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: (pdfEpreuve != null || hasLatexEpreuve) ? onNext : null,
            child: const Text('Suivant : Confirmer'),
          ),
        ),
        if (pdfEpreuve == null && !hasLatexEpreuve)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Un fichier épreuve est requis',
                style: TextStyle(fontSize: 12, color: AppColors.error)),
          ),
      ]),
    );
  }
}

class _FileCard extends StatelessWidget {
  final String label;
  final IconData icon;
  final File? file;
  final bool hasLatex;
  final String latexLabel;
  final VoidCallback onPick;
  final bool optional;

  const _FileCard({
    required this.label, required this.icon, required this.file,
    required this.hasLatex, required this.latexLabel,
    required this.onPick, this.optional = false,
  });

  @override
  Widget build(BuildContext context) {
    final hasFile = file != null || hasLatex;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: hasFile ? AppColors.primarySurface : AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: hasFile ? AppColors.primaryLighter : AppColors.divider,
          width: hasFile ? 1.5 : 1,
        ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, color: hasFile ? AppColors.primary : AppColors.grey400, size: 20),
          const SizedBox(width: 10),
          Text(label, style: Theme.of(context).textTheme.titleMedium),
          const Spacer(),
          if (hasFile)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text('✓', style: TextStyle(color: Colors.white, fontSize: 12)),
            ),
        ]),
        const SizedBox(height: 10),

        if (file != null) ...[
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(children: [
              const Icon(Icons.picture_as_pdf, color: AppColors.error, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(file!.path.split('/').last,
                  style: const TextStyle(fontSize: 13), overflow: TextOverflow.ellipsis)),
            ]),
          ),
        ] else if (hasLatex) ...[
          Text(latexLabel, style: const TextStyle(fontSize: 12, color: AppColors.primaryMid)),
        ] else ...[
          Text('Aucun fichier sélectionné${optional ? ' (optionnel)' : ''}',
              style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
        ],

        const SizedBox(height: 10),
        TextButton.icon(
          onPressed: onPick,
          icon: const Icon(Icons.upload_file_rounded, size: 16),
          label: Text(file != null ? 'Changer le PDF' : 'Choisir un PDF'),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            foregroundColor: AppColors.primaryMid,
          ),
        ),
      ]),
    );
  }
}

// ─── Step 2: Confirmation ─────────────────────────────────────

class _ConfirmStep extends StatelessWidget {
  final String titre;
  final String matiere;
  final String classe;
  final int semestre;
  final int numDevoir;
  final String anneeScolaire;
  final String ecole;
  final bool hasEpreuve;
  final bool hasCorrige;
  final bool isPublishing;
  final VoidCallback onPublish;

  const _ConfirmStep({
    required this.titre, required this.matiere, required this.classe,
    required this.semestre, required this.numDevoir, required this.anneeScolaire,
    required this.ecole, required this.hasEpreuve, required this.hasCorrige,
    required this.isPublishing, required this.onPublish,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 8),
        Text('Récapitulatif', style: theme.textTheme.headlineMedium),
        const SizedBox(height: 20),

        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.divider),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _ConfirmRow(label: 'Titre', value: titre.isEmpty ? '(non renseigné)' : titre),
            _ConfirmRow(label: 'Matière', value: matiere),
            _ConfirmRow(label: 'Classe', value: classe),
            _ConfirmRow(label: 'Établissement', value: ecole),
            _ConfirmRow(label: 'Semestre', value: '$semestre'),
            _ConfirmRow(label: 'Devoir', value: '$numDevoir'),
            _ConfirmRow(label: 'Année scolaire', value: anneeScolaire),
            const Divider(height: 20),
            Row(children: [
              _FileStatus(label: 'Épreuve', ok: hasEpreuve),
              const SizedBox(width: 12),
              _FileStatus(label: 'Corrigé', ok: hasCorrige),
            ]),
          ]),
        ),

        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.primarySurface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(children: [
            const Icon(Icons.info_outline, color: AppColors.primaryMid, size: 18),
            const SizedBox(width: 10),
            Expanded(child: Text(
              'Une fois publiée, l\'épreuve sera visible par tous les utilisateurs d\'ExaLab. Vous pourrez la modifier ultérieurement.',
              style: theme.textTheme.bodySmall?.copyWith(color: AppColors.primaryMid),
            )),
          ]),
        ),

        const SizedBox(height: 28),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: isPublishing ? null : onPublish,
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
            child: isPublishing
                ? const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    SizedBox(width: 18, height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation(Colors.white))),
                    SizedBox(width: 12),
                    Text('Publication en cours...'),
                  ])
                : const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.publish_rounded, size: 18),
                    SizedBox(width: 8),
                    Text('Publier l\'épreuve', style: TextStyle(fontSize: 16)),
                  ]),
          ),
        ).animate().fadeIn(delay: 300.ms),
      ]),
    );
  }
}

class _ConfirmRow extends StatelessWidget {
  final String label;
  final String value;
  const _ConfirmRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        SizedBox(
          width: 120,
          child: Text(label, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
        ),
        Expanded(child: Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500))),
      ]),
    );
  }
}

class _FileStatus extends StatelessWidget {
  final String label;
  final bool ok;
  const _FileStatus({required this.label, required this.ok});

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(ok ? Icons.check_circle : Icons.cancel_outlined,
          size: 16, color: ok ? AppColors.primary : AppColors.grey300),
      const SizedBox(width: 6),
      Text(label, style: TextStyle(
        fontSize: 12,
        color: ok ? AppColors.primary : AppColors.grey400,
        fontWeight: ok ? FontWeight.w600 : FontWeight.w400,
      )),
    ]);
  }
}
