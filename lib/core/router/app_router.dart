import 'package:go_router/go_router.dart';
import '../../presentation/home/home_shells_v2.dart';
import '../../presentation/home/chat_shell.dart';
import '../../presentation/auth/auth_screen.dart';

final GoRouter appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const SplashScreen(),
    ),
    GoRoute(
      path: '/auth',
      builder: (context, state) => AuthScreen(initialMode: state.uri.queryParameters['mode'] ?? 'login'),
    ),
    GoRoute(
      path: '/login',
      builder: (context, state) => const AuthScreen(),
    ),
    GoRoute(
      path: '/register',
      builder: (context, state) => const AuthScreen(initialMode: 'signup'),
    ),
    GoRoute(
      path: '/chat',
      builder: (context, state) => const ChatShell(email: ''),
    ),
  ],
);
