// ============================================================
// presentation/chat/chat_screen.dart
// Grok-inspired chat + full Markdown (tables, links, colors)
// Streaming + responsive web & mobile
// ============================================================
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_markdown_latex/flutter_markdown_latex.dart';
import 'widgets/katex_markdown_builder.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:url_launcher/url_launcher.dart';
import '../../core/constants/app_colors.dart';
import '../../data/models/models.dart';
import '../../providers/chat_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/app_settings_provider.dart';

class ChatScreen extends ConsumerStatefulWidget {
  final StudentProfile? studentProfile;
  final TeacherProfile? teacherProfile;
  final VoidCallback? onOpenMenu;
  final VoidCallback? onNewChat;

  const ChatScreen({super.key, this.studentProfile, this.teacherProfile, this.onOpenMenu, this.onNewChat});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _scrollController = ScrollController();
  final _inputController = TextEditingController();
  final List<File> _attachedFiles = [];
  final Map<String, GlobalKey> _messageKeys = {};
  bool _programmaticScroll = false;
  bool _followStream = true;
  bool _manualScrollLocked = false;
  bool _showJumpButton = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) _scrollController.jumpTo(0);
    });
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;
    final atBottom = _scrollController.position.extentAfter < 50;
    if (!_programmaticScroll) {
      _followStream = atBottom;
      if (ref.read(chatIsLoadingProvider) && !atBottom) _manualScrollLocked = true;
    }
    final show = !atBottom && ref.read(chatMessagesProvider).isNotEmpty;
    if (mounted && show != _showJumpButton) setState(() => _showJumpButton = show);
  }

  void _jumpToBottom() {
    if (!_scrollController.hasClients) return;
    _programmaticScroll = true;
    _scrollController.animateTo(_scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 260), curve: Curves.easeOut).whenComplete(() {
        _programmaticScroll = false;
        _followStream = true;
        _manualScrollLocked = false;
      });
  }

  void _anchorLatestAssistant(List<ChatMessage> messages) {
    if (messages.isEmpty) return;
    final assistant = messages.lastWhere((m) => m.role == MessageRole.assistant, orElse: () => messages.last);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _messageKeys[assistant.id]?.currentContext;
      if (target == null) return;
      _programmaticScroll = true;
      Scrollable.ensureVisible(target, alignment: 0, duration: const Duration(milliseconds: 240)).whenComplete(() {
        _programmaticScroll = false;
      });
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_handleScroll);
    _scrollController.dispose();
    _inputController.dispose();
    super.dispose();
  }

  Future<void> _ensureDraftSession() async {
    final user = ref.read(currentUserProvider);
    await ref.read(chatMessagesProvider.notifier).ensureSession(user?.id ?? '');
  }

  void _startNewChat() {
    ref.read(chatMessagesProvider.notifier).clearSession();
    _inputController.clear();
    setState(() => _attachedFiles.clear());
    widget.onNewChat?.call();
  }

  Future<void> _sendMessage() async {
    final text = _inputController.text.trim();
    if (text.isEmpty && _attachedFiles.isEmpty) return;

    final files = List<File>.from(_attachedFiles);

    _inputController.clear();
    setState(() => _attachedFiles.clear());
    _manualScrollLocked = false;
    _followStream = !_scrollController.hasClients || _scrollController.position.extentAfter < 50;

    try {
      await ref.read(chatMessagesProvider.notifier).sendMessage(
            text: text,
            student: widget.studentProfile,
            teacher: widget.teacherProfile,
            files: files,
          );
    } catch (e) {
      debugPrint('Error in _sendMessage: $e');
    }
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['tex', 'txt', 'pdf', 'doc', 'docx', 'png', 'jpg', 'jpeg'],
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

  Future<void> _pickImage({bool camera = false}) async {
    final picker = ImagePicker();
    final image = await picker.pickImage(
      source: camera ? ImageSource.camera : ImageSource.gallery,
      imageQuality: 88,
      maxWidth: 2200,
    );
    if (image != null && mounted) {
      setState(() => _attachedFiles.add(File(image.path)));
    }
  }

  void _scrollToBottom() {
    if (_followStream && !_manualScrollLocked) _jumpToBottom();
  }

  void _openHistory(BuildContext context) { widget.onOpenMenu?.call(); }

  void _splitMessage(String content) {
    _startNewChat();
    _inputController.text = content;
    _inputController.selection = TextSelection.collapsed(offset: content.length);
  }

  Future<void> _resendMessage(String content) async {
    _inputController.text = content;
    _inputController.selection = TextSelection.collapsed(offset: content.length);
    await _sendMessage();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final messages = ref.watch(chatMessagesProvider);
    final isLoading = ref.watch(chatIsLoadingProvider);
    final appSettings = ref.watch(appSettingsProvider);
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final isWide = viewportWidth >= 1024;

    ref.listen<List<ChatMessage>>(chatMessagesProvider, (previous, next) {
      if (previous == null || next.isEmpty) return;
      final added = next.length - previous.length;
      if (added >= 2) {
        _manualScrollLocked = false;
        _anchorLatestAssistant(next);
      } else if (added == 1 && next.last.isLoading && next.last.content.isEmpty) {
        _anchorLatestAssistant(next);
      } else if (_followStream && !_manualScrollLocked) {
        _scrollToBottom();
      }
    });

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.appBarTheme.backgroundColor ?? theme.colorScheme.surface,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        leading: isWide
            ? null
            : IconButton(
                icon: const Icon(Icons.menu_rounded, size: 24),
                onPressed: () => _openHistory(context),
              ),
        title: Row(
          children: [
            if (isWide) ...[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.auto_awesome,
                    color: Colors.white, size: 18),
              ),
              const SizedBox(width: 10),
            ],
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ExaLab',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: _startNewChat,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(isWide ? 'Nouveau clavardage' : 'Nouveau'),
            style: TextButton.styleFrom(foregroundColor: AppColors.primary),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: messages.isEmpty
                ? _WelcomePanel(
                    name: (() {
                      final user = ref.watch(currentUserProvider);
                      final metadataName = user?.userMetadata?['full_name'] ??
                          user?.userMetadata?['name'];
                      if (metadataName is String && metadataName.trim().isNotEmpty) {
                        return metadataName.trim().split(' ').first;
                      }
                      final email = user?.email;
                      return email != null && email.contains('@')
                          ? email.split('@').first
                          : '';
                    })(),
                    isWide: isWide,
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: isWide ? 20 : 12),
                    itemCount: messages.length,
                    itemBuilder: (ctx, i) {
                      final msg = messages[i];
                      final messageKey = _messageKeys.putIfAbsent(msg.id, () => GlobalKey());
                      return KeyedSubtree(
                        key: messageKey,
                        child: _ChatBubble(
                          message: msg,
                          key: ValueKey(msg.id),
                          isWide: isWide,
                          voice: appSettings.voice,
                          onSplit: () => _splitMessage(msg.content),
                          onResend: () => _resendMessage(msg.content),
                        ),
                      );
                    },
                  ),
                ),
                if (_showJumpButton)
                  Positioned(
                    right: 16, bottom: 16,
                    child: FloatingActionButton.small(
                      heroTag: 'chat-jump-bottom',
                      onPressed: _jumpToBottom,
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                      child: const Icon(Icons.keyboard_arrow_down_rounded),
                    ),
                  ),
              ],
            ),
          ),
          if (_attachedFiles.isNotEmpty)
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: Container(
                  height: 56,
                  color: Colors.white,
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
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.attach_file, size: 15, color: AppColors.primary),
                            const SizedBox(width: 6),
                            Text(
                              name.length > 20 ? '${name.substring(0, 17)}...' : name,
                              style: const TextStyle(fontSize: 13, color: AppColors.primary),
                            ),
                            const SizedBox(width: 6),
                            GestureDetector(
                              onTap: () => setState(() => _attachedFiles.removeAt(i)),
                              child: const Icon(Icons.close, size: 15, color: AppColors.primaryMid),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          _GrokInputBar(
            controller: _inputController,
            isLoading: isLoading,
            onSend: _sendMessage,
            onPickFile: _pickFile,
            onPickImage: _pickImage,
            onFocus: _ensureDraftSession,
            hasAttachments: _attachedFiles.isNotEmpty,
            onAttachRecorded: (file) => setState(() => _attachedFiles.add(file)),
            onStop: () => ref.read(chatMessagesProvider.notifier).cancelGeneration(),
          ),
        ],
      ),
    );
  }
}

class _WelcomePanel extends StatelessWidget {
  final String name;
  final bool isWide;
  const _WelcomePanel({required this.name, required this.isWide});

  @override
  Widget build(BuildContext context) {
    final greetings = [
      name.isEmpty ? 'Que puis-je faire pour toi ?' : 'Que puis-je faire pour toi, $name ?',
      name.isEmpty ? 'Sondons ensemble les profondeurs des mathématiques.' : 'Sondons ensemble les profondeurs des mathématiques, $name.',
      name.isEmpty ? 'Une idée, un problème mathématique ? Commençons.' : 'Une idée, un problème mathématique, $name ? Commençons.',
    ];
    final greeting = greetings[DateTime.now().day % greetings.length];
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 58, height: 58,
              decoration: BoxDecoration(
                color: AppColors.primarySurface,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(Icons.auto_awesome_rounded, color: AppColors.primary, size: 28),
            ),
            const SizedBox(height: 24),
            Text(
              greeting,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: isWide ? 27 : 22,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurface,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Pose une question, partage un exercice ou explore une notion.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: Color(0xFF858585), height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Chat Bubble ─────────────────────────────────────────────

class _ChatBubble extends StatefulWidget {
  final ChatMessage message;
  final bool isWide;
  final VoidCallback? onSplit;
  final VoidCallback? onResend;
  final String voice;

  const _ChatBubble({
    super.key,
    required this.message,
    this.isWide = false,
    this.onSplit,
    this.onResend,
    this.voice = 'Française — Féminine',
  });

  @override
  State<_ChatBubble> createState() => _ChatBubbleState();
}

class _ChatBubbleState extends State<_ChatBubble> {
  final FlutterTts _tts = FlutterTts();
  int _reaction = 0;

  @override
  void dispose() {
    _tts.stop();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.message.content));
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Message copié.'), duration: Duration(seconds: 1)));
  }

  Future<void> _speak() async {
    await _tts.setLanguage(widget.voice.startsWith('English') ? 'en-US' : 'fr-FR');
    await _tts.setSpeechRate(0.48);
    await _tts.speak(widget.message.content);
  }

  Future<void> _share() async {
    await Share.share(widget.message.content, subject: 'Message ExaLab');
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final isUser = message.isUser;
    if (message.isLoading && message.content.isEmpty) {
      return const _ThinkingIndicator().animate().fadeIn(duration: 300.ms).slideY(begin: 0.05);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Align(
        alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
        child: Column(
          crossAxisAlignment: isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(horizontal: isUser ? 12 : 4, vertical: isUser ? 10 : 4),
              decoration: isUser ? BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(18)) : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _MessageContent(message: message, isUser: isUser),
                  if (message.isLoading) const Text('▏', style: TextStyle(fontSize: 18, color: Color(0xFF777777))),
                ],
              ),
            ).animate().fadeIn(duration: 280.ms, curve: Curves.easeOut).slideY(begin: 0.06, curve: Curves.easeOutCubic),
            Padding(
              padding: const EdgeInsets.only(top: 3, left: 4, right: 4),
              child: Wrap(
                spacing: 2,
                children: [
                  IconButton(tooltip: 'Copier', visualDensity: VisualDensity.compact, iconSize: 17, onPressed: _copy, icon: const Icon(Icons.copy_rounded)),
                  if (!isUser) ...[
                    IconButton(tooltip: 'J’aime', visualDensity: VisualDensity.compact, iconSize: 18, color: _reaction == 1 ? AppColors.primary : null, onPressed: () => setState(() => _reaction = _reaction == 1 ? 0 : 1), icon: const Icon(Icons.thumb_up_alt_outlined)),
                    IconButton(tooltip: 'Je n’aime pas', visualDensity: VisualDensity.compact, iconSize: 18, color: _reaction == -1 ? AppColors.primary : null, onPressed: () => setState(() => _reaction = _reaction == -1 ? 0 : -1), icon: const Icon(Icons.thumb_down_alt_outlined)),
                    IconButton(tooltip: 'Écouter', visualDensity: VisualDensity.compact, iconSize: 18, onPressed: _speak, icon: const Icon(Icons.volume_up_outlined)),
                    IconButton(tooltip: 'Régénérer', visualDensity: VisualDensity.compact, iconSize: 18, onPressed: widget.onResend, icon: const Icon(Icons.refresh_rounded)),
                  ],
                  IconButton(tooltip: 'Partager', visualDensity: VisualDensity.compact, iconSize: 18, onPressed: _share, icon: const Icon(Icons.share_outlined)),
                  PopupMenuButton<String>(
                    tooltip: 'Plus d’actions',
                    iconSize: 19,
                    padding: EdgeInsets.zero,
                    onSelected: (value) {
                      if (value == 'copy') _copy();
                      if (value == 'speak') _speak();
                      if (value == 'share') _share();
                      if (value == 'split') widget.onSplit?.call();
                      if (value == 'resend') widget.onResend?.call();
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: 'copy', child: ListTile(dense: true, leading: Icon(Icons.copy_rounded), title: Text('Copier'))),
                      if (!isUser) const PopupMenuItem(value: 'speak', child: ListTile(dense: true, leading: Icon(Icons.volume_up_outlined), title: Text('Écouter en audio'))),
                      const PopupMenuItem(value: 'share', child: ListTile(dense: true, leading: Icon(Icons.share_outlined), title: Text('Partager'))),
                      const PopupMenuItem(value: 'split', child: ListTile(dense: true, leading: Icon(Icons.call_split_rounded), title: Text('Scinder en nouveau clavardage'))),
                      const PopupMenuItem(value: 'resend', child: ListTile(dense: true, leading: Icon(Icons.refresh_rounded), title: Text('Renvoyer le message'))),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _normalizeMathDelimiters(String input) {
  return input
      .replaceAllMapped(RegExp(r'\\\((.*?)\\\)', dotAll: true), (m) => r'
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': KatexMarkdownElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
).allMatches(value).length;
  if (delimiterCount.isOdd) {
    final index = value.lastIndexOf(r'$');
    if (index >= 0) value = value.replaceRange(index, index + 1, r'\\$');
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
);
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
).allMatches(value).length;
  if (delimiterCount.isOdd) {
    final index = value.lastIndexOf(r'$');
    if (index >= 0) value = value.replaceRange(index, index + 1, r'\\$');
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
)
      .replaceAll(r'\\)', r'$')
      .replaceAll(r'\\[', r'$$')
      .replaceAll(r'\\]', r'$$');
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
).allMatches(value).length;
  if (delimiterCount.isOdd) {
    final index = value.lastIndexOf(r'$');
    if (index >= 0) value = value.replaceRange(index, index + 1, r'\\$');
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
);
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
).allMatches(value).length;
  if (delimiterCount.isOdd) {
    final index = value.lastIndexOf(r'$');
    if (index >= 0) value = value.replaceRange(index, index + 1, r'\\$');
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
)
      .replaceAll(r'\\[', r'$$')
      .replaceAll(r'\\]', r'$$');
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
).allMatches(value).length;
  if (delimiterCount.isOdd) {
    final index = value.lastIndexOf(r'$');
    if (index >= 0) value = value.replaceRange(index, index + 1, r'\\$');
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
);
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
).allMatches(value).length;
  if (delimiterCount.isOdd) {
    final index = value.lastIndexOf(r'$');
    if (index >= 0) value = value.replaceRange(index, index + 1, r'\\$');
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
)
      .replaceAll(r'\\)', r'$')
      .replaceAll(r'\\[', r'$$')
      .replaceAll(r'\\]', r'$$');
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
).allMatches(value).length;
  if (delimiterCount.isOdd) {
    final index = value.lastIndexOf(r'$');
    if (index >= 0) value = value.replaceRange(index, index + 1, r'\\$');
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
);
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
).allMatches(value).length;
  if (delimiterCount.isOdd) {
    final index = value.lastIndexOf(r'$');
    if (index >= 0) value = value.replaceRange(index, index + 1, r'\\$');
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
 + m[1]! + r'
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': KatexMarkdownElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
).allMatches(value).length;
  if (delimiterCount.isOdd) {
    final index = value.lastIndexOf(r'$');
    if (index >= 0) value = value.replaceRange(index, index + 1, r'\\$');
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
);
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
).allMatches(value).length;
  if (delimiterCount.isOdd) {
    final index = value.lastIndexOf(r'$');
    if (index >= 0) value = value.replaceRange(index, index + 1, r'\\$');
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
)
      .replaceAll(r'\\)', r'$')
      .replaceAll(r'\\[', r'$$')
      .replaceAll(r'\\]', r'$$');
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
).allMatches(value).length;
  if (delimiterCount.isOdd) {
    final index = value.lastIndexOf(r'$');
    if (index >= 0) value = value.replaceRange(index, index + 1, r'\\$');
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
);
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
).allMatches(value).length;
  if (delimiterCount.isOdd) {
    final index = value.lastIndexOf(r'$');
    if (index >= 0) value = value.replaceRange(index, index + 1, r'\\$');
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
)
      .replaceAll(r'\\[', r'$$')
      .replaceAll(r'\\]', r'$$');
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
).allMatches(value).length;
  if (delimiterCount.isOdd) {
    final index = value.lastIndexOf(r'$');
    if (index >= 0) value = value.replaceRange(index, index + 1, r'\\$');
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
);
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
).allMatches(value).length;
  if (delimiterCount.isOdd) {
    final index = value.lastIndexOf(r'$');
    if (index >= 0) value = value.replaceRange(index, index + 1, r'\\$');
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
)
      .replaceAll(r'\\)', r'$')
      .replaceAll(r'\\[', r'$$')
      .replaceAll(r'\\]', r'$$');
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
).allMatches(value).length;
  if (delimiterCount.isOdd) {
    final index = value.lastIndexOf(r'$');
    if (index >= 0) value = value.replaceRange(index, index + 1, r'\\$');
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
);
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
).allMatches(value).length;
  if (delimiterCount.isOdd) {
    final index = value.lastIndexOf(r'$');
    if (index >= 0) value = value.replaceRange(index, index + 1, r'\\$');
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
)
      .replaceAllMapped(RegExp(r'\\\[(.*?)\\\]', dotAll: true), (m) => r'$' + m[1]! + r'$');
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': KatexMarkdownElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
).allMatches(value).length;
  if (delimiterCount.isOdd) {
    final index = value.lastIndexOf(r'$');
    if (index >= 0) value = value.replaceRange(index, index + 1, r'\\$');
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
);
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
).allMatches(value).length;
  if (delimiterCount.isOdd) {
    final index = value.lastIndexOf(r'$');
    if (index >= 0) value = value.replaceRange(index, index + 1, r'\\$');
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
)
      .replaceAll(r'\\)', r'$')
      .replaceAll(r'\\[', r'$$')
      .replaceAll(r'\\]', r'$$');
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
).allMatches(value).length;
  if (delimiterCount.isOdd) {
    final index = value.lastIndexOf(r'$');
    if (index >= 0) value = value.replaceRange(index, index + 1, r'\\$');
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
);
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
).allMatches(value).length;
  if (delimiterCount.isOdd) {
    final index = value.lastIndexOf(r'$');
    if (index >= 0) value = value.replaceRange(index, index + 1, r'\\$');
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
)
      .replaceAll(r'\\[', r'$$')
      .replaceAll(r'\\]', r'$$');
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
).allMatches(value).length;
  if (delimiterCount.isOdd) {
    final index = value.lastIndexOf(r'$');
    if (index >= 0) value = value.replaceRange(index, index + 1, r'\\$');
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
);
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
).allMatches(value).length;
  if (delimiterCount.isOdd) {
    final index = value.lastIndexOf(r'$');
    if (index >= 0) value = value.replaceRange(index, index + 1, r'\\$');
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
)
      .replaceAll(r'\\)', r'$')
      .replaceAll(r'\\[', r'$$')
      .replaceAll(r'\\]', r'$$');
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
).allMatches(value).length;
  if (delimiterCount.isOdd) {
    final index = value.lastIndexOf(r'$');
    if (index >= 0) value = value.replaceRange(index, index + 1, r'\\$');
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
);
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
).allMatches(value).length;
  if (delimiterCount.isOdd) {
    final index = value.lastIndexOf(r'$');
    if (index >= 0) value = value.replaceRange(index, index + 1, r'\\$');
  }
  return value;
}

class _MessageContent extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageContent({required this.message, required this.isUser});

  Future<void> _onTapLink(String text, String? href, String title) async {
    if (href == null) return;
    final uri = Uri.tryParse(href);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isUser ? Colors.white : AppColors.textPrimary;
    final linkColor = isUser ? Colors.white : AppColors.primary;

    return MarkdownBody(
      data: _normalizeMathDelimiters(message.content),
      selectable: true,
      onTapLink: _onTapLink,
      builders: {
        'latex': LatexElementBuilder(
          textStyle: TextStyle(
            color: textColor,
            fontWeight: FontWeight.w500,
            fontSize: 15.5,
          ),
        ),
      },
      extensionSet: md.ExtensionSet(
        [
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
          LatexBlockSyntax(),
          const md.TableSyntax(),
        ],
        [
          md.EmojiSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
          LatexInlineSyntax(),
        ],
      ),
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: 15.5,
          height: 1.55,
        ),
        strong: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 15.5,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
          fontSize: 15.5,
        ),
        listBullet: TextStyle(
          color: textColor,
          fontSize: 15.5,
        ),
        a: TextStyle(
          color: linkColor,
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w500,
        ),
        code: TextStyle(
          backgroundColor: isUser ? Colors.white24 : const Color(0xFFF0F0F0),
          color: isUser ? Colors.white : AppColors.primary,
          fontSize: 13.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: isUser ? Colors.white10 : const Color(0xFFF5F5F5),
          borderRadius: BorderRadius.circular(10),
        ),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : AppColors.textSecondary,
          fontSize: 14.5,
        ),
        blockquoteDecoration: const BoxDecoration(),
        h1: TextStyle(
          color: textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        h2: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        h3: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        // Tables
        tableHead: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
        tableBody: TextStyle(
          color: textColor,
          fontSize: 14.5,
        ),
        tableBorder: TableBorder.all(
          color: isUser ? Colors.white38 : AppColors.divider,
          width: 1,
        ),
        tableHeadAlign: TextAlign.left,
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}

// ─── Thinking indicator ──────────────────────────────────────

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator> {
  int _step = 0;
  final List<String> _steps = [
    'Réflexion…',
    'Analyse du problème…',
    'Recherche de théorèmes…',
    'Construction de la solution…',
  ];

  @override
  void initState() {
    super.initState();
    _cycleSteps();
  }

  void _cycleSteps() async {
    while (mounted) {
      await Future.delayed(const Duration(milliseconds: 1600));
      if (!mounted) return;
      setState(() => _step = (_step + 1) % _steps.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 40),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation(AppColors.primary.withOpacity(0.7)),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: Text(
                  _steps[_step],
                  key: ValueKey(_step),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Input bar ───────────────────────────────────────────────

class _GrokInputBar extends StatefulWidget {
  final TextEditingController controller;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onPickFile;
  final Future<void> Function({bool camera}) onPickImage;
  final VoidCallback onFocus;
  final bool hasAttachments;
  final ValueChanged<File> onAttachRecorded;
  final VoidCallback onStop;

  const _GrokInputBar({
    required this.controller,
    required this.isLoading,
    required this.onSend,
    required this.onPickFile,
    required this.onPickImage,
    required this.onFocus,
    required this.hasAttachments,
    required this.onAttachRecorded,
    required this.onStop,
  });

  @override
  State<_GrokInputBar> createState() => _GrokInputBarState();
}

class _GrokInputBarState extends State<_GrokInputBar> {
  final FocusNode _focusNode = FocusNode();
  final AudioRecorder _recorder = AudioRecorder();
  bool _recording = false;
  bool _expanded = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        widget.onAttachRecorded(File(path));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enregistrement ajouté aux pièces jointes.')));
      }
      return;
    }
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Autorise le microphone pour enregistrer un audio.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/exalab_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100), path: path);
      if (mounted) setState(() => _recording = true);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Enregistrement impossible : $error')));
    }
  }

  Future<void> _showAttachments() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Ajouter à votre message', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ouvrir la caméra'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: true); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Ouvrir la galerie'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickImage(camera: false); },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Sélectionner un fichier'),
              onTap: () { Navigator.pop(sheetContext); widget.onPickFile(); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1024;
    final canSend = _hasText || widget.hasAttachments;
    return Container(
      padding: EdgeInsets.fromLTRB(
        desktop ? 16 : 10, 8, desktop ? 16 : 10,
        MediaQuery.of(context).padding.bottom + (desktop ? 14 : 8),
      ),
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: double.infinity),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 7),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF292B30) : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: 1,
                    maxLines: _expanded ? 12 : 5,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(fontSize: 16, height: 1.42, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      hintText: 'Posez une question',
                      hintStyle: TextStyle(color: Color(0xFF929292), fontSize: 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(12, 4, 12, 10),
                    ),
                    onTap: () {
                      setState(() => _expanded = true);
                      widget.onFocus();
                    },
                    onChanged: (value) => setState(() => _hasText = value.trim().isNotEmpty),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      _ComposerButton(icon: Icons.add_rounded, tooltip: 'Ajouter', onTap: _showAttachments),
                      const SizedBox(width: 8),
                      if (_expanded)
                        _ComposerButton(
                          icon: Icons.unfold_less_rounded,
                          tooltip: 'Réduire le champ',
                          onTap: () {
                            _focusNode.unfocus();
                            setState(() => _expanded = false);
                          },
                        ),
                      const Spacer(),
                      if (widget.isLoading)
                        _ComposerButton(icon: Icons.stop_rounded, tooltip: 'Arrêter la génération', active: true, onTap: widget.onStop),
                      if (widget.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        ),
                      _ComposerButton(
                        icon: _recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                        tooltip: _recording ? 'Arrêter l’enregistrement' : 'Enregistrer un audio',
                        active: _recording,
                        onTap: _toggleRecording,
                      ),
                      const SizedBox(width: 8),
                      if (!widget.isLoading) GestureDetector(
                        onTap: !canSend ? null : () {
                          widget.onSend();
                          setState(() { _hasText = false; _expanded = false; });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
                          decoration: BoxDecoration(
                            color: canSend && !widget.isLoading ? Colors.black : const Color(0xFFE5E5E5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.arrow_upward_rounded, size: 18, color: canSend && !widget.isLoading ? Colors.white : const Color(0xFF888888)),
                            const SizedBox(width: 6),
                            Text('Envoyer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _hasText && !widget.isLoading ? Colors.white : const Color(0xFF888888))),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const _ComposerButton({required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: active ? const Color(0xFFFFE5E5) : const Color(0xFFEFEFEF),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 22, color: active ? const Color(0xFFD93025) : const Color(0xFF333333))),
      ),
    ),
  );
}
