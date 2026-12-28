// ============================================================
// presentation/chat/chat_screen.dart
// Full-screen chat experience – larger type, almost no padding
// Pure AI mentor for math students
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
    final classe = widget.studentProfile?.classe;
    final contextInfo = classe != null ? ' (classe de $classe)' : '';
    
    final welcomeMsg = ChatMessage(
      id: _uuid.v4(),
      sessionId: 'welcome_session',
      role: MessageRole.assistant,
      content: '''👋 Salut $name$contextInfo !

Je suis **ExaLab Mentor**, ton assistant IA spécialisé en mathématiques.

Je peux t'aider à :
- 📐 **Résoudre des exercices** étape par étape (avec théorèmes et propriétés)
- 🧠 **Expliquer des notions** de cours clairement
- ✏️ **S'entraîner** avec des exercices adaptés
- 📸 **Analyser une photo** de ton exercice

Envoie-moi un problème ou une question, je suis là !''',
      createdAt: DateTime.now(),
    );

    ref.read(chatMessagesProvider.notifier).addMessage(welcomeMsg);
  }

  Future<void> _sendMessage() async {
    final text = _inputController.text.trim();
    if (text.isEmpty && _attachedFiles.isEmpty) return;

    final userId = widget.studentProfile?.userId ?? widget.teacherProfile?.userId ?? 'anonymous';
    final files = List<File>.from(_attachedFiles);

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
    } catch (e) {
      debugPrint('Error in _sendMessage: $e');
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

  void _openHistory(BuildContext context) {
    // On mobile, open the parent Scaffold drawer if available
    final scaffold = Scaffold.maybeOf(context);
    if (scaffold != null && scaffold.hasDrawer) {
      scaffold.openDrawer();
    } else {
      // Fallback bottom sheet
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: AppColors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (_) => const _HistoryBottomSheet(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final messages = ref.watch(chatMessagesProvider);
    final isLoading = ref.watch(chatIsLoadingProvider);
    final isWide = MediaQuery.of(context).size.width >= 900;

    ref.listen(chatMessagesProvider, (_, __) => _scrollToBottom());

    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        // On mobile show menu to open drawer, on web hide it (sidebar is permanent)
        leading: isWide
            ? null
            : IconButton(
                icon: const Icon(Icons.menu_rounded, size: 26),
                onPressed: () => _openHistory(context),
              ),
        title: Row(children: [
          if (isWide) ...[
            Container(
              width: 40, height: 40,
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.auto_awesome, color: Colors.white, size: 22),
            ),
            const SizedBox(width: 12),
          ],
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('ExaLab Mentor', style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
            )),
            Text('Mathématiques • En ligne', style: theme.textTheme.labelMedium?.copyWith(
              color: AppColors.primaryLight,
            )),
          ]),
        ]),
        actions: [
          if (!isWide)
            IconButton(
              icon: const Icon(Icons.history_rounded, size: 26),
              tooltip: 'Historique',
              onPressed: () => _openHistory(context),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
            itemCount: messages.length,
            itemBuilder: (ctx, i) {
              final msg = messages[i];
              return _ChatBubble(message: msg, key: ValueKey(msg.id));
            },
          ),
        ),

        if (_attachedFiles.isNotEmpty)
          Container(
            height: 60,
            color: AppColors.white,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.primaryLighter),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.attach_file, size: 16, color: AppColors.primary),
                    const SizedBox(width: 6),
                    Text(name.length > 22 ? '${name.substring(0, 19)}...' : name,
                        style: const TextStyle(fontSize: 13, color: AppColors.primary)),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () => setState(() => _attachedFiles.removeAt(i)),
                      child: const Icon(Icons.close, size: 16, color: AppColors.primaryMid),
                    ),
                  ]),
                );
              },
            ),
          ),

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
}

// ─── Chat Bubble ─────────────────────────────────────────────

class _ChatBubble extends StatelessWidget {
  final ChatMessage message;

  const _ChatBubble({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;

    return Padding(
      padding: EdgeInsets.only(
        bottom: 10,
        left: isUser ? 48 : 4,
        right: isUser ? 4 : 48,
      ),
      child: Align(
        alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.88,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: isUser ? AppColors.primary : AppColors.white,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(isUser ? 18 : 4),
              bottomRight: Radius.circular(isUser ? 4 : 18),
            ),
            border: isUser ? null : Border.all(color: AppColors.divider),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: message.isLoading
              ? const _TypingIndicator()
              : _MessageContent(message: message, isUser: isUser),
        ).animate().fadeIn(duration: 280.ms).slideY(begin: 0.08),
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
    return MarkdownBody(
      data: message.content,
      selectable: true,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: isUser ? Colors.white : AppColors.textPrimary,
            fontWeight: FontWeight.w500,
            fontSize: 16,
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
          fontSize: 16,
          height: 1.65,
        ),
        strong: TextStyle(
          color: isUser ? Colors.white : AppColors.textPrimary,
          fontWeight: FontWeight.w700,
          fontSize: 16,
        ),
        em: TextStyle(
          color: isUser ? Colors.white : AppColors.textPrimary,
          fontStyle: FontStyle.italic,
          fontSize: 16,
        ),
        listBullet: TextStyle(
          color: isUser ? Colors.white : AppColors.textPrimary,
          fontSize: 16,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : AppColors.grey100,
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 14,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : AppColors.grey100,
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 15,
        ),
        blockquoteDecoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              color: isUser ? Colors.white38 : AppColors.primaryLight,
              width: 4,
            ),
          ),
        ),
        h1: TextStyle(
          color: isUser ? Colors.white : AppColors.textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: isUser ? Colors.white : AppColors.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: isUser ? Colors.white : AppColors.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _TypingIndicator extends StatelessWidget {
  const _TypingIndicator();

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (int i = 0; i < 3; i++) ...[
        Container(
          width: 8, height: 8,
          decoration: const BoxDecoration(
            color: AppColors.primaryLight,
            shape: BoxShape.circle,
          ),
        ).animate(onPlay: (c) => c.repeat())
            .fadeIn(delay: Duration(milliseconds: i * 200))
            .then()
            .fadeOut(delay: 400.ms),
        if (i < 2) const SizedBox(width: 5),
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
        left: 10, right: 10, top: 10,
        bottom: MediaQuery.of(context).padding.bottom + 10,
      ),
      decoration: const BoxDecoration(
        color: AppColors.white,
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      child: Row(children: [
        _IconBtn(
          icon: Icons.attach_file_rounded,
          onTap: onPickFile,
          tooltip: 'Joindre un fichier',
        ),
        const SizedBox(width: 4),
        _IconBtn(
          icon: Icons.camera_alt_outlined,
          onTap: onPickImage,
          tooltip: 'Prendre une photo',
        ),
        const SizedBox(width: 8),

        Expanded(
          child: TextField(
            controller: controller,
            maxLines: 5,
            minLines: 1,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 16, height: 1.4),
            decoration: InputDecoration(
              hintText: 'Pose ta question de maths...',
              hintStyle: TextStyle(color: AppColors.textDisabled, fontSize: 16),
              filled: true,
              fillColor: AppColors.grey100,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            ),
            onSubmitted: (_) => onSend(),
          ),
        ),
        const SizedBox(width: 8),

        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 48, height: 48,
          decoration: BoxDecoration(
            color: isLoading ? AppColors.grey200 : AppColors.primary,
            shape: BoxShape.circle,
          ),
          child: IconButton(
            icon: isLoading
                ? const SizedBox(
                    width: 20, height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      valueColor: AlwaysStoppedAnimation(AppColors.primaryLight),
                    ),
                  )
                : const Icon(Icons.send_rounded, color: Colors.white, size: 22),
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
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 44, height: 44,
          decoration: BoxDecoration(
            color: AppColors.grey100,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: AppColors.primaryMid, size: 22),
        ),
      ),
    );
  }
}

class _HistoryBottomSheet extends StatelessWidget {
  const _HistoryBottomSheet();

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.55,
      minChildSize: 0.35,
      maxChildSize: 0.9,
      expand: false,
      builder: (_, controller) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40, height: 4,
                decoration: BoxDecoration(
                  color: AppColors.grey300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(children: [
              Text('Historique', style: Theme.of(context).textTheme.headlineMedium),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.close, size: 26),
                onPressed: () => Navigator.pop(context),
              ),
            ]),
            const SizedBox(height: 20),
            Expanded(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.history_rounded, size: 56, color: AppColors.grey300),
                    const SizedBox(height: 12),
                    Text(
                      'Aucune conversation précédente',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
