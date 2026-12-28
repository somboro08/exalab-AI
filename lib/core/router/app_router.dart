import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../presentation/onboarding/onboarding_screens.dart';
import '../../presentation/onboarding/teacher_onboarding_screen.dart';
import '../../presentation/home/home_shells_v2.dart';
import '../../presentation/auth/auth_screen.dart';
import '../../providers/auth_provider.dart';
import '../../data/models/models.dart';

final GoRouter appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      builder: (ctx, state) => const SplashScreen(),
    ),
    GoRoute(
      path: '/auth',
      builder: (ctx, state) => const AuthScreen(),
    ),
    GoRoute(
      path: '/onboarding',
      builder: (ctx, state) {
        final role = state.uri.queryParameters['role'] ?? 'student';
        return Consumer(
          builder: (context, ref, _) {
            final user = ref.watch(currentUserProvider);
            if (user == null) return const AuthScreen();

            if (role == 'teacher') {
              return TeacherOnboardingScreen(
                onComplete: (data) async {
                  final service = ref.read(supabaseServiceProvider);
                  final profile = TeacherProfile(
                    id: const Uuid().v4(),
                    userId: user.id,
                    prenom: data['prenom'],
                    nom: data['nom'],
                    departement: data['departement'],
                    commune: data['commune'],
                    ecole: data['ecole'],
                    matierePrincipale: data['matiere_principale'],
                    grade: data['grade'],
                  );
                  await service.saveTeacherProfile(profile);
                  await service.createProfile(userId: user.id, role: 'teacher');
                  await service.markOnboardingComplete(user.id);
                  ref.invalidate(teacherProfileProvider(user.id));
                  if (context.mounted) context.go('/teacher');
                },
              );
            }
            return StudentOnboardingScreen(
              onComplete: (data) async {
                final service = ref.read(supabaseServiceProvider);
                final profile = StudentProfile(
                  id: const Uuid().v4(),
                  userId: user.id,
                  prenom: data['prenom'],
                  nom: data['nom'],
                  departement: data['departement'],
                  commune: data['commune'],
                  arrondissement: data['arrondissement'],
                  ecole: data['ecole'],
                  niveau: data['niveau'] == 'primaire' 
                      ? NiveauScolaire.primaire 
                      : NiveauScolaire.college,
                  classe: data['classe'],
                  statut: data['statut'] == 'redoublant'
                      ? StatutEleve.redoublant
                      : StatutEleve.nouveau,
                );
                await service.saveStudentProfile(profile);
                await service.createProfile(userId: user.id, role: 'student');
                await service.markOnboardingComplete(user.id);
                ref.invalidate(studentProfileProvider(user.id));
                if (context.mounted) context.go('/student');
              },
            );
          },
        );
      },
    ),
    GoRoute(
      path: '/role-select',
      builder: (ctx, state) => OnboardingRoleScreen(
        onRoleSelected: (role) => ctx.go('/onboarding?role=$role'),
      ),
    ),
    GoRoute(
      path: '/student',
      builder: (ctx, state) => const HomeRouterWrapper(role: 'student'),
    ),
    GoRoute(
      path: '/teacher',
      builder: (ctx, state) => const HomeRouterWrapper(role: 'teacher'),
    ),
  ],
);

class HomeRouterWrapper extends ConsumerWidget {
  final String role;
  const HomeRouterWrapper({super.key, required this.role});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    if (user == null) {
      return const AuthScreen();
    }

    if (role == 'student') {
      final profileAsync = ref.watch(studentProfileProvider(user.id));
      return profileAsync.when(
        data: (profile) => profile != null
            ? StudentHomeV2(studentProfile: profile, email: user.email ?? '')
            : const Scaffold(body: Center(child: Text('Profil étudiant non trouvé'))),
        loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
        error: (e, _) => Scaffold(body: Center(child: Text('Erreur: $e'))),
      );
    } else {
      final profileAsync = ref.watch(teacherProfileProvider(user.id));
      return profileAsync.when(
        data: (profile) => profile != null
            ? TeacherHomeV2(teacherProfile: profile, email: user.email ?? '')
            : const Scaffold(body: Center(child: Text('Profil enseignant non trouvé'))),
        loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
        error: (e, _) => Scaffold(body: Center(child: Text('Erreur: $e'))),
      );
    }
  }
}
