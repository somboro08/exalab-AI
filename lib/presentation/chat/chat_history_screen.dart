// ============================================================
// presentation/chat/chat_history_screen.dart
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:timeago/timeago.dart' as timeago;
import '../../core/constants/app_colors.dart';
import '../../data/models/models.dart';
import '../../data/services/supabase_service.dart';

class ChatHistoryScreen extends StatefulWidget {
  final String userId;
  final void Function(String sessionId, String title) onSessionSelected;
  final VoidCallback onNewChat;

  const ChatHistoryScreen({
    super.key,
    required this.userId,
    required this.onSessionSelected,
    required this.onNewChat,
  });

  @override
  State<ChatHistoryScreen> createState() => _ChatHistoryScreenState();
}

class _ChatHistoryScreenState extends State<ChatHistoryScreen> {
  final _service = SupabaseService();
  List<Map<String, dynamic>> _sessions = [];
  Map<String, List<ChatMessage>> _previews = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadSessions();
  }

  Future<void> _loadSessions() async {
    setState(() => _loading = true);
    try {
      final sessions = await _service.getChatSessions(widget.userId);
      // Load last message for each session
      final previews = <String, List<ChatMessage>>{};
      for (final s in sessions.take(10)) {
        final msgs = await _service.getChatMessages(s['id']);
        if (msgs.isNotEmpty) previews[s['id']] = msgs;
      }
      setState(() {
        _sessions = sessions;
        _previews = previews;
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        title: Text('Historique', style: theme.textTheme.headlineMedium),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadSessions,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: widget.onNewChat,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nouvelle conversation'),
        backgroundColor: AppColors.primary,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : _sessions.isEmpty
              ? _EmptyHistory(onNewChat: widget.onNewChat)
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                  itemCount: _sessions.length,
                  itemBuilder: (ctx, i) {
                    final session = _sessions[i];
                    final msgs = _previews[session['id']] ?? [];
                    final lastMsg = msgs.isNotEmpty ? msgs.last : null;
                    final createdAt = DateTime.parse(session['created_at']);

                    return _SessionCard(
                      title: session['title'] ?? 'Conversation',
                      lastMessage: lastMsg?.content,
                      messageCount: msgs.length,
                      createdAt: createdAt,
                      onTap: () => widget.onSessionSelected(session['id'], session['title']),
                      onDelete: () => _deleteSession(ctx, session['id']),
                    ).animate(delay: Duration(milliseconds: i * 50)).fadeIn().slideX(begin: -0.05);
                  },
                ),
    );
  }

  Future<void> _deleteSession(BuildContext ctx, String sessionId) async {
    final confirm = await showDialog<bool>(
      context: ctx,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Supprimer cette conversation ?'),
        content: const Text('Cette action est irréversible.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      setState(() => _sessions.removeWhere((s) => s['id'] == sessionId));
    }
  }
}

class _SessionCard extends StatelessWidget {
  final String title;
  final String? lastMessage;
  final int messageCount;
  final DateTime createdAt;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _SessionCard({
    required this.title,
    this.lastMessage,
    required this.messageCount,
    required this.createdAt,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.divider),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Icon
              Container(
                width: 42, height: 42,
                decoration: BoxDecoration(
                  color: AppColors.primarySurface,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(Icons.chat_bubble_outline_rounded,
                    color: AppColors.primary, size: 20),
              ),
              const SizedBox(width: 12),
              // Content
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text(title, style: theme.textTheme.titleMedium,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  Text(timeago.format(createdAt, locale: 'fr'),
                      style: theme.textTheme.bodySmall?.copyWith(color: AppColors.textSecondary)),
                ]),
                const SizedBox(height: 4),
                if (lastMessage != null)
                  Text(
                    lastMessage!.replaceAll(RegExp(r'\*\*|##|###|\n'), ' ').trim(),
                    style: theme.textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                const SizedBox(height: 6),
                Row(children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.grey100,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text('$messageCount messages',
                        style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                  ),
                ]),
              ])),
              const SizedBox(width: 8),
              IconButton(
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.grey400),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _EmptyHistory extends StatelessWidget {
  final VoidCallback onNewChat;
  const _EmptyHistory({required this.onNewChat});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Container(
          width: 80, height: 80,
          decoration: BoxDecoration(
            color: AppColors.primarySurface,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Icon(Icons.history_rounded, size: 40, color: AppColors.primaryMid),
        ),
        const SizedBox(height: 20),
        Text('Aucune conversation',
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              color: AppColors.textSecondary,
            )),
        const SizedBox(height: 8),
        const Text('Commence à discuter avec ton mentor IA !',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 14)),
        const SizedBox(height: 32),
        ElevatedButton.icon(
          onPressed: onNewChat,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Nouvelle conversation'),
        ),
      ]),
    );
  }
}
