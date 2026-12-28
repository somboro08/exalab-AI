// ============================================================
// presentation/chat/chat_screen.dart
// ============================================================
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_markdown_latex/flutter_markdown_latex.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:uuid/uuid.dart';
import '../../core/constants/app_colors.dart';
import '../../data/models/models.dart';
import '../../providers/chat_provider.dart';

class ChatScreen extends ConsumerStatefulWidget {
  final StudentProfile? studentProfile;
  final TeacherProfile? teacherProfile;

  const ChatScreen({super.key, this.studentProfile, this.teacherProfile});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _scrollController = ScrollController();
  final _inputController = TextEditingController();
  final _uuid = const Uuid();

  final List<File> _attachedFiles = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (ref.read(chatMessagesProvider).isEmpty) {
        _addWelcomeMessage();
      }
    });
  }

  void _addWelcomeMessage() {
    final name = widget.studentProfile?.prenom ??
        widget.teacherProfile?.prenom ?? 'toi';
    final context = widget.studentProfile != null
        ? 'Je connais ta classe (${widget.studentProfile!.classe}) et ton école. '
        : '';
    
    final welcomeMsg = ChatMessage(
      id: _uuid.v4(),
      sessionId: 'welcome_session',
      role: MessageRole.assistant,
      content: '''👋 Bonjour $name ! Je suis **ExaLab Mentor**, ton assistant pédagogique IA.

${context}Je peux t\'aider à :
- 📚 **Résoudre des exercices** étape par étape
- 📄 **Chercher des épreuves** passées
- ✏️ **Générer des sujets** avec corrigés
- 💡 **Expliquer des notions** de cours

Pose-moi n\'importe quelle question ou envoie-moi une photo de ton exercice !''',
      createdAt: DateTime.now(),
    );

    ref.read(chatMessagesProvider.notifier).addMessage(welcomeMsg);
  }

  Future<void> _sendMessage() async {
    final text = _inputController.text.trim();
    if (text.isEmpty && _attachedFiles.isEmpty) return;

    final userId = widget.studentProfile?.userId ?? widget.teacherProfile?.userId ?? 'anonymous';
    final files = List<File>.from(_attachedFiles);

    debugPrint('DEBUG: Sending message: $text');

    _inputController.clear();
    setState(() => _attachedFiles.clear());
    _scrollToBottom();

    try {
      await ref.read(chatMessagesProvider.notifier).sendMessage(
        userId: userId,
        text: text,
        student: widget.studentProfile,
        teacher: widget.teacherProfile,
        files: files,
      );
      debugPrint('DEBUG: Message sent and response received.');
    } catch (e) {
      debugPrint('DEBUG: Error in _sendMessage: $e');
    }
    _scrollToBottom();
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'tex', 'txt'],
      allowMultiple: true,
    );
    if (result != null) {
      setState(() {
        for (final f in result.files) {
          if (f.path != null) _attachedFiles.add(File(f.path!));
        }
      });
    }
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final image = await picker.pickImage(source: ImageSource.camera, imageQuality: 80);
    if (image != null) {
      setState(() => _attachedFiles.add(File(image.path)));
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final messages = ref.watch(chatMessagesProvider);
    final isLoading = ref.watch(chatIsLoadingProvider);

    // Auto-scroll on new messages
    ref.listen(chatMessagesProvider, (_, __) => _scrollToBottom());

    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        title: Row(children: [
          Container(
            width: 36, height: 36,
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.auto_awesome, color: Colors.white, size: 18),
          ),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('ExaLab Mentor', style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            )),
            Text('En ligne', style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.primaryLight,
            )),
          ]),
        ]),
        actions: [
          IconButton(
            icon: const Icon(Icons.history_rounded),
            tooltip: 'Historique',
            onPressed: () => _showHistory(context),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(children: [
        // Messages list
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            itemCount: messages.length,
            itemBuilder: (ctx, i) {
              final msg = messages[i];
              return _ChatBubble(message: msg, key: ValueKey(msg.id));
            },
          ),
        ),

        // Attached files preview
        if (_attachedFiles.isNotEmpty)
          Container(
            height: 64,
            color: AppColors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _attachedFiles.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final file = _attachedFiles[i];
                final name = file.path.split('/').last;
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.primarySurface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.primaryLighter),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.attach_file, size: 14, color: AppColors.primary),
                    const SizedBox(width: 6),
                    Text(name.length > 20 ? '${name.substring(0, 17)}...' : name,
                        style: const TextStyle(fontSize: 12, color: AppColors.primary)),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () => setState(() => _attachedFiles.removeAt(i)),
                      child: const Icon(Icons.close, size: 14, color: AppColors.primaryMid),
                    ),
                  ]),
                );
              },
            ),
          ),

        // Input bar
        _ChatInputBar(
          controller: _inputController,
          isLoading: isLoading,
          onSend: _sendMessage,
          onPickFile: _pickFile,
          onPickImage: _pickImage,
        ),
      ]),
    );
  }

  void _showHistory(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const _HistoryBottomSheet(),
    );
  }
}

// ─── Chat Bubble ─────────────────────────────────────────────

class _ChatBubble extends StatelessWidget {
  final ChatMessage message;

  const _ChatBubble({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          Flexible(
            child: Container(
              width: double.infinity,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: isUser ? AppColors.primary : AppColors.white,
                borderRadius: BorderRadius.circular(12),
                border: isUser ? null : Border.all(color: AppColors.divider),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: message.isLoading
                  ? _TypingIndicator()
                  : _MessageContent(message: message, isUser: isUser),
            ),
          ).animate().fadeIn(duration: 300.ms).slideY(begin: 0.1),
        ],
      ),
    );
  }
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return MarkdownBody(
      data: message.content,
      selectable: true,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: isUser ? Colors.white : AppColors.textPrimary,
            fontWeight: FontWeight.w500,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [...md.ExtensionSet.gitHubFlavored.blockSyntaxes, LatexBlockSyntax()],
        [md.EmojiSyntax(), ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes, LatexInlineSyntax()],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: isUser ? Colors.white : AppColors.textPrimary,
          fontSize: 14,
          height: 1.5,
        ),
        strong: TextStyle(
          color: isUser ? Colors.white : AppColors.textPrimary,
          fontWeight: FontWeight.bold,
        ),
        em: TextStyle(
          color: isUser ? Colors.white : AppColors.textPrimary,
          fontStyle: FontStyle.italic,
        ),
        listBullet: TextStyle(
          color: isUser ? Colors.white : AppColors.textPrimary,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : AppColors.grey100,
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 12,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : AppColors.grey100,
          borderRadius: BorderRadius.circular(8),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
        ),
        blockquoteDecoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              color: isUser ? Colors.white38 : AppColors.primaryLight,
              width: 4,
            ),
          ),
        ),
      ),
    );
  }
}

class _TypingIndicator extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (int i = 0; i < 3; i++) ...[
        Container(
          width: 7, height: 7,
          decoration: const BoxDecoration(
            color: AppColors.primaryLight,
            shape: BoxShape.circle,
          ),
        ).animate(onPlay: (c) => c.repeat())
            .fadeIn(delay: Duration(milliseconds: i * 200))
            .then()
            .fadeOut(delay: 400.ms),
        if (i < 2) const SizedBox(width: 4),
      ],
    ]);
  }
}

// ─── Chat Input Bar ──────────────────────────────────────────

class _ChatInputBar extends StatelessWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final VoidCallback onPickImage;

  const _ChatInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        left: 12, right: 12, top: 12,
        bottom: MediaQuery.of(context).padding.bottom + 12,
      ),
      decoration: const BoxDecoration(
        color: AppColors.white,
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      child: Row(children: [
        // Attach file
        _IconBtn(
          icon: Icons.attach_file_rounded,
          onTap: onPickFile,
          tooltip: 'Joindre un fichier',
        ),
        const SizedBox(width: 4),
        // Camera
        _IconBtn(
          icon: Icons.camera_alt_outlined,
          onTap: onPickImage,
          tooltip: 'Prendre une photo',
        ),
        const SizedBox(width: 8),

        // Text input
        Expanded(
          child: TextField(
            controller: controller,
            maxLines: 4,
            minLines: 1,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: 'Pose ta question...',
              filled: true,
              fillColor: AppColors.grey100,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(20),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            onSubmitted: (_) => onSend(),
          ),
        ),
        const SizedBox(width: 8),

        // Send button
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 44, height: 44,
          decoration: BoxDecoration(
            color: isLoading ? AppColors.grey200 : AppColors.primary,
            shape: BoxShape.circle,
          ),
          child: IconButton(
            icon: isLoading
                ? const SizedBox(
                    width: 18, height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation(AppColors.primaryLight),
                    ),
                  )
                : const Icon(Icons.send_rounded, color: Colors.white, size: 18),
            onPressed: isLoading ? null : onSend,
            padding: EdgeInsets.zero,
          ),
        ),
      ]),
    );
  }
}

class _IconBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;

  const _IconBtn({required this.icon, required this.onTap, required this.tooltip});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 40, height: 40,
          decoration: BoxDecoration(
            color: AppColors.grey100,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: AppColors.primaryMid, size: 20),
        ),
      ),
    );
  }
}

class _HistoryBottomSheet extends StatelessWidget {
  const _HistoryBottomSheet();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text('Historique', style: Theme.of(context).textTheme.headlineMedium),
            const Spacer(),
            IconButton(
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.pop(context),
            ),
          ]),
          const SizedBox(height: 16),
          const Center(
            child: Column(children: [
              Icon(Icons.history_rounded, size: 48, color: AppColors.grey300),
              SizedBox(height: 8),
              Text('Aucune conversation précédente',
                  style: TextStyle(color: AppColors.textSecondary)),
            ]),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
