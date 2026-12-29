// ============================================================
// providers/chat_provider.dart
// ============================================================
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../data/models/models.dart';
import '../data/services/supabase_service.dart';
import '../data/services/gemini_service.dart';
import 'auth_provider.dart';

final geminiServiceProvider = Provider<GeminiService>((ref) => GeminiService());
const _uuid = Uuid();

// Active session
final activeSessionIdProvider = StateProvider<String?>((ref) => null);

// Chat sessions list
final chatSessionsProvider = FutureProvider.family<List<Map<String, dynamic>>, String>((ref, userId) async {
  return ref.read(supabaseServiceProvider).getChatSessions(userId);
});

// Messages for active session
final chatMessagesProvider = StateNotifierProvider<ChatMessagesNotifier, List<ChatMessage>>((ref) {
  return ChatMessagesNotifier(
    ref.read(supabaseServiceProvider),
    ref.read(geminiServiceProvider),
  );
});

class ChatMessagesNotifier extends StateNotifier<List<ChatMessage>> {
  final SupabaseService _supabase;
  final GeminiService _gemini;
  String? _sessionId;
  bool _isLoading = false;

  ChatMessagesNotifier(this._supabase, this._gemini) : super([]);

  bool get isLoading => _isLoading;

  Future<void> loadSession(String sessionId) async {
    if (_supabase.currentUser == null) return;
    _sessionId = sessionId;
    final messages = await _supabase.getChatMessages(sessionId);
    state = messages;
  }

  Future<String> createSession(String userId, String firstMessage) async {
    final title = firstMessage.length > 40
        ? '${firstMessage.substring(0, 37)}...'
        : firstMessage;
    final id = _supabase.currentUser == null ? _uuid.v4() : await _supabase.createChatSession(userId, title);
    _sessionId = id;
    state = [];
    return id;
  }

  Future<void> sendMessage({
    required String userId,
    required String text,
    StudentProfile? student,
    TeacherProfile? teacher,
    List<File>? files,
    List<Uint8List>? images,
  }) async {
    final canPersist = _supabase.currentUser != null;
    if (_sessionId == null) {
      _sessionId = canPersist
          ? await _supabase.createChatSession(userId,
              text.length > 40 ? '${text.substring(0, 37)}...' : text)
          : _uuid.v4();
    }

    // Add user message
    final userMsg = ChatMessage(
      id: _uuid.v4(),
      sessionId: _sessionId!,
      role: MessageRole.user,
      content: text,
      attachments: files?.map((f) => f.path.split('/').last).toList() ?? [],
      createdAt: DateTime.now(),
    );
    state = [...state, userMsg];
    if (canPersist) await _supabase.saveChatMessage(userMsg);

    // Add loading placeholder
    final loadingId = _uuid.v4();
    state = [...state, ChatMessage(
      id: loadingId, sessionId: _sessionId!,
      role: MessageRole.assistant, content: '',
      createdAt: DateTime.now(), isLoading: true,
    )];

    _isLoading = true;
    debugPrint('CHAT: Sending message to Gemini. Session: $_sessionId');

    try {
      String fullResponse = '';
      final historyForContext = state
          .where((m) => !m.isLoading && m.id != loadingId && m.id != userMsg.id)
          .toList();

      debugPrint('CHAT: History context size: ${historyForContext.length}');

      final stream = _gemini.sendMessageStream(
        userMessage: text,
        history: historyForContext,
        student: student,
        teacher: teacher,
        attachedFiles: files,
      );

      await for (final chunk in stream) {
        fullResponse += chunk;
        if (mounted) {
          state = [
            ...state.where((m) => m.id != loadingId),
            ChatMessage(
              id: loadingId, sessionId: _sessionId!,
              role: MessageRole.assistant, content: fullResponse,
              createdAt: DateTime.now(),
            ),
          ];
        }
      }
      
      debugPrint('CHAT: Response received (length: ${fullResponse.length})');

      if (fullResponse.isEmpty) {
         debugPrint('CHAT WARNING: Gemini returned an empty response');
         fullResponse = 'Désolé, je n\'ai pas pu générer de réponse. Réessaie avec une autre question.';
      }

      // Persist assistant message
      if (mounted) {
        final assistantMsg = state.firstWhere((m) => m.id == loadingId);
        if (canPersist) await _supabase.saveChatMessage(assistantMsg);
        debugPrint('CHAT: Assistant message persisted to Supabase');
      }
    } catch (e, stack) {
      debugPrint('CHAT CRITICAL ERROR: $e');
      debugPrint('STACKTRACE: $stack');
      
      if (mounted) {
        String errorMsg = '❌ Erreur de connexion au mentor IA.';
        if (e.toString().contains('SocketException')) {
          errorMsg = '❌ Problème de connexion internet. Vérifie ton réseau.';
        }

        state = [
          ...state.where((m) => m.id != loadingId),
          ChatMessage(
            id: loadingId, sessionId: _sessionId!,
            role: MessageRole.assistant,
            content: errorMsg,
            createdAt: DateTime.now(),
          ),
        ];
      }
    } finally {
      _isLoading = false;
    }
  }

  void clearSession() {
    _sessionId = null;
    state = [];
  }

  void addMessage(ChatMessage message) {
    state = [...state, message];
  }
}

final chatIsLoadingProvider = Provider<bool>((ref) {
  return ref.watch(chatMessagesProvider.notifier).isLoading;
});
