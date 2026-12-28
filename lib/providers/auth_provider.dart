// ============================================================
// providers/auth_provider.dart
// ============================================================
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/models/models.dart';
import '../data/services/supabase_service.dart';

final supabaseServiceProvider = Provider<SupabaseService>((ref) => SupabaseService());

// Auth state
final authStateProvider = StreamProvider<AuthState>((ref) {
  return ref.read(supabaseServiceProvider).authStateChanges;
});

final currentUserProvider = Provider<User?>((ref) {
  final authState = ref.watch(authStateProvider).asData?.value;
  return authState?.session?.user ?? ref.read(supabaseServiceProvider).currentUser;
});

// Profile state
class ProfileNotifier extends StateNotifier<AsyncValue<Map<String, dynamic>?>> {
  final SupabaseService _service;
  final String userId;

  ProfileNotifier(this._service, this.userId) : super(const AsyncValue.loading()) {
    _load();
  }

  Future<void> _load() async {
    try {
      final profile = await _service.getProfile(userId);
      state = AsyncValue.data(profile);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> refresh() => _load();
}

final profileProvider = StateNotifierProvider.family<ProfileNotifier, AsyncValue<Map<String, dynamic>?>, String>(
  (ref, userId) => ProfileNotifier(ref.read(supabaseServiceProvider), userId),
);

final studentProfileProvider = FutureProvider.family<StudentProfile?, String>((ref, userId) async {
  return ref.read(supabaseServiceProvider).getStudentProfile(userId);
});

final teacherProfileProvider = FutureProvider.family<TeacherProfile?, String>((ref, userId) async {
  return ref.read(supabaseServiceProvider).getTeacherProfile(userId);
});
