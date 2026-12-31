import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../presentation/home/home_shells_v2.dart';
import '../../presentation/home/chat_shell.dart';
import '../../presentation/auth/auth_screen.dart';
import '../../presentation/profile/profile_screen.dart';
import '../../presentation/settings/settings_screen.dart';
import '../../presentation/chat/chat_screen.dart';

final GoRouter appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(path: '/', builder: (context, state) => const SplashScreen()),
    GoRoute(path: '/auth', builder: (context, state) => AuthScreen(initialMode: state.uri.queryParameters['mode'] ?? 'login')),
    GoRoute(path: '/login', builder: (context, state) => const AuthScreen()),
    GoRoute(path: '/register', builder: (context, state) => const AuthScreen(initialMode: 'signup')),
    ShellRoute(
      builder: (context, state, child) => ChatShell(child: child),
      routes: [
        GoRoute(path: '/chat', builder: (context, state) => const ChatScreen()),
        GoRoute(path: '/profile', builder: (context, state) => ProfileScreen(
          email: Supabase.instance.client.auth.currentUser?.email ?? '',
          onLogout: () async { await Supabase.instance.client.auth.signOut(); if (context.mounted) context.go('/auth'); },
        )),
        GoRoute(path: '/settings', builder: (context, state) => const SettingsScreen()),
        GoRoute(path: '/settings/account', builder: (context, state) => const AccountSettingsScreen()),
        GoRoute(path: '/settings/data', builder: (context, state) => const DataControlsScreen()),
        GoRoute(path: '/settings/customize', builder: (context, state) => const CustomizeSettingsScreen()),
        GoRoute(path: '/settings/legal', builder: (context, state) => const SettingsDetailScreen(title: 'Contrat de service', description: 'En utilisant ExaLab, vous vous engagez à utiliser le service dans le respect des lois applicables. Les réponses de l’agent IA sont fournies à titre éducatif et peuvent contenir des erreurs. Vérifiez les résultats importants et ne partagez pas de données personnelles sensibles.')),
        GoRoute(path: '/settings/help', builder: (context, state) => const HelpSettingsScreen()),
      ],
    ),
  ],
);
