import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
  double _sidebarWidth = 260;
  bool _sidebarCollapsed = false;

  @override
  void initState() {
    super.initState();
    _restoreSidebarPreferences();
  }

  Future<void> _restoreSidebarPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _sidebarWidth = (prefs.getDouble('exalab.sidebar.width') ?? 260).clamp(220, 420);
      _sidebarCollapsed = prefs.getBool('exalab.sidebar.collapsed') ?? false;
    });
  }

  Future<void> _saveSidebarPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('exalab.sidebar.width', _sidebarWidth);
    await prefs.setBool('exalab.sidebar.collapsed', _sidebarCollapsed);
  }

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
      if (!compact) ...[
        const SizedBox(width: 10),
        const Text('ExaLab', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Color(0xFF202124))),
      ],
    ],
  );

  Widget _sidebar({
    bool drawer = false,
    bool authenticated = false,
    bool compact = false,
  }) => SafeArea(
    child: Container(
      width: drawer ? 288 : (compact ? 72 : _sidebarWidth),
      height: double.infinity,
      color: Colors.white,
      child: compact
          ? Column(
              children: [
                const SizedBox(height: 18),
                _brand(compact: true),
                const SizedBox(height: 22),
                IconButton(
                  tooltip: 'Nouveau clavardage',
                  onPressed: _newChat,
                  icon: const Icon(Icons.add_comment_outlined, color: AppColors.primary),
                ),
                const Spacer(),
                IconButton(
                  tooltip: authenticated ? 'Compte connecté' : 'Se connecter',
                  onPressed: authenticated ? null : () => context.go('/auth'),
                  icon: Icon(Icons.person_outline_rounded, color: authenticated ? AppColors.primary : const Color(0xFF777777)),
                ),
                const SizedBox(height: 8),
                IconButton(
                  tooltip: 'Développer la barre latérale',
                  onPressed: () {
                    setState(() => _sidebarCollapsed = false);
                    _saveSidebarPreferences();
                  },
                  icon: const Icon(Icons.keyboard_double_arrow_right_rounded),
                ),
                const SizedBox(height: 12),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 20, 10, 18),
                  child: Row(
                    children: [
                      Expanded(child: _brand()),
                      if (!drawer)
                        IconButton(
                          tooltip: 'Réduire la barre latérale',
                          onPressed: () {
                            setState(() => _sidebarCollapsed = true);
                            _saveSidebarPreferences();
                          },
                          icon: const Icon(Icons.keyboard_double_arrow_left_rounded, size: 20),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _newChat,
                      icon: const Icon(Icons.add_rounded, size: 19),
                      label: const Text('Nouveau clavardage'),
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
    final compact = wide && _sidebarCollapsed;
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: const Color(0xFFF7F7F8),
      drawer: wide ? null : Drawer(child: _sidebar(drawer: true, authenticated: authenticated)),
      body: Row(children: [
        if (wide) ...[
          _sidebar(authenticated: authenticated, compact: compact),
          MouseRegion(
            cursor: SystemMouseCursors.resizeColumn,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragUpdate: (details) {
                if (_sidebarCollapsed) return;
                setState(() => _sidebarWidth = (_sidebarWidth + details.delta.dx).clamp(220, 420));
              },
              onHorizontalDragEnd: (_) => _saveSidebarPreferences(),
              child: SizedBox(
                width: 7,
                child: Center(
                  child: Container(width: 1, height: double.infinity, color: const Color(0xFFEAEAEA)),
                ),
              ),
            ),
          ),
        ],
        Expanded(
          child: ChatScreen(
            key: ValueKey(_chatEpoch),
            onNewChat: _newChat,
            onOpenMenu: wide ? null : () => _scaffoldKey.currentState?.openDrawer(),
          ),
        ),
      ]),
    );
  }
}
