import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants/app_colors.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 1250), () {
      if (mounted) context.go('/chat');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFB),
      body: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 94, height: 94,
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(27), border: Border.all(color: const Color(0xFFEDEEF0))),
            child: Image.asset('assets/icons/logo.png', fit: BoxFit.contain),
          )
            .animate(onPlay: (controller) => controller.repeat(reverse: true))
            .scale(begin: const Offset(0.94, 0.94), end: const Offset(1.04, 1.04), duration: 900.ms, curve: Curves.easeInOut)
            .fade(begin: 0.82, end: 1, duration: 900.ms),
          const SizedBox(height: 20),
          const Text('ExaLab', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: Color(0xFF202124))),
          const SizedBox(height: 7),
          const Text('Ton agent IA de mathématiques', style: TextStyle(fontSize: 13, color: Color(0xFF777777))),
          const SizedBox(height: 28),
          const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation(AppColors.primary))),
        ]),
      ),
    );
  }
}
