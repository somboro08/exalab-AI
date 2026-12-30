// ============================================================
// services/supabase_service.dart
// ============================================================
import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/models.dart';

class SupabaseService {
  static SupabaseClient get client => Supabase.instance.client;

  // ─── AUTH ───────────────────────────────────────────────
  Future<AuthResponse> signUp({required String email, required String password}) async {
    return client.auth.signUp(
      email: email.trim(),
      password: password,
      emailRedirectTo: authRedirectUrl,
    );
  }

  Future<AuthResponse> signIn({required String email, required String password}) async {
    return client.auth.signInWithPassword(email: email.trim(), password: password);
  }

  String get authRedirectUrl => Uri.base.resolve('/auth').toString();

  Future<void> sendPasswordReset(String email) async {
    await client.auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: authRedirectUrl,
    );
  }

  Future<void> resendSignupConfirmation(String email) async {
    await client.auth.resend(
      type: OtpType.signup,
      email: email.trim(),
      emailRedirectTo: authRedirectUrl,
    );
  }

  Future<void> updatePassword(String password) async {
    await client.auth.updateUser(UserAttributes(password: password));
  }

  Future<AuthResponse> signInWithGoogleIdToken(String idToken) async {
    return client.auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
    );
  }

  Future<void> signOut() async => await client.auth.signOut();

  User? get currentUser => client.auth.currentUser;

  Stream<AuthState> get authStateChanges => client.auth.onAuthStateChange;

  // ─── PROFILES ───────────────────────────────────────────
  Future<void> createProfile({
    required String userId,
    required String role,
  }) async {
    await client.from('profiles').upsert({
      'user_id': userId,
      'role': role,
      'onboarding_complete': false,
    });
  }

  Future<Map<String, dynamic>?> getProfile(String userId) async {
    final res = await client
        .from('profiles')
        .select()
        .eq('user_id', userId)
        .maybeSingle();
    return res;
  }

  Future<void> markOnboardingComplete(String userId) async {
    await client
        .from('profiles')
        .update({'onboarding_complete': true})
        .eq('user_id', userId);
  }

  // ─── STUDENT PROFILE ────────────────────────────────────
  Future<void> saveStudentProfile(StudentProfile profile) async {
    await client.from('student_profiles').upsert(profile.toMap());
  }

  Future<StudentProfile?> getStudentProfile(String userId) async {
    final res = await client
        .from('student_profiles')
        .select()
        .eq('user_id', userId)
        .maybeSingle();
    return res != null ? StudentProfile.fromMap(res) : null;
  }

  // ─── TEACHER PROFILE ────────────────────────────────────
  Future<void> saveTeacherProfile(TeacherProfile profile) async {
    await client.from('teacher_profiles').upsert(profile.toMap());
  }

  Future<TeacherProfile?> getTeacherProfile(String userId) async {
    final res = await client
        .from('teacher_profiles')
        .select()
        .eq('user_id', userId)
        .maybeSingle();
    return res != null ? TeacherProfile.fromMap(res) : null;
  }

  // ─── ÉPREUVES ───────────────────────────────────────────
  Future<List<EpreuveModel>> getEpreuves({
    String? departement,
    String? commune,
    String? ecole,
    String? anneeScolaire,
    int? semestre,
    int? numDevoir,
    String? matiere,
    String? niveau,
    String? classe,
  }) async {
    var query = client.from('epreuves').select();

    if (departement != null) query = query.eq('departement', departement);
    if (commune != null) query = query.eq('commune', commune);
    if (ecole != null) query = query.eq('ecole', ecole);
    if (anneeScolaire != null) query = query.eq('annee_scolaire', anneeScolaire);
    if (semestre != null) query = query.eq('semestre', semestre);
    if (numDevoir != null) query = query.eq('num_devoir', numDevoir);
    if (matiere != null) query = query.eq('matiere', matiere);
    if (niveau != null) query = query.eq('niveau', niveau);
    if (classe != null) query = query.eq('classe', classe);

    final List<dynamic> result = await query.order('created_at', ascending: false);
    return result.map((e) => EpreuveModel.fromMap(e)).toList();
  }

  Future<void> publishEpreuve(Map<String, dynamic> data) async {
    await client.from('epreuves').insert(data);
  }

  Future<void> updateEpreuve(String id, Map<String, dynamic> data) async {
    await client.from('epreuves').update(data).eq('id', id);
  }

  Future<void> deleteEpreuve(String id) async {
    await client.from('epreuves').delete().eq('id', id);
  }

  // ─── CHAT ───────────────────────────────────────────────
  Future<String> createChatSession(String userId, String title) async {
    final res = await client.from('chat_sessions').insert({
      'user_id': userId,
      'title': title,
    }).select().single();
    return res['id'];
  }

  Future<void> updateChatSessionTitle(String sessionId, String title) async {
    await client.from('chat_sessions').update({'title': title}).eq('id', sessionId);
  }

  Future<List<Map<String, dynamic>>> getChatSessions(String userId) async {
    return await client
        .from('chat_sessions')
        .select()
        .eq('user_id', userId)
        .order('created_at', ascending: false);
  }

  Future<void> saveChatMessage(ChatMessage message) async {
    await client.from('chat_messages').insert({
      'id': message.id,
      'session_id': message.sessionId,
      'role': message.role.name,
      'content': message.content,
      'attachments': message.attachments,
      'created_at': message.createdAt.toIso8601String(),
    });
  }

  Future<List<ChatMessage>> getChatMessages(String sessionId) async {
    final res = await client
        .from('chat_messages')
        .select()
        .eq('session_id', sessionId)
        .order('created_at', ascending: true);
    return res.map((e) => ChatMessage.fromMap(e)).toList();
  }

  // ─── LATEX DRAFTS ───────────────────────────────────────
  Future<void> saveLatexDraft(LatexDraft draft) async {
    await client.from('latex_drafts').upsert({
      'id': draft.id,
      'user_id': draft.userId,
      'title': draft.title,
      'content': draft.content,
      'last_saved': DateTime.now().toIso8601String(),
    });
  }

  Future<List<LatexDraft>> getLatexDrafts(String userId) async {
    final res = await client
        .from('latex_drafts')
        .select()
        .eq('user_id', userId)
        .order('last_saved', ascending: false);
    return res.map((e) => LatexDraft.fromMap(e)).toList();
  }

  Future<void> deleteLatexDraft(String id) async {
    await client.from('latex_drafts').delete().eq('id', id);
  }

  // ─── STORAGE ────────────────────────────────────────────
  Future<String> uploadFile({
    required String bucket,
    required String path,
    required List<int> bytes,
    required String contentType,
  }) async {
    await client.storage.from(bucket).uploadBinary(
      path,
      Uint8List.fromList(bytes),
      fileOptions: FileOptions(contentType: contentType, upsert: true),
    );
    return client.storage.from(bucket).getPublicUrl(path);
  }
}
