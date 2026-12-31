import 'package:go_router/go_router.dart';
import '../../presentation/home/home_shells_v2.dart';
import '../../presentation/home/chat_shell.dart';
import '../../presentation/auth/auth_screen.dart';
import '../../presentation/settings/settings_screen.dart';

final GoRouter appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(path: '/', builder: (context, state) => const SplashScreen()),
    GoRoute(path: '/auth', builder: (context, state) => AuthScreen(initialMode: state.uri.queryParameters['mode'] ?? 'login')),
    GoRoute(path: '/login', builder: (context, state) => const AuthScreen()),
    GoRoute(path: '/register', builder: (context, state) => const AuthScreen(initialMode: 'signup')),
    GoRoute(path: '/chat', builder: (context, state) => const ChatShell(email: '')),
    GoRoute(path: '/settings', builder: (context, state) => const SettingsScreen()),
    GoRoute(path: '/settings/account', builder: (context, state) => const AccountSettingsScreen()),
    GoRoute(path: '/settings/data', builder: (context, state) => const SettingsDetailScreen(title: 'Contrôles des données', description: 'La gestion et l’export de vos données seront disponibles ici.')),
    GoRoute(path: '/settings/customize', builder: (context, state) => const SettingsDetailScreen(title: 'Personnalisation', description: 'Les options de personnalisation seront disponibles ici.')),
    GoRoute(path: '/settings/legal', builder: (context, state) => const SettingsDetailScreen(title: 'Contrat de service', description: 'Conditions générales d’utilisation d’ExaLab.')),
    GoRoute(path: '/settings/help', builder: (context, state) => const SettingsDetailScreen(title: 'Aide et commentaires', description: 'Besoin d’aide ? Contactez l’équipe ExaLab.')),
  ],
);