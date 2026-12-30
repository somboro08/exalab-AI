import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants/app_colors.dart';
import '../../providers/chat_provider.dart';
import '../../providers/auth_provider.dart';
import '../chat/chat_screen.dart';

class ChatShell extends ConsumerStatefulWidget {
  final String email;
  const ChatShell({super.key, this.email = ''});

  @override
  ConsumerState<ChatShell> createState() => _ChatShellState();
}

class _ChatShellState extends ConsumerState<ChatShell> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  int _chatEpoch = 0;

  void _newChat() {
    ref.read(chatMessagesProvider.notifier).clearSession();
    setState(() => _chatEpoch++);
    _scaffoldKey.currentState?.closeDrawer();
  }

  Widget _brand({bool compact = false}) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.asset('assets/icons/logo.png', width: compact ? 32 : 38, height: compact ? 32 : 38, fit: BoxFit.contain),
      ),
      const SizedBox(width: 10),
      const Text('ExaLab', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Color(0xFF202124))),
    ],
  );

  Widget _sidebar({bool drawer = false, bool authenticated = false}) => SafeArea(
    child: Container(
      width: drawer ? 288 : 260,
      height: double.infinity,
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.fromLTRB(18, 20, 18, 18), child: _brand()),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _newChat,
                icon: const Icon(Icons.add_rounded, size: 19),
                label: const Text('Nouvel exercice'),
                style: FilledButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white, elevation: 0, padding: const EdgeInsets.symmetric(vertical: 13)),
              ),
            ),
          ),
          const SizedBox(height: 22),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 18),
            child: Text('EXALAB MATH', style: TextStyle(fontSize: 11, letterSpacing: 1.1, fontWeight: FontWeight.w700, color: Color(0xFF929292))),
          ),
          const SizedBox(height: 10),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 18),
            child: Text('Un agent IA dédié à la résolution claire et méthodique de tes exercices de mathématiques.', style: TextStyle(fontSize: 13, height: 1.5, color: Color(0xFF777777))),
          ),
          const Spacer(),
          if (!authenticated)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => context.go('/auth'),
                  icon: const Icon(Icons.person_outline_rounded, size: 18),
                  label: const Text('Se connecter / Créer un compte', maxLines: 2, textAlign: TextAlign.center),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    side: BorderSide(color: AppColors.primary.withOpacity(0.35)),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
                    minimumSize: const Size.fromHeight(48),
                  ),
                ),
              ),
            ),
          const Divider(height: 1, color: Color(0xFFEEEEEE)),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Row(children: [
              Icon(Icons.menu_book_outlined, size: 17, color: AppColors.primary),
              SizedBox(width: 9),
              Expanded(child: Text('Méthode, rigueur et démonstration', style: TextStyle(fontSize: 12, color: Color(0xFF777777)))),
            ]),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1024;
    final authenticated = ref.watch(currentUserProvider) != null;
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: const Color(0xFFF7F7F8),
      drawer: wide ? null : Drawer(child: _sidebar(drawer: true, authenticated: authenticated)),
      body: Row(children: [
        if (wide) _sidebar(authenticated: authenticated),
        Expanded(child: ChatScreen(key: ValueKey(_chatEpoch), onOpenMenu: wide ? null : () => _scaffoldKey.currentState?.openDrawer())),
      ]),
    );
  }
}
