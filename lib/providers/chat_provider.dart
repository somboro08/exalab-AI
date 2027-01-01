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

/// Optimistic local entries appear in the sidebar immediately, before Supabase responds.
final chatSessionsCacheProvider = StateProvider.family<List<Map<String, dynamic>>, String>((ref, userId) => []);

// Messages for active session
final chatMessagesProvider = StateNotifierProvider<ChatMessagesNotifier, List<ChatMessage>>((ref) {
  return ChatMessagesNotifier(
    ref,
    ref.read(supabaseServiceProvider),
    ref.read(geminiServiceProvider),
  );
});

class ChatMessagesNotifier extends StateNotifier<List<ChatMessage>> {
  final Ref _ref;
  final SupabaseService _supabase;
  final GeminiService _gemini;
  String? _sessionId;
  bool _isLoading = false;
  bool _sessionIsPersisted = false;
  Future<String>? _sessionCreation;
  int _sessionGeneration = 0;

  ChatMessagesNotifier(this._ref, this._supabase, this._gemini) : super([]);

  void _cacheSession(String userId, String id, String title, {bool replaceLocal = false, String? previousId}) {
    if (userId.isEmpty) return;
    final cache = _ref.read(chatSessionsCacheProvider(userId).notifier);
    final entries = [..._ref.read(chatSessionsCacheProvider(userId))];
    if (previousId != null) entries.removeWhere((item) => item['id'] == previousId);
    entries.removeWhere((item) => item['id'] == id);
    entries.insert(0, {'id': id, 'title': title, 'created_at': DateTime.now().toIso8601String()});
    cache.state = entries;
    _ref.invalidate(chatSessionsProvider(userId));
  }

  bool get isLoading => _isLoading;

  Future<void> loadSession(String sessionId) async {
    if (_supabase.currentUser == null) {
      throw StateError('Une session doit être connectée pour ouvrir un historique.');
    }

    // A later selection always wins, even if an earlier network request finishes last.
    final generation = ++_sessionGeneration;
    _sessionCreation = null;
    _sessionId = sessionId;
    _sessionIsPersisted = true;
    state = [];

    final messages = await _supabase.getChatMessages(sessionId);
    if (!mounted || generation != _sessionGeneration) return;
    state = messages;
  }

  /// Creates a session as soon as the composer receives focus.
  /// Reuses the current draft session to avoid duplicate rows.
  Future<String> ensureSession(String userId) async {
    if (_sessionCreation != null) return _sessionCreation!;
    if (_sessionId != null) return _sessionId!;

    final localId = _uuid.v4();
    _sessionId = localId;
    state = [];
    _cacheSession(userId, localId, 'Nouveau clavardage');
    final authenticatedUserId = _supabase.currentUser?.id;
    if (authenticatedUserId == null) {
      _sessionIsPersisted = false;
      return localId;
    }

    final generation = _sessionGeneration;
    final creation = _persistDraftSession(authenticatedUserId, localId, generation);
    _sessionCreation = creation;
    try {
      return await creation;
    } finally {
      if (identical(_sessionCreation, creation)) {
        _sessionCreation = null;
      }
    }
  }

  Future<String> _persistDraftSession(String userId, String localId, int generation) async {
    try {
      final persistedId = await _supabase.createChatSession(userId, 'Nouveau clavardage');
      if (generation == _sessionGeneration) {
        _sessionId = persistedId;
        _sessionIsPersisted = true;
        _cacheSession(userId, persistedId, 'Nouveau clavardage', previousId: localId);
      }
      return persistedId;
    } catch (e) {
      debugPrint('CHAT: draft session creation failed; keeping local session: $e');
      if (generation == _sessionGeneration) _sessionIsPersisted = false;
      return localId;
    }
  }

  Future<String> createSession(String userId, String firstMessage) async {
    final title = firstMessage.length > 40
        ? '${firstMessage.substring(0, 37)}...'
        : firstMessage;
    final authenticatedUserId = _supabase.currentUser?.id;
    var id = _uuid.v4();
    if (authenticatedUserId != null) {
      try {
        id = await _supabase.createChatSession(authenticatedUserId, title);
        _sessionIsPersisted = true;
      } catch (e) {
        debugPrint('CHAT: session creation failed; continuing locally: $e');
        _sessionIsPersisted = false;
      }
    } else {
      _sessionIsPersisted = false;
    }
    _sessionId = id;
    _cacheSession(authenticatedUserId ?? userId, id, title);
    state = [];
    return id;
  }

  Future<void> sendMessage({
    required String text,
    StudentProfile? student,
    TeacherProfile? teacher,
    List<File>? files,
    List<Uint8List>? images,
  }) async {
    if (_isLoading) return;
    if (_sessionCreation != null) {
      await _sessionCreation;
    }
    final authenticatedUserId = _supabase.currentUser?.id;
    final canPersist = authenticatedUserId != null;
    final isNewSession = _sessionId == null;
    final localSessionId = _sessionId ?? _uuid.v4();
    _sessionId = localSessionId;

    // Optimistic UI: render the user message before any network/database await.
    final userMsg = ChatMessage(
      id: _uuid.v4(),
      sessionId: localSessionId,
      role: MessageRole.user,
      content: text,
      attachments: files?.map((f) => f.path.split('/').last).toList() ?? [],
      createdAt: DateTime.now(),
    );
    final loadingId = _uuid.v4();
    state = [
      ...state,
      userMsg,
      ChatMessage(
        id: loadingId,
        sessionId: localSessionId,
        role: MessageRole.assistant,
        content: '',
        createdAt: DateTime.now(),
        isLoading: true,
      ),
    ];
    _isLoading = true;

    try {
      if (canPersist && (isNewSession || !_sessionIsPersisted)) {
        final title = text.length > 40 ? '${text.substring(0, 37)}...' : text;
        try {
          // Never trust a profile-provided or placeholder identifier for ownership.
          final persistedSessionId = await _supabase.createChatSession(authenticatedUserId!, title);
          _sessionId = persistedSessionId;
          _sessionIsPersisted = true;
          _cacheSession(authenticatedUserId!, persistedSessionId, _makeChatTitle(text), previousId: localSessionId);
          state = state.map((message) => message.sessionId == localSessionId
              ? ChatMessage(
                  id: message.id,
                  sessionId: persistedSessionId,
                  role: message.role,
                  content: message.content,
                  attachments: message.attachments,
                  createdAt: message.createdAt,
                  isLoading: message.isLoading,
                )
              : message).toList();
        } catch (e) {
          // Persistence must never block the actual AI request.
          debugPrint('CHAT: session persistence failed; continuing locally: $e');
          _sessionIsPersisted = false;
        }
      }

      final activeSession = _sessionId!;
      final persistedUserMessage = ChatMessage(
        id: userMsg.id,
        sessionId: activeSession,
        role: userMsg.role,
        content: userMsg.content,
        attachments: userMsg.attachments,
        createdAt: userMsg.createdAt,
      );
      if (canPersist) {
        try {
          await _supabase.saveChatMessage(persistedUserMessage);
        } catch (e) {
          debugPrint('CHAT: user message persistence failed (kept locally): $e');
        }
      }

      final historyForContext = state
          .where((m) => !m.isLoading && m.id != loadingId && m.id != userMsg.id)
          .toList();
      final stream = _gemini.sendMessageStream(
        userMessage: text,
        history: historyForContext,
        student: student,
        teacher: teacher,
        attachedFiles: files,
      );

      String fullResponse = '';
      await for (final chunk in stream) {
        fullResponse += chunk;
        if (mounted) {
          state = [
            ...state.where((m) => m.id != loadingId),
            ChatMessage(
              id: loadingId,
              sessionId: activeSession,
              role: MessageRole.assistant,
              content: fullResponse,
              createdAt: DateTime.now(),
              isLoading: true,
            ),
          ];
        }
      }

      if (fullResponse.trim().isNotEmpty && mounted) {
        state = [
          ...state.where((m) => m.id != loadingId),
          ChatMessage(
            id: loadingId,
            sessionId: activeSession,
            role: MessageRole.assistant,
            content: fullResponse,
            createdAt: DateTime.now(),
          ),
        ];
      }

      if (fullResponse.trim().isEmpty) {
        fullResponse = 'Je n’ai pas reçu de réponse exploitable. Réessaie avec une question reformulée.';
        if (mounted) {
          state = [
            ...state.where((m) => m.id != loadingId),
            ChatMessage(id: loadingId, sessionId: activeSession,
              role: MessageRole.assistant, content: fullResponse, createdAt: DateTime.now()),
          ];
        }
      }

      if (canPersist && mounted) {
        // Set a meaningful title only after the first successful assistant answer.
        if (historyForContext.isEmpty && _sessionIsPersisted) {
          final generatedTitle = _makeChatTitle(text);
          try {
            await _supabase.updateChatSessionTitle(activeSession, generatedTitle);
            _cacheSession(authenticatedUserId!, activeSession, generatedTitle);
          } catch (e) {
            debugPrint('CHAT: title update failed: $e');
          }
        }
        final assistantMessage = state.firstWhere((m) => m.id == loadingId);
        try {
          await _supabase.saveChatMessage(assistantMessage);
        } catch (e) {
          debugPrint('CHAT: assistant message persistence failed (kept locally): $e');
        }
      }
    } catch (e, stack) {
      debugPrint('CHAT ERROR: $e');
      debugPrint('CHAT STACK: $stack');
      if (mounted) {
        final message = _chatErrorMessage(e);
        state = [
          ...state.where((m) => m.id != loadingId),
          ChatMessage(
            id: loadingId,
            sessionId: _sessionId!,
            role: MessageRole.assistant,
            content: message,
            createdAt: DateTime.now(),
          ),
        ];
      }
    } finally {
      _isLoading = false;
    }
  }

  String _makeChatTitle(String firstMessage) {
    final normalized = firstMessage.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (normalized.isEmpty) return 'Nouvelle conversation';
    final words = normalized.split(' ');
    final title = words.take(8).join(' ');
    return title.length > 52 ? '${title.substring(0, 49)}…' : title;
  }

  String _chatErrorMessage(Object error) {
    final value = error.toString().toLowerCase();
    if (value.contains('429') || value.contains('quota') || value.contains('resource_exhausted')) {
      return 'Le quota de requêtes IA est momentanément atteint. Attends un peu puis réessaie.';
    }
    if (value.contains('402') || value.contains('insufficient_funds') || value.contains('insufficient balance')) {
      return 'Le crédit disponible est insuffisant pour cette requête. Recharge ton solde ou réessaie plus tard.';
    }
    if (value.contains('401') || value.contains('unauthorized') || value.contains('invalid api key')) {
      return 'Le service IA n’a pas accepté l’authentification. Réessaie plus tard ou contacte le support.';
    }
    if (value.contains('timeout') || value.contains('timed out')) {
      return 'Le service met trop de temps à répondre. Ta question est conservée ; réessaie dans un instant.';
    }
    if (value.contains('socketexception') || value.contains('network') || value.contains('connection')) {
      return 'Connexion interrompue. Vérifie ton réseau puis renvoie ta question.';
    }
    if (value.contains('500') || value.contains('502') || value.contains('503') || value.contains('server')) {
      return 'Le service IA rencontre un problème temporaire. Réessaie dans quelques instants.';
    }
    return 'Une erreur est survenue pendant la génération. Ton message reste visible dans la conversation ; tu peux réessayer.';
  }

  void cancelGeneration() {
    _gemini.cancelStream();
    _isLoading = false;
    if (state.isNotEmpty && state.last.role == MessageRole.assistant && state.last.isLoading) {
      final last = state.last;
      state = [...state.take(state.length - 1), ChatMessage(
        id: last.id, sessionId: last.sessionId, role: last.role,
        content: last.content, attachments: last.attachments,
        createdAt: last.createdAt, isLoading: false,
      )];
    }
  }

  void clearSession() {
    _sessionGeneration++;
    _sessionCreation = null;
    _sessionId = null;
    _sessionIsPersisted = false;
    state = [];
  }

  void addMessage(ChatMessage message) {
    state = [...state, message];
  }
}

final chatIsLoadingProvider = Provider<bool>((ref) {
  return ref.watch(chatMessagesProvider).any((message) => message.isLoading);
});
