// ============================================================
// presentation/home/home_shells_v2.dart
// Consolidated shells for Student, Teacher and Splash
// ============================================================
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../core/constants/app_colors.dart';
import '../../data/models/models.dart';
import '../../data/services/supabase_service.dart';
import '../chat/chat_screen.dart';
import '../epreuves/epreuves_screen.dart';
import '../latex_editor/latex_editor_screen.dart';
import '../latex_editor/my_files_screen.dart';
import '../profile/profile_screen.dart';

// ─── STUDENT HOME V2 ─────────────────────────────────────────

class StudentHomeV2 extends ConsumerStatefulWidget {
  final StudentProfile studentProfile;
  final String email;

  const StudentHomeV2({
    super.key,
    required this.studentProfile,
    required this.email,
  });

  @override
  ConsumerState<StudentHomeV2> createState() => _StudentHomeV2State();
}

class _StudentHomeV2State extends ConsumerState<StudentHomeV2> {
  int _selectedIndex = 0;
  late final List<Widget> _pages;

  @override
  void initState() {
    super.initState();
    _pages = [
      ChatScreen(studentProfile: widget.studentProfile),
      const EpreuvesScreen(),
      ProfileScreen(
        studentProfile: widget.studentProfile,
        email: widget.email,
        onLogout: _logout,
      ),
    ];
  }

  Future<void> _logout() async {
    await SupabaseService().signOut();
    if (mounted) {
      context.go('/auth');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _selectedIndex, children: _pages),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.divider)),
        ),
        child: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: (i) => setState(() => _selectedIndex = i),
          backgroundColor: AppColors.white,
          surfaceTintColor: Colors.transparent,
          indicatorColor: AppColors.primarySurface,
          height: 68,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.chat_bubble_outline_rounded),
              selectedIcon: Icon(Icons.chat_bubble_rounded, color: AppColors.primary),
              label: 'Mentor IA',
            ),
            NavigationDestination(
              icon: Icon(Icons.description_outlined),
              selectedIcon: Icon(Icons.description_rounded, color: AppColors.primary),
              label: 'Épreuves',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded, color: AppColors.primary),
              label: 'Profil',
            ),
          ],
        ),
      ),
    );
  }
}

// ─── TEACHER HOME V2 ─────────────────────────────────────────

class TeacherHomeV2 extends ConsumerStatefulWidget {
  final TeacherProfile teacherProfile;
  final String email;

  const TeacherHomeV2({
    super.key,
    required this.teacherProfile,
    required this.email,
  });

  @override
  ConsumerState<TeacherHomeV2> createState() => _TeacherHomeV2State();
}

class _TeacherHomeV2State extends ConsumerState<TeacherHomeV2> {
  int _selectedIndex = 0;
  late final List<Widget> _pages;

  @override
  void initState() {
    super.initState();
    _pages = [
      ChatScreen(teacherProfile: widget.teacherProfile),
      const EpreuvesScreen(),
      const MyFilesScreen(),
      ProfileScreen(
        teacherProfile: widget.teacherProfile,
        email: widget.email,
        onLogout: _logout,
      ),
    ];
  }

  Future<void> _logout() async {
    await SupabaseService().signOut();
    if (mounted) {
      context.go('/auth');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _selectedIndex, children: _pages),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.divider)),
        ),
        child: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: (i) => setState(() => _selectedIndex = i),
          backgroundColor: AppColors.white,
          surfaceTintColor: Colors.transparent,
          indicatorColor: AppColors.primarySurface,
          height: 68,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.chat_bubble_outline_rounded),
              selectedIcon: Icon(Icons.chat_bubble_rounded, color: AppColors.primary),
              label: 'Assistant',
            ),
            NavigationDestination(
              icon: Icon(Icons.description_outlined),
              selectedIcon: Icon(Icons.description_rounded, color: AppColors.primary),
              label: 'Épreuves',
            ),
            NavigationDestination(
              icon: Icon(Icons.folder_outlined),
              selectedIcon: Icon(Icons.folder_rounded, color: AppColors.primary),
              label: 'Mes fichiers',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded, color: AppColors.primary),
              label: 'Profil',
            ),
          ],
        ),
      ),
      floatingActionButton: _selectedIndex == 2
          ? FloatingActionButton.extended(
              heroTag: 'new_latex',
              onPressed: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => LatexEditorScreen(teacherProfile: widget.teacherProfile),
              )),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Nouveau'),
              backgroundColor: AppColors.primary,
              elevation: 2,
            )
          : null,
    );
  }
}

// ─── SPLASH SCREEN ───────────────────────────────────────────

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _navigate();
  }

  Future<void> _navigate() async {
    try {
      debugPrint('SplashScreen: Starting navigation logic');
      await Future.delayed(const Duration(milliseconds: 1500));
      if (!mounted) return;

      final service = SupabaseService();
      final user = service.currentUser;
      debugPrint('SplashScreen: Current user: ${user?.id}');

      if (user == null) {
        debugPrint('SplashScreen: No user found, navigating to /auth');
        if (mounted) context.go('/auth');
        return;
      }

      debugPrint('SplashScreen: Fetching profile for user ${user.id}');
      final profile = await service.getProfile(user.id);
      debugPrint('SplashScreen: Profile data: $profile');
      if (!mounted) return;

      if (profile == null || !(profile['onboarding_complete'] ?? false)) {
        debugPrint('SplashScreen: Onboarding incomplete, navigating to /role-select');
        context.go('/role-select');
        return;
      }

      final role = profile['role'];
      debugPrint('SplashScreen: Onboarding complete, navigating to home for role: $role');
      if (role == 'teacher') {
        context.go('/teacher');
      } else {
        context.go('/student');
      }
    } catch (e) {
      debugPrint('SplashScreen ERROR: $e');
      if (mounted) context.go('/auth');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primary,
      body: Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            width: 80, height: 80,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.15),
              borderRadius: BorderRadius.circular(22),
            ),
            child: const Center(
              child: Image(
                image: AssetImage('assets/icons/logo.png'),
                width: 52,
                height: 52,
              ),
            ),
          ).animate()
              .scale(begin: const Offset(0.5, 0.5), duration: 600.ms, curve: Curves.elasticOut)
              .fadeIn(),
          const SizedBox(height: 20),
          const Text('ExaLab', style: TextStyle(
            color: Colors.white, fontSize: 32, fontWeight: FontWeight.w700,
          )).animate().fadeIn(delay: 400.ms).slideY(begin: 0.3),
          const SizedBox(height: 8),
          const Text('Mentor IA pour le Bénin', style: TextStyle(
            color: Colors.white60, fontSize: 14,
          )).animate().fadeIn(delay: 600.ms),
          const SizedBox(height: 60),
          const SizedBox(
            width: 24, height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation(Colors.white38),
            ),
          ).animate().fadeIn(delay: 800.ms),
        ]),
      ),
    );
  }
}
