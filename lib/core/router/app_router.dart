import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart';
import '../../presentation/home/home_shells_v2.dart';
import '../../presentation/home/chat_shell.dart';

final GoRouter appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const SplashScreen(),
    ),
    GoRoute(
      path: '/chat',
      builder: (context, state) => const ChatShell(email: ''),
    ),
  ],
);
