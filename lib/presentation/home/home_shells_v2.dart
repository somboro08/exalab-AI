// ============================================================
// presentation/home/home_shells_v2.dart
// Now focused on pure AI Chat experience
// ============================================================
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../core/constants/app_colors.dart';
import '../../data/models/models.dart';
import '../../data/services/supabase_service.dart';
import 'chat_shell.dart';

// ─── STUDENT HOME ────────────────────────────────────────────

class StudentHomeV2 extends ConsumerWidget {
  final StudentProfile studentProfile;
  final String email;

  const StudentHomeV2({
    super.key,
    required this.studentProfile,
    required this.email,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ChatShell(
      studentProfile: studentProfile,
      email: email,
    );
  }
}

// ─── TEACHER HOME ────────────────────────────────────────────

class TeacherHomeV2 extends ConsumerWidget {
  final TeacherProfile teacherProfile;
  final String email;

  const TeacherHomeV2({
    super.key,
    required this.teacherProfile,
    required this.email,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ChatShell(
      teacherProfile: teacherProfile,
      email: email,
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
      await Future.delayed(const Duration(milliseconds: 1400));
      if (!mounted) return;

      final service = SupabaseService();
      final user = service.currentUser;

      if (user == null) {
        if (mounted) context.go('/auth');
        return;
      }

      final profile = await service.getProfile(user.id);
      if (!mounted) return;

      if (profile == null || !(profile['onboarding_complete'] ?? false)) {
        context.go('/role-select');
        return;
      }

      final role = profile['role'];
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
            width: 84, height: 84,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.15),
              borderRadius: BorderRadius.circular(24),
            ),
            child: const Center(
              child: Image(
                image: AssetImage('assets/icons/logo.png'),
                width: 54,
                height: 54,
              ),
            ),
          ).animate()
              .scale(begin: const Offset(0.5, 0.5), duration: 600.ms, curve: Curves.elasticOut)
              .fadeIn(),
          const SizedBox(height: 22),
          const Text('ExaLab', style: TextStyle(
            color: Colors.white, fontSize: 34, fontWeight: FontWeight.w700,
          )).animate().fadeIn(delay: 400.ms).slideY(begin: 0.3),
          const SizedBox(height: 8),
          const Text('Mentor IA pour les maths', style: TextStyle(
            color: Colors.white60, fontSize: 15,
          )).animate().fadeIn(delay: 600.ms),
          const SizedBox(height: 56),
          const SizedBox(
            width: 26, height: 26,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              valueColor: AlwaysStoppedAnimation(Colors.white38),
            ),
          ).animate().fadeIn(delay: 800.ms),
        ]),
      ),
    );
  }
}
