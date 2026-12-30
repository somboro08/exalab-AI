// ============================================================
// presentation/notifications/notifications_screen.dart
// ============================================================
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:timeago/timeago.dart' as timeago;
import '../../core/constants/app_colors.dart';
import '../../data/services/supabase_service.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _service = SupabaseService();
  List<Map<String, dynamic>> _notifs = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final userId = _service.currentUser?.id;
      if (userId == null) return;

      final notifs = await SupabaseService.client
          .from('notifications')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(50);

      setState(() {
        _notifs = List<Map<String, dynamic>>.from(notifs);
        _loading = false;
      });

      await SupabaseService.client
          .from('notifications')
          .update({'read': true})
          .eq('user_id', userId)
          .eq('read', false);
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        title: Text('Notifications',
            style: Theme.of(context).textTheme.headlineMedium),
        actions: [
          if (_notifs.isNotEmpty)
            TextButton(
              onPressed: () async {
                await SupabaseService.client
                    .from('notifications')
                    .delete()
                    .eq('user_id', _service.currentUser?.id ?? '');
                setState(() => _notifs = []);
              },
              child: const Text('Tout effacer',
                  style: TextStyle(color: AppColors.error)),
            ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary))
          : _notifs.isEmpty
              ? Center(
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            color: AppColors.grey100,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: const Icon(Icons.notifications_none_rounded,
                              size: 36, color: AppColors.grey400),
                        ),
                        const SizedBox(height: 16),
                        Text('Aucune notification',
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(
                                  color: AppColors.textSecondary,
                                )),
                      ]),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: _notifs.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (ctx, i) {
                    final n = _notifs[i];
                    final isUnread = !(n['read'] ?? true);
                    final createdAt = DateTime.parse(n['created_at']);

                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isUnread
                            ? AppColors.primarySurface
                            : AppColors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isUnread
                              ? AppColors.primaryLighter
                              : AppColors.divider,
                        ),
                      ),
                      child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: _getIconBg(n['type']),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(_getIcon(n['type']),
                                  color: _getIconColor(n['type']), size: 18),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  Text(n['title'] ?? '',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14,
                                      )),
                                  const SizedBox(height: 3),
                                  Text(n['body'] ?? '',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: AppColors.textSecondary,
                                        height: 1.4,
                                      )),
                                  const SizedBox(height: 6),
                                  Text(
                                      timeago.format(createdAt, locale: 'fr'),
                                      style: const TextStyle(
                                          fontSize: 11,
                                          color: AppColors.grey400)),
                                ])),
                            if (isUnread)
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: AppColors.primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                          ]),
                    )
                        .animate(delay: Duration(milliseconds: i * 50))
                        .fadeIn()
                        .slideX(begin: -0.05);
                  },
                ),
    );
  }

  IconData _getIcon(String? type) {
    switch (type) {
      case 'new_epreuve':
        return Icons.description_rounded;
      case 'chat':
        return Icons.chat_bubble_rounded;
      default:
        return Icons.info_rounded;
    }
  }

  Color _getIconBg(String? type) {
    switch (type) {
      case 'new_epreuve':
        return AppColors.primarySurface;
      case 'chat':
        return const Color(0xFFE3F2FD);
      default:
        return AppColors.grey100;
    }
  }

  Color _getIconColor(String? type) {
    switch (type) {
      case 'new_epreuve':
        return AppColors.primary;
      case 'chat':
        return const Color(0xFF1565C0);
      default:
        return AppColors.grey500;
    }
  }
}
