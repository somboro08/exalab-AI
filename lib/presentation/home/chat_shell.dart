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
  final Widget? child;
  const ChatShell({super.key, this.email = '', this.child});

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
    final user = ref.read(currentUserProvider);
    final notifier = ref.read(chatMessagesProvider.notifier);
    notifier.clearSession();
    // Insert a local sidebar row synchronously; server persistence continues in background.
    if (user != null) {
      notifier.ensureSession(user.id);
    }
    setState(() => _chatEpoch++);
    _scaffoldKey.currentState?.closeDrawer();
  }

  Future<void> _openChat(String sessionId) async {
    // Reflect the selection immediately and close the mobile drawer before loading.
    ref.read(activeSessionIdProvider.notifier).state = sessionId;
    _scaffoldKey.currentState?.closeDrawer();

    try {
      await ref.read(chatMessagesProvider.notifier).loadSession(sessionId);
      if (!mounted) return;
      setState(() => _chatEpoch++);
    } catch (error, stack) {
      debugPrint('CHAT: unable to open session $sessionId: $error');
      debugPrintStack(stackTrace: stack);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Impossible de charger ce clavardage. Réessaie.')),
      );
    }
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
  }) {
    final user = ref.watch(currentUserProvider);
    final remoteSessions = user == null ? <Map<String, dynamic>>[] : (ref.watch(chatSessionsProvider(user.id)).asData?.value ?? <Map<String, dynamic>>[]);
    final localSessions = user == null ? <Map<String, dynamic>>[] : ref.watch(chatSessionsCacheProvider(user.id));
    final sessionMap = <String, Map<String, dynamic>>{};
    for (final session in [...remoteSessions, ...localSessions]) { sessionMap[session['id'].toString()] = session; }
    final sessions = sessionMap.values.toList()..sort((a, b) => (b['created_at'] ?? '').toString().compareTo((a['created_at'] ?? '').toString()));
    return SafeArea(
    child: Container(
      width: drawer ? 288 : (compact ? 72 : _sidebarWidth),
      height: double.infinity,
      color: Theme.of(context).colorScheme.surface,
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
                      if (drawer)
                        IconButton(
                          tooltip: 'Fermer le menu',
                          onPressed: () => _scaffoldKey.currentState?.closeDrawer(),
                          icon: const Icon(Icons.menu_open_rounded, size: 22),
                        )
                      else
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
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _newChat,
                      icon: const Icon(Icons.add_rounded, size: 19),
                      label: const Text('Nouveau clavardage', maxLines: 1, overflow: TextOverflow.ellipsis),
                      style: TextButton.styleFrom(
                        alignment: Alignment.centerLeft,
                        foregroundColor: AppColors.primary,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                        minimumSize: const Size(0, 42),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: 'Rechercher', prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      isDense: true, filled: true, fillColor: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.72),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                      contentPadding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 18),
                  child: Text('VOS CLAVARDAGES', style: TextStyle(fontSize: 11, letterSpacing: 1.1, fontWeight: FontWeight.w700, color: Color(0xFF929292))),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: sessions.isEmpty
                      ? const Center(child: Padding(padding: EdgeInsets.all(20), child: Text('Vos conversations apparaîtront ici.', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF999999), fontSize: 13))))
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          itemCount: sessions.length,
                          itemBuilder: (context, index) {
                            final session = sessions[index];
                            final id = session['id'].toString();
                            final title = (session['title'] ?? 'Nouveau clavardage').toString();
                            final active = ref.watch(activeSessionIdProvider) == id;
                            return ListTile(
                              dense: true, visualDensity: const VisualDensity(vertical: -1),
                              selected: active, selectedTileColor: const Color(0xFFF0F3FF),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              leading: const Icon(Icons.chat_bubble_outline_rounded, size: 18, color: Color(0xFF777777)),
                              title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, fontWeight: active ? FontWeight.w600 : FontWeight.w400, color: const Color(0xFF292929))),
                              onTap: () => _openChat(id),
                            );
                          },
                        ),
                ),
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
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.settings_outlined, size: 20),
                  title: const Text('Paramètres', style: TextStyle(fontSize: 13.5)),
                  onTap: () { _scaffoldKey.currentState?.closeDrawer(); context.push('/settings'); },
                ),
                const Divider(height: 1, color: Color(0xFFEEEEEE)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                  child: Row(children: [
                    CircleAvatar(radius: 19, backgroundColor: AppColors.primarySurface, child: Text(user?.email?.isNotEmpty == true ? user!.email![0].toUpperCase() : 'E', style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700))),
                    const SizedBox(width: 10),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(user?.userMetadata?['full_name']?.toString() ?? user?.email?.split('@').first ?? 'Invité', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      Text(user?.email ?? 'Connectez-vous à ExaLab', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Color(0xFF888888))),
                    ])),
                    IconButton(tooltip: 'Profil', onPressed: authenticated ? () => context.go('/profile') : () => context.go('/auth'), icon: const Icon(Icons.more_horiz_rounded)),
                  ]),
                ),
              ],
            ),
    ),
  );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1024;
    final authenticated = ref.watch(currentUserProvider) != null;
    final compact = wide && _sidebarCollapsed;
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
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
                  child: Container(width: 1, height: double.infinity, color: Theme.of(context).dividerColor),
                ),
              ),
            ),
          ),
        ],
        Expanded(
          child: wide && widget.child != null
              ? Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1000),
                    child: widget.child!,
                  ),
                )
              : widget.child ?? ChatScreen(
                  key: ValueKey(_chatEpoch),
                  onNewChat: _newChat,
                  onOpenMenu: wide ? null : () => _scaffoldKey.currentState?.openDrawer(),
                ),
        ),
      ]),
    );
  }
}
