// ============================================================
// presentation/profile/profile_screen.dart
// ============================================================
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../core/constants/app_colors.dart';
import '../../data/models/models.dart';
import '../../data/services/supabase_service.dart';

class ProfileScreen extends StatelessWidget {
  final StudentProfile? studentProfile;
  final TeacherProfile? teacherProfile;
  final String email;
  final VoidCallback onLogout;

  const ProfileScreen({
    super.key,
    this.studentProfile,
    this.teacherProfile,
    required this.email,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isStudent = studentProfile != null;
    final name = isStudent
        ? studentProfile!.displayName
        : teacherProfile?.displayName ?? 'Utilisateur';

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: CustomScrollView(
        slivers: [
          // Header
          SliverAppBar(
            expandedHeight: 200,
            pinned: true,
            automaticallyImplyLeading: false,
            leading: IconButton(
              tooltip: 'Retour au clavardage',
              onPressed: () => context.go('/chat'),
              icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
            ),
            backgroundColor: theme.colorScheme.primary,
            flexibleSpace: FlexibleSpaceBar(
              background: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [theme.colorScheme.primary, theme.colorScheme.primaryContainer],
                  ),
                ),
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Avatar
                        Container(
                          width: 64, height: 64,
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Text(
                              name.isNotEmpty ? name[0].toUpperCase() : 'U',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 28, fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(name, style: const TextStyle(
                          color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700,
                        )),
                        Text(
                          isStudent ? 'Élève · ${studentProfile!.classe}' : 'Enseignant(e)',
                          style: const TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Content
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverList(delegate: SliverChildListDelegate([

              // Info card
              _ProfileCard(
                title: 'Informations personnelles',
                icon: Icons.person_outline,
                children: [
                  _InfoRow(label: 'Email', value: email),
                  if (isStudent) ...[
                    _InfoRow(label: 'Classe', value: studentProfile!.classe),
                    _InfoRow(label: 'École', value: studentProfile!.ecole),
                    _InfoRow(label: 'Commune', value: studentProfile!.commune),
                    _InfoRow(label: 'Département', value: studentProfile!.departement),
                    _InfoRow(label: 'Statut', value: studentProfile!.statut == StatutEleve.redoublant ? 'Redoublant' : 'Nouveau'),
                  ] else if (teacherProfile != null) ...[
                    _InfoRow(label: 'Matière', value: teacherProfile!.matierePrincipale),
                    _InfoRow(label: 'École', value: teacherProfile!.ecole),
                    _InfoRow(label: 'Commune', value: teacherProfile!.commune),
                    _InfoRow(label: 'Département', value: teacherProfile!.departement),
                    if (teacherProfile!.grade != null)
                      _InfoRow(label: 'Grade', value: teacherProfile!.grade!),
                  ],
                ],
              ).animate().fadeIn(delay: 100.ms).slideY(begin: 0.1),

              const SizedBox(height: 12),

              // App settings card
              _ProfileCard(
                title: 'Application',
                icon: Icons.settings_outlined,
                children: [
                  _SettingRow(
                    label: 'Notifications',
                    icon: Icons.notifications_outlined,
                    trailing: Switch(
                      value: true,
                      onChanged: (_) {},
                      activeColor: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  _SettingRow(
                    label: 'Langue',
                    icon: Icons.language_outlined,
                    value: 'Français',
                    onTap: () {},
                  ),
                  _SettingRow(
                    label: 'Vider le cache',
                    icon: Icons.cleaning_services_outlined,
                    onTap: () => _clearCache(context),
                  ),
                ],
              ).animate().fadeIn(delay: 200.ms).slideY(begin: 0.1),

              const SizedBox(height: 12),

              // About card
              _ProfileCard(
                title: 'À propos',
                icon: Icons.info_outline,
                children: [
                  _SettingRow(label: 'Version', icon: Icons.new_releases_outlined, value: '1.0.0'),
                  _SettingRow(
                    label: 'Politique de confidentialité',
                    icon: Icons.privacy_tip_outlined,
                    onTap: () {},
                  ),
                  _SettingRow(
                    label: 'Conditions d\'utilisation',
                    icon: Icons.gavel_outlined,
                    onTap: () {},
                  ),
                ],
              ).animate().fadeIn(delay: 300.ms).slideY(begin: 0.1),

              const SizedBox(height: 16),

              // Logout
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _confirmLogout(context),
                  icon: const Icon(Icons.logout_rounded, color: AppColors.error),
                  label: const Text('Se déconnecter',
                      style: TextStyle(color: AppColors.error)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppColors.error),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ).animate().fadeIn(delay: 400.ms),

              const SizedBox(height: 32),
              Center(
                child: Text('ExaLab v1.0.0 — Pour l\'éducation béninoise 🇧🇯',
                    style: theme.textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ),
              const SizedBox(height: 20),
            ])),
          ),
        ],
      ),
    );
  }

  Future<void> _clearCache(BuildContext ctx) async {
    await showDialog(
      context: ctx,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Vider le cache'),
        content: const Text('Les fichiers temporaires seront supprimés.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              ScaffoldMessenger.of(ctx).showSnackBar(
                const SnackBar(content: Text('Cache vidé avec succès')),
              );
            },
            child: const Text('Vider'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext ctx) async {
    final confirm = await showDialog<bool>(
      context: ctx,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Se déconnecter ?'),
        content: const Text('Vous serez redirigé vers la page de connexion.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Déconnecter'),
          ),
        ],
      ),
    );
    if (confirm == true) onLogout();
  }
}

class _ProfileCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;

  const _ProfileCard({required this.title, required this.icon, required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Row(children: [
            Icon(icon, size: 16, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 8),
            Text(title, style: TextStyle(
              fontSize: 12, fontWeight: FontWeight.w600,
              color: Theme.of(context).colorScheme.onSurfaceVariant, letterSpacing: 0.5,
            )),
          ]),
        ),
        const Divider(height: 1),
        ...children,
      ]),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(children: [
        SizedBox(width: 110, child: Text(label,
            style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant))),
        Expanded(child: Text(value, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Theme.of(context).colorScheme.onSurface))),
      ]),
    );
  }
}

class _SettingRow extends StatelessWidget {
  final String label;
  final IconData icon;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _SettingRow({
    required this.label, required this.icon,
    this.value, this.trailing, this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(children: [
          Icon(icon, size: 18, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.onSurface))),
          if (trailing != null) trailing!
          else if (value != null)
            Text(value!, style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant))
          else if (onTap != null)
            Icon(Icons.chevron_right, size: 18, color: Theme.of(context).colorScheme.onSurfaceVariant),
        ]),
      ),
    );
  }
}
