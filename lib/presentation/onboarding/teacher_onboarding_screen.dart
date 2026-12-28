// ============================================================
// presentation/onboarding/teacher_onboarding_screen.dart
// ============================================================
import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';

class TeacherOnboardingScreen extends StatefulWidget {
  final void Function(Map<String, dynamic> data) onComplete;

  const TeacherOnboardingScreen({super.key, required this.onComplete});

  @override
  State<TeacherOnboardingScreen> createState() => _TeacherOnboardingScreenState();
}

class _TeacherOnboardingScreenState extends State<TeacherOnboardingScreen> {
  final _pageController = PageController();
  int _currentPage = 0;

  final _prenomCtrl = TextEditingController();
  final _nomCtrl = TextEditingController();
  String? _departement;
  final _communeCtrl = TextEditingController();
  final _ecoleCtrl = TextEditingController();
  String _matiere = 'Mathématiques';
  final _gradeCtrl = TextEditingController();

  final _steps = ['Identité', 'Localisation', 'Enseignement'];

  void _next() {
    if (_currentPage < _steps.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
      setState(() => _currentPage++);
    } else {
      widget.onComplete({
        'prenom': _prenomCtrl.text.trim(),
        'nom': _nomCtrl.text.trim(),
        'departement': _departement ?? '',
        'commune': _communeCtrl.text.trim(),
        'ecole': _ecoleCtrl.text.trim(),
        'matiere_principale': _matiere,
        'grade': _gradeCtrl.text.trim(),
      });
    }
  }

  void _prev() {
    if (_currentPage > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
      setState(() => _currentPage--);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        leading: _currentPage > 0
            ? IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: _prev)
            : null,
        title: Text('Profil enseignant', style: theme.textTheme.titleLarge),
      ),
      body: Column(children: [
        // Step indicator
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: LinearProgressIndicator(
            value: (_currentPage + 1) / _steps.length,
            backgroundColor: AppColors.grey200,
            valueColor: const AlwaysStoppedAnimation(AppColors.primary),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        Expanded(
          child: PageView(
            controller: _pageController,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              // Page 1: Identité
              _TeacherPage(
                title: 'Votre identité',
                subtitle: 'Comment vous appelle-t-on ?',
                onNext: _next,
                isLast: false,
                child: Column(children: [
                  _Field(controller: _prenomCtrl, label: 'Prénom', icon: Icons.person_outline),
                  const SizedBox(height: 16),
                  _Field(controller: _nomCtrl, label: 'Nom de famille', icon: Icons.person_outline),
                  const SizedBox(height: 16),
                  _Field(controller: _gradeCtrl, label: 'Grade (optionnel)',
                      icon: Icons.workspace_premium_outlined, hint: 'ex: CAPES, Agrégé...'),
                ]),
              ),
              // Page 2: Localisation
              _TeacherPage(
                title: 'Votre établissement',
                subtitle: 'Où enseignez-vous ?',
                onNext: _next,
                isLast: false,
                child: Column(children: [
                  _Dropdown(
                    label: 'Département',
                    value: _departement,
                    items: const ['Alibori', 'Atacora', 'Atlantique', 'Borgou', 'Collines',
                        'Couffo', 'Donga', 'Littoral', 'Mono', 'Ouémé', 'Plateau', 'Zou'],
                    onChanged: (v) => setState(() => _departement = v),
                    icon: Icons.location_city_outlined,
                  ),
                  const SizedBox(height: 16),
                  _Field(controller: _communeCtrl, label: 'Commune', icon: Icons.map_outlined),
                  const SizedBox(height: 16),
                  _Field(controller: _ecoleCtrl, label: 'Établissement',
                      icon: Icons.school_outlined, hint: 'ex: CEG Parakou'),
                ]),
              ),
              // Page 3: Enseignement
              _TeacherPage(
                title: 'Votre matière',
                subtitle: 'Quelle matière enseignez-vous ?',
                onNext: _next,
                isLast: true,
                child: Column(children: [
                  _Dropdown(
                    label: 'Matière principale',
                    value: _matiere,
                    items: const [
                      'Mathématiques', 'Sciences Physiques et Chimiques',
                      'Sciences de la Vie et de la Terre', 'Français',
                      'Histoire-Géographie', 'Philosophie', 'Anglais', 'Allemand', 'Espagnol',
                    ],
                    onChanged: (v) => setState(() => _matiere = v ?? _matiere),
                    icon: Icons.book_outlined,
                  ),
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.primarySurface,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(children: [
                      const Icon(Icons.auto_awesome, color: AppColors.primary, size: 20),
                      const SizedBox(width: 12),
                      Expanded(child: Text(
                        'ExaLab Mentor connaîtra votre profil pour personnaliser les épreuves générées et les corrections IA.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.primaryMid,
                        ),
                      )),
                    ]),
                  ),
                ]),
              ),
            ],
          ),
        ),
      ]),
    );
  }
}

class _TeacherPage extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;
  final VoidCallback onNext;
  final bool isLast;

  const _TeacherPage({
    required this.title, required this.subtitle,
    required this.child, required this.onNext, required this.isLast,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 16),
        Text(title, style: Theme.of(context).textTheme.displayMedium),
        const SizedBox(height: 6),
        Text(subtitle, style: Theme.of(context).textTheme.bodyLarge?.copyWith(
          color: AppColors.textSecondary,
        )),
        const SizedBox(height: 32),
        child,
        const SizedBox(height: 40),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: onNext,
            child: Text(isLast ? 'Commencer à enseigner 🎓' : 'Suivant'),
          ),
        ),
      ]),
    );
  }
}

class _Field extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final IconData icon;
  final String? hint;

  const _Field({required this.controller, required this.label, required this.icon, this.hint});

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    decoration: InputDecoration(
      labelText: label, hintText: hint,
      prefixIcon: Icon(icon, color: AppColors.primaryMid, size: 20),
    ),
  );
}

class _Dropdown extends StatelessWidget {
  final String label;
  final String? value;
  final List<String> items;
  final void Function(String?) onChanged;
  final IconData icon;

  const _Dropdown({
    required this.label, required this.value,
    required this.items, required this.onChanged, required this.icon,
  });

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    value: value,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: AppColors.primaryMid, size: 20),
    ),
    items: items.map((i) => DropdownMenuItem(value: i, child: Text(i, overflow: TextOverflow.ellipsis))).toList(),
    onChanged: onChanged,
  );
}
