// ============================================================
// presentation/home/chat_shell.dart
// Responsive pure chat experience for math students
// Web  → permanent sidebar history
// Mobile → drawer history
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
    // Force rebuild of ChatScreen with empty state
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 900;

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: AppColors.cream,
      // Mobile drawer
      drawer: isWide ? null : _HistoryDrawer(
        onNewChat: _startNewChat,
        onLogout: _logout,
        email: widget.email,
        student: widget.studentProfile,
        teacher: widget.teacherProfile,
      ),
      body: Row(
        children: [
          // ── Web sidebar ──────────────────────────────────
          if (isWide)
            _HistorySidebar(
              onNewChat: _startNewChat,
              onLogout: _logout,
              email: widget.email,
              student: widget.studentProfile,
              teacher: widget.teacherProfile,
            ),

          // ── Main chat area ───────────────────────────────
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

// ─── SIDEBAR (Web) ───────────────────────────────────────────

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
      width: 280,
      decoration: const BoxDecoration(
        color: AppColors.white,
        border: Border(right: BorderSide(color: AppColors.divider)),
      ),
      child: Column(
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
            child: Row(
              children: [
                Container(
                  width: 36, height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.auto_awesome, color: Colors.white, size: 18),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'ExaLab',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // New chat button
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: onNewChat,
                icon: const Icon(Icons.add_rounded, size: 20),
                label: const Text('Nouvelle conversation'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ),

          const Divider(height: 1),

          // History list (placeholder for now – RAG later)
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Text(
                    'Conversations',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                _HistoryItem(
                  title: 'Conversation actuelle',
                  subtitle: 'En cours',
                  isActive: true,
                  onTap: () {},
                ),
                // Future: load real sessions from chatSessionsProvider
              ],
            ),
          ),

          // User footer
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: AppColors.primarySurface,
                  child: Text(
                    name.isNotEmpty ? name[0].toUpperCase() : 'U',
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        email,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.logout_rounded, size: 20),
                  tooltip: 'Déconnexion',
                  onPressed: onLogout,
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
      backgroundColor: AppColors.white,
      child: SafeArea(
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  Container(
                    width: 40, height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.auto_awesome, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'ExaLab',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    onNewChat();
                  },
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Nouvelle conversation'),
                ),
              ),
            ),

            const Divider(),

            Expanded(
              child: ListView(
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: Text(
                      'Conversations',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  _HistoryItem(
                    title: 'Conversation actuelle',
                    subtitle: 'En cours',
                    isActive: true,
                    onTap: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            const Divider(),
            ListTile(
              leading: CircleAvatar(
                backgroundColor: AppColors.primarySurface,
                child: Text(
                  name.isNotEmpty ? name[0].toUpperCase() : 'U',
                  style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700),
                ),
              ),
              title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(email, style: const TextStyle(fontSize: 12)),
              trailing: IconButton(
                icon: const Icon(Icons.logout_rounded),
                onPressed: onLogout,
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

// ─── History item ────────────────────────────────────────────

class _HistoryItem extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool isActive;
  final VoidCallback onTap;

  const _HistoryItem({
    required this.title,
    required this.subtitle,
    this.isActive = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      selected: isActive,
      selectedTileColor: AppColors.primarySurface.withOpacity(0.5),
      leading: Icon(
        Icons.chat_bubble_outline_rounded,
        color: isActive ? AppColors.primary : AppColors.grey400,
        size: 22,
      ),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
          fontSize: 14,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
    );
  }
}
