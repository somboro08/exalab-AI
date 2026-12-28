// ============================================================
// presentation/home/chat_shell.dart
// Responsive pure chat – Grok-inspired sidebar + drawer
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants/app_colors.dart';
import '../../data/models/models.dart';
import '../../data/services/supabase_service.dart';
import '../../providers/chat_provider.dart';
import '../chat/chat_screen.dart';

class ChatShell extends ConsumerStatefulWidget {
  final StudentProfile? studentProfile;
  final TeacherProfile? teacherProfile;
  final String email;

  const ChatShell({
    super.key,
    this.studentProfile,
    this.teacherProfile,
    required this.email,
  });

  @override
  ConsumerState<ChatShell> createState() => _ChatShellState();
}

class _ChatShellState extends ConsumerState<ChatShell> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  Future<void> _logout() async {
    await SupabaseService().signOut();
    if (mounted) context.go('/auth');
  }

  void _startNewChat() {
    ref.read(chatMessagesProvider.notifier).clearSession();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 900;

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: const Color(0xFFF7F7F8),
      drawer: isWide
          ? null
          : _HistoryDrawer(
              onNewChat: _startNewChat,
              onLogout: _logout,
              email: widget.email,
              student: widget.studentProfile,
              teacher: widget.teacherProfile,
            ),
      body: Row(
        children: [
          if (isWide)
            _HistorySidebar(
              onNewChat: _startNewChat,
              onLogout: _logout,
              email: widget.email,
              student: widget.studentProfile,
              teacher: widget.teacherProfile,
            ),
          Expanded(
            child: ChatScreen(
              studentProfile: widget.studentProfile,
              teacherProfile: widget.teacherProfile,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── SIDEBAR (Web) – Grok style ──────────────────────────────

class _HistorySidebar extends StatelessWidget {
  final VoidCallback onNewChat;
  final VoidCallback onLogout;
  final String email;
  final StudentProfile? student;
  final TeacherProfile? teacher;

  const _HistorySidebar({
    required this.onNewChat,
    required this.onLogout,
    required this.email,
    this.student,
    this.teacher,
  });

  @override
  Widget build(BuildContext context) {
    final name = student?.prenom ?? teacher?.prenom ?? 'Utilisateur';

    return Container(
      width: 260,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(right: BorderSide(color: Color(0xFFEEEEEE))),
      ),
      child: Column(
        children: [
          // Search / header
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 8),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5F5F5),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.search, size: 18, color: Color(0xFF888888)),
                        SizedBox(width: 8),
                        Text(
                          'Rechercher…',
                          style: TextStyle(
                              color: Color(0xFF888888), fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // New chat
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                onPressed: onNewChat,
                icon: const Icon(Icons.edit_square, size: 18),
                label: const Text('Nouvelle conversation'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.textPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  alignment: Alignment.centerLeft,
                ),
              ),
            ),
          ),

          const Divider(height: 1, color: Color(0xFFEEEEEE)),

          // History
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 6),
                  child: Text(
                    'Conversations',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF888888),
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                _HistoryItem(
                  title: 'Conversation actuelle',
                  isActive: true,
                  onTap: () {},
                ),
                // Future RAG sessions will appear here
              ],
            ),
          ),

          // User
          const Divider(height: 1, color: Color(0xFFEEEEEE)),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: AppColors.primarySurface,
                  child: Text(
                    name.isNotEmpty ? name[0].toUpperCase() : 'U',
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.logout_rounded, size: 18),
                  tooltip: 'Déconnexion',
                  onPressed: onLogout,
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── DRAWER (Mobile) ─────────────────────────────────────────

class _HistoryDrawer extends StatelessWidget {
  final VoidCallback onNewChat;
  final VoidCallback onLogout;
  final String email;
  final StudentProfile? student;
  final TeacherProfile? teacher;

  const _HistoryDrawer({
    required this.onNewChat,
    required this.onLogout,
    required this.email,
    this.student,
    this.teacher,
  });

  @override
  Widget build(BuildContext context) {
    final name = student?.prenom ?? teacher?.prenom ?? 'Utilisateur';

    return Drawer(
      backgroundColor: Colors.white,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.auto_awesome,
                        color: Colors.white, size: 18),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'ExaLab',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    onNewChat();
                  },
                  icon: const Icon(Icons.edit_square, size: 18),
                  label: const Text('Nouvelle conversation'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.textPrimary,
                    alignment: Alignment.centerLeft,
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Text(
                      'Conversations',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF888888),
                      ),
                    ),
                  ),
                  _HistoryItem(
                    title: 'Conversation actuelle',
                    isActive: true,
                    onTap: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: CircleAvatar(
                radius: 16,
                backgroundColor: AppColors.primarySurface,
                child: Text(
                  name.isNotEmpty ? name[0].toUpperCase() : 'U',
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
              title: Text(name,
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 14)),
              trailing: IconButton(
                icon: const Icon(Icons.logout_rounded, size: 18),
                onPressed: onLogout,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── History item ────────────────────────────────────────────

class _HistoryItem extends StatelessWidget {
  final String title;
  final bool isActive;
  final VoidCallback onTap;

  const _HistoryItem({
    required this.title,
    this.isActive = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Material(
        color: isActive ? const Color(0xFFF0F0F0) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Text(
              title,
              style: TextStyle(
                fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                fontSize: 14,
                color: AppColors.textPrimary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
  }
}
