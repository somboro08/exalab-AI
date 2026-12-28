// ============================================================
// onboarding/onboarding_role_screen.dart
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../core/constants/app_colors.dart';

class OnboardingRoleScreen extends StatelessWidget {
  final void Function(String role) onRoleSelected;

  const OnboardingRoleScreen({super.key, required this.onRoleSelected});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppColors.cream,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 48),
              // Logo + Nom
              Row(children: [
                Container(
                  width: 44, height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Center(
                    child: Image(
                      image: AssetImage('assets/icons/logo.png'),
                      width: 28,
                      height: 28,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text('ExaLab', style: theme.textTheme.headlineLarge?.copyWith(
                  color: AppColors.primary,
                )),
              ]).animate().fadeIn(delay: 100.ms).slideY(begin: -0.2),

              const SizedBox(height: 48),

              Text('Bienvenue !', style: theme.textTheme.displayMedium)
                  .animate().fadeIn(delay: 200.ms).slideX(begin: -0.1),
              const SizedBox(height: 8),
              Text(
                'Ton mentor IA pour les examens du Bénin.\nDis-nous qui tu es pour commencer.',
                style: theme.textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
              ).animate().fadeIn(delay: 300.ms),

              const SizedBox(height: 48),

              Text('Je suis...', style: theme.textTheme.titleLarge?.copyWith(
                color: AppColors.textSecondary,
              )).animate().fadeIn(delay: 400.ms),
              const SizedBox(height: 16),

              // Carte Étudiant
              _RoleCard(
                icon: Icons.school_rounded,
                label: 'Élève / Étudiant',
                subtitle: 'Collégien, lycéen ou étudiant cherchant de l\'aide',
                color: AppColors.primary,
                delay: 500,
                onTap: () => onRoleSelected('student'),
              ),
              const SizedBox(height: 16),

              // Carte Enseignant
              _RoleCard(
                icon: Icons.person_rounded,
                label: 'Enseignant',
                subtitle: 'Professeur souhaitant créer et partager des épreuves',
                color: AppColors.primaryMid,
                delay: 600,
                onTap: () => onRoleSelected('teacher'),
              ),

              const Spacer(),
              Center(
                child: Text(
                  'ExaLab — Pour l\'éducation béninoise',
                  style: theme.textTheme.bodySmall?.copyWith(color: AppColors.grey300),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final Color color;
  final int delay;
  final VoidCallback onTap;

  const _RoleCard({
    required this.icon, required this.label, required this.subtitle,
    required this.color, required this.delay, required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.divider),
            boxShadow: [
              BoxShadow(
                color: color.withOpacity(0.06),
                blurRadius: 12,
                offset: const Offset(0, 4),
              )
            ],
          ),
          child: Row(children: [
            Container(
              width: 52, height: 52,
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: color, size: 26),
            ),
            const SizedBox(width: 16),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
              ],
            )),
            Icon(Icons.arrow_forward_ios_rounded, size: 16, color: color),
          ]),
        ),
      ),
    ).animate().fadeIn(delay: Duration(milliseconds: delay)).slideY(begin: 0.2);
  }
}

// ============================================================
// onboarding/student_onboarding_screen.dart
// ============================================================
class StudentOnboardingScreen extends StatefulWidget {
  final void Function(Map<String, dynamic> data) onComplete;

  const StudentOnboardingScreen({super.key, required this.onComplete});

  @override
  State<StudentOnboardingScreen> createState() => _StudentOnboardingScreenState();
}

class _StudentOnboardingScreenState extends State<StudentOnboardingScreen> {
  final _pageController = PageController();
  int _currentPage = 0;
  final _formData = <String, dynamic>{};

  final _steps = ['Identité', 'Localisation', 'École', 'Classe'];

  // Step 1 controllers
  final _prenomCtrl = TextEditingController();
  final _nomCtrl = TextEditingController();

  // Step 2 data
  String? _departement;
  final _communeCtrl = TextEditingController();
  final _arrondissementCtrl = TextEditingController();

  // Step 3 data
  final _ecoleCtrl = TextEditingController();

  // Step 4 data
  String _niveau = 'college';
  String? _classe;
  String _statut = 'nouveau';

  void _nextPage() {
    if (_currentPage < _steps.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
      setState(() => _currentPage++);
    } else {
      _submit();
    }
  }

  void _previousPage() {
    if (_currentPage > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
      setState(() => _currentPage--);
    }
  }

  void _submit() {
    final classes = _niveau == 'college'
        ? AppOnboardingConstants.classesCollege
        : AppOnboardingConstants.classesPrimaire;

    widget.onComplete({
      'prenom': _prenomCtrl.text.trim(),
      'nom': _nomCtrl.text.trim(),
      'departement': _departement ?? '',
      'commune': _communeCtrl.text.trim(),
      'arrondissement': _arrondissementCtrl.text.trim(),
      'ecole': _ecoleCtrl.text.trim(),
      'niveau': _niveau,
      'classe': _classe ?? classes.first,
      'statut': _statut,
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: _currentPage > 0
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: _previousPage,
              )
            : null,
        title: Text('Profil élève', style: theme.textTheme.titleLarge),
      ),
      body: Column(children: [
        // Progress stepper
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: _StepIndicator(
            steps: _steps,
            currentStep: _currentPage,
          ),
        ),
        Expanded(
          child: PageView(
            controller: _pageController,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              _OnboardingPage(
                title: 'Comment t\'appelles-tu ?',
                subtitle: 'Tes informations personnelles',
                child: Column(children: [
                  _ExaField(controller: _prenomCtrl, label: 'Prénom', icon: Icons.person_outline),
                  const SizedBox(height: 16),
                  _ExaField(controller: _nomCtrl, label: 'Nom de famille', icon: Icons.person_outline),
                ]),
                onNext: _nextPage,
                isLast: false,
              ),
              _OnboardingPage(
                title: 'Où es-tu ?',
                subtitle: 'Ta localisation géographique',
                child: Column(children: [
                  _ExaDropdown(
                    label: 'Département',
                    value: _departement,
                    items: AppOnboardingConstants.departementsBenin,
                    onChanged: (v) => setState(() => _departement = v),
                    icon: Icons.location_city_outlined,
                  ),
                  const SizedBox(height: 16),
                  _ExaField(controller: _communeCtrl, label: 'Commune', icon: Icons.map_outlined),
                  const SizedBox(height: 16),
                  _ExaField(controller: _arrondissementCtrl, label: 'Arrondissement', icon: Icons.pin_drop_outlined),
                ]),
                onNext: _nextPage,
                isLast: false,
              ),
              _OnboardingPage(
                title: 'Ton établissement ?',
                subtitle: 'Le nom de ton école ou collège',
                child: _ExaField(
                  controller: _ecoleCtrl,
                  label: 'Nom de l\'établissement',
                  icon: Icons.school_outlined,
                  hint: 'ex: CEG Parakou',
                ),
                onNext: _nextPage,
                isLast: false,
              ),
              _OnboardingPage(
                title: 'Ta classe ?',
                subtitle: 'Niveau et statut scolaire',
                child: Column(children: [
                  // Niveau toggle
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.grey100,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(children: [
                      _ToggleButton(
                        label: 'Collège / Lycée',
                        selected: _niveau == 'college',
                        onTap: () => setState(() { _niveau = 'college'; _classe = null; }),
                      ),
                      _ToggleButton(
                        label: 'Primaire',
                        selected: _niveau == 'primaire',
                        onTap: () => setState(() { _niveau = 'primaire'; _classe = null; }),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 16),
                  _ExaDropdown(
                    label: 'Classe',
                    value: _classe,
                    items: _niveau == 'college'
                        ? AppOnboardingConstants.classesCollege
                        : AppOnboardingConstants.classesPrimaire,
                    onChanged: (v) => setState(() => _classe = v),
                    icon: Icons.class_outlined,
                  ),
                  const SizedBox(height: 16),
                  // Statut
                  Row(children: [
                    Expanded(child: _StatusCard(
                      label: 'Nouveau',
                      icon: Icons.star_outline_rounded,
                      selected: _statut == 'nouveau',
                      onTap: () => setState(() => _statut = 'nouveau'),
                    )),
                    const SizedBox(width: 12),
                    Expanded(child: _StatusCard(
                      label: 'Redoublant',
                      icon: Icons.replay_rounded,
                      selected: _statut == 'redoublant',
                      onTap: () => setState(() => _statut = 'redoublant'),
                    )),
                  ]),
                ]),
                onNext: _nextPage,
                isLast: true,
              ),
            ],
          ),
        ),
      ]),
    );
  }
}

// ─── Shared onboarding widgets ───────────────────────────────

class _StepIndicator extends StatelessWidget {
  final List<String> steps;
  final int currentStep;

  const _StepIndicator({required this.steps, required this.currentStep});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List.generate(steps.length, (i) {
        final isActive = i <= currentStep;
        final isCurrent = i == currentStep;
        return Expanded(
          child: Row(children: [
            if (i > 0) Expanded(
              child: Container(
                height: 2,
                color: i <= currentStep ? AppColors.primary : AppColors.grey200,
              ),
            ),
            Column(children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                width: isCurrent ? 32 : 24,
                height: isCurrent ? 32 : 24,
                decoration: BoxDecoration(
                  color: isActive ? AppColors.primary : AppColors.grey200,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: isActive && !isCurrent
                      ? const Icon(Icons.check, color: Colors.white, size: 14)
                      : Text('${i + 1}', style: TextStyle(
                          color: isActive ? Colors.white : AppColors.grey400,
                          fontSize: isCurrent ? 13 : 11,
                          fontWeight: FontWeight.w600,
                        )),
                ),
              ),
              const SizedBox(height: 4),
              Text(steps[i], style: TextStyle(
                fontSize: 10,
                color: isActive ? AppColors.primary : AppColors.grey400,
                fontWeight: isCurrent ? FontWeight.w600 : FontWeight.w400,
              )),
            ]),
          ]),
        );
      }),
    );
  }
}

class _OnboardingPage extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;
  final VoidCallback onNext;
  final bool isLast;

  const _OnboardingPage({
    required this.title,
    required this.subtitle,
    required this.child,
    required this.onNext,
    required this.isLast,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
              child: Text(isLast ? 'Commencer 🎉' : 'Suivant'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExaField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final IconData icon;
  final String? hint;

  const _ExaField({
    required this.controller,
    required this.label,
    required this.icon,
    this.hint,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: AppColors.primaryMid, size: 20),
      ),
    );
  }
}

class _ExaDropdown extends StatelessWidget {
  final String label;
  final String? value;
  final List<String> items;
  final void Function(String?) onChanged;
  final IconData icon;

  const _ExaDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      value: value,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: AppColors.primaryMid, size: 20),
      ),
      items: items.map((item) => DropdownMenuItem(
        value: item,
        child: Text(item),
      )).toList(),
      onChanged: onChanged,
    );
  }
}

class _ToggleButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ToggleButton({required this.label, required this.selected, required this.onTap});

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
            color: selected ? AppColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Center(
            child: Text(label, style: TextStyle(
              color: selected ? Colors.white : AppColors.textSecondary,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              fontSize: 13,
            )),
          ),
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _StatusCard({
    required this.label, required this.icon,
    required this.selected, required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: selected ? AppColors.primarySurface : AppColors.grey100,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppColors.primary : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Column(children: [
          Icon(icon, color: selected ? AppColors.primary : AppColors.grey400, size: 22),
          const SizedBox(height: 6),
          Text(label, style: TextStyle(
            color: selected ? AppColors.primary : AppColors.textSecondary,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            fontSize: 13,
          )),
        ]),
      ),
    );
  }
}

// Constants used locally
class AppOnboardingConstants {
  static const List<String> departementsBenin = [
    'Alibori', 'Atacora', 'Atlantique', 'Borgou', 'Collines',
    'Couffo', 'Donga', 'Littoral', 'Mono', 'Ouémé', 'Plateau', 'Zou',
  ];
  static const List<String> classesCollege = [
    '6ème', '5ème', '4ème', '3ème',
    '2nde', '1ère A', '1ère B', '1ère C', '1ère D',
    'Tle A', 'Tle B', 'Tle C', 'Tle D',
  ];
  static const List<String> classesPrimaire = ['CP1', 'CP2', 'CE1', 'CE2', 'CM1', 'CM2'];
}
