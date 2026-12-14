import 'dart:async';
import 'dart:convert';
import 'dart:ui' show ImageFilter;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter/scheduler.dart' show TickerCanceled;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:flutter/material.dart';


import '../widgets/browseit_snackbar.dart';
import '../localization.dart';
import '../auth_service.dart';
import '../cloud_sync.dart';
import '../models.dart';
import '../theme.dart';
import '../services/browseit_notifications.dart';
import '../services/diagnostics_service.dart';
import '../widgets/rich_ai_text.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/looply_dialog.dart';
import '../widgets/looply_loader.dart';
import '../shell/slide_up_push_route.dart';
import '../shell/browser_navigation.dart';
import 'settings_screen.dart';
import 'documents_screen.dart';
import 'ai_models_screen.dart';

enum _AiChatRole { user, assistant }

class _AiChatMessage {
  _AiChatMessage({
    required this.role,
    required this.text,
    this.isStreaming = false,
  });

  final _AiChatRole role;
  String text;
  bool isStreaming;
}

/// Ecrã BrowseIt AI em estilo de conversa com navegação simples.
/// identidade BrowseIt AI no estado vazio e composer flutuante inferior.
class BrowseItAiScreen extends StatefulWidget {
  const BrowseItAiScreen({super.key, this.initialQuery = ''});

  final String initialQuery;

  @override
  State<BrowseItAiScreen> createState() => _BrowseItAiScreenState();
}

class _BrowseItAiScreenState extends State<BrowseItAiScreen> with SingleTickerProviderStateMixin {
  late final TextEditingController _controller;
  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _isSpeechListening = false;
  bool _speechAutoSubmit = false;
  String _speechBaseText = '';
  late final AnimationController _drawerController;
  final FocusNode _inputFocus = FocusNode();
  final GlobalKey _conversationMenuKey = GlobalKey();
  final GlobalKey _composerKey = GlobalKey();
  bool _pinnedExpanded = true;
  bool _recentExpanded = true;
  bool _shortcutsExpanded = true;
  final Map<int, bool> _messageLiked = <int, bool>{};
  final Map<int, bool> _messageDisliked = <int, bool>{};
  double _composerHeight = 128;
  late Future<List<Map<String, dynamic>>> _historyFuture;
  String? _currentConversationId;
  bool _isCurrentConversationPinned = false;
  final List<_AiChatMessage> _messages = <_AiChatMessage>[];
  final ScrollController _scrollController = ScrollController();
  bool _isLoading = false;
  int _requestId = 0;
  int _activeAiTab = 0;
  String? _remoteConversationId;
  List<Map<String, dynamic>> _aiImages = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _aiSources = <Map<String, dynamic>>[];
  String _latestSearchQuery = '';
  bool _isLoadingAiImages = false;
  String? _aiImagesError;
  static const String _historyKey = 'browseit_ai_chat_history_v1';

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    _drawerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
      value: 0,
    );
    _inputFocus.addListener(_onComposerFocusChanged);
    _historyFuture = _loadConversations();

    final initial = widget.initialQuery.trim();
    if (initial.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_runSearch(initial));
      });
    }

  }

  @override
  void didUpdateWidget(covariant BrowseItAiScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialQuery != widget.initialQuery) {
      final query = widget.initialQuery.trim();
      if (query.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_runSearch(query));
        });
      }
    }
  }

  @override
  void dispose() {
    unawaited(_speech.stop());
    _requestId++;
    _controller.dispose();
    _inputFocus.removeListener(_onComposerFocusChanged);
    _inputFocus.dispose();
    _drawerController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onComposerFocusChanged() {
    if (mounted) setState(() {});
  }

  void _scrollToBottom({bool animate = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      final target = _scrollController.position.maxScrollExtent;
      if (!animate) {
        _scrollController.jumpTo(target);
      } else {
        _scrollController.animateTo(target, duration: const Duration(milliseconds: 220), curve: Curves.easeOutCubic);
      }
    });
  }

  void _submit(String raw) {
    if (_isLoading) return;
    final query = raw.trim();
    if (query.isEmpty) return;
    FocusScope.of(context).unfocus();
    _controller.clear();
    setState(() {});
    unawaited(_runSearch(query));
  }

  Future<void> _startNewConversation() async {
    if (_messages.isNotEmpty) await _saveConversation();
    if (_isLoading) _cancelCurrentGeneration();
    _requestId++;
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    _controller.clear();
    setState(() {
      _messages.clear();
      _messageLiked.clear();
      _messageDisliked.clear();
      _aiImages = <Map<String, dynamic>>[];
      _aiSources = <Map<String, dynamic>>[];
      _latestSearchQuery = '';
      _isLoadingAiImages = false;
      _aiImagesError = null;
      _activeAiTab = 0;
      _isLoading = false;
    });
    _currentConversationId = null;
    _remoteConversationId = null;
    _isCurrentConversationPinned = false;
  }

  Future<List<Map<String, dynamic>>> _loadConversations() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_historyKey) ?? <String>[];
    final items = <Map<String, dynamic>>[];
    for (final value in raw) {
      try {
        final decoded = jsonDecode(value);
        if (decoded is Map) items.add(Map<String, dynamic>.from(decoded));
      } catch (_) {}
    }
    items.sort((a, b) {
      final pinOrder = (b['pinned'] == true ? 1 : 0).compareTo(a['pinned'] == true ? 1 : 0);
      if (pinOrder != 0) return pinOrder;
      final aDate = DateTime.tryParse(a['updatedAt']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bDate = DateTime.tryParse(b['updatedAt']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bDate.compareTo(aDate);
    });
    return items;
  }

  Future<void> _saveConversation() async {
    final entries = _messages.where((m) => !m.isStreaming && m.text.trim().isNotEmpty).toList(growable: false);
    if (entries.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_historyKey) ?? <String>[];
      _currentConversationId ??= DateTime.now().microsecondsSinceEpoch.toString();
      final snapshot = <String, Object?>{
        'id': _currentConversationId!,
        'title': (entries.firstWhere((m) => m.role == _AiChatRole.user, orElse: () => entries.first).text).trim(),
        'updatedAt': DateTime.now().toIso8601String(),
        'pinned': _isCurrentConversationPinned,
        'remoteConversationId': _remoteConversationId,
        'images': _aiImages,
        'sources': _aiSources,
        'messages': entries.map((m) => <String, String>{'role': m.role == _AiChatRole.user ? 'user' : 'assistant', 'text': m.text}).toList(growable: false),
      };
      list.removeWhere((value) {
        try {
          final decoded = jsonDecode(value);
          return decoded is Map && decoded['id']?.toString() == _currentConversationId;
        } catch (_) {
          return true;
        }
      });
      list.insert(0, jsonEncode(snapshot));
      await prefs.setStringList(_historyKey, list.take(60).toList(growable: false));
      _historyFuture = _loadConversations();
    } catch (_) {}
  }

  Future<void> _openSavedConversation(Map<String, dynamic> item) async {
    await _saveConversation();
    if (_isLoading) _cancelCurrentGeneration();
    if (!mounted) return;
    final rawMessages = item['messages'];
    if (rawMessages is! List) return;
    setState(() {
      _messageLiked.clear();
      _messageDisliked.clear();
      _messages
        ..clear()
        ..addAll(rawMessages.whereType<Map>().map((message) => _AiChatMessage(
          role: message['role'] == 'assistant' ? _AiChatRole.assistant : _AiChatRole.user,
          text: message['text']?.toString() ?? '',
        )));
      _aiImages = (item['images'] as List? ?? const <dynamic>[])
          .whereType<Map>()
          .map((value) => Map<String, dynamic>.from(value))
          .toList(growable: false);
      _aiSources = (item['sources'] as List? ?? const <dynamic>[])
          .whereType<Map>()
          .map((value) => Map<String, dynamic>.from(value))
          .toList(growable: false);
      _activeAiTab = 0;
      _isLoading = false;
    });
    _currentConversationId = item['id']?.toString();
    _remoteConversationId = item['remoteConversationId']?.toString();
    final savedUserMessages = _messages.where((message) => message.role == _AiChatRole.user).toList(growable: false);
    _latestSearchQuery = savedUserMessages.isEmpty ? '' : savedUserMessages.last.text;
    _isLoadingAiImages = false;
    _aiImagesError = null;
    _isCurrentConversationPinned = item['pinned'] == true;
    await _closeDrawer();
    _scrollToBottom();
  }

  void _cancelCurrentGeneration() {
    if (!_isLoading) return;
    _requestId++;
    if (!mounted) return;
    setState(() {
      if (_messages.isNotEmpty &&
          _messages.last.role == _AiChatRole.assistant &&
          _messages.last.isStreaming) {
        if (_messages.last.text.trim().isEmpty) {
          _messages.last.text = 'Resposta interrompida.';
        }
        _messages.last.isStreaming = false;
      }
      _isLoading = false;
    });
    unawaited(_saveConversation());
  }

  Future<void> _togglePinnedConversation() async {
    if (_messages.isEmpty) {
      showBrowseItSnackbar(context, const SnackBar(content: Text('Ainda não existe uma conversa para fixar.')));
      return;
    }
    await _saveConversation();
    final id = _currentConversationId;
    if (id == null) return;
    final prefs = await SharedPreferences.getInstance();
    final values = prefs.getStringList(_historyKey) ?? <String>[];
    final updated = <String>[];
    for (final value in values) {
      try {
        final decoded = jsonDecode(value);
        if (decoded is Map && decoded['id']?.toString() == id) {
          final mutable = Map<String, dynamic>.from(decoded);
          mutable['pinned'] = !_isCurrentConversationPinned;
          updated.add(jsonEncode(mutable));
        } else {
          updated.add(value);
        }
      } catch (_) {}
    }
    _isCurrentConversationPinned = !_isCurrentConversationPinned;
    await prefs.setStringList(_historyKey, updated);
    _historyFuture = _loadConversations();
    if (mounted) setState(() {});
  }

  Future<void> _searchInConversation() async {
    if (_messages.isEmpty) return;
    final searchController = TextEditingController();
    final query = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(.38),
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => BrowseItModalSheet(
        showHandle: false,
        child: Padding(
        padding: EdgeInsets.fromLTRB(
          18, 12, 18, 20 + MediaQuery.viewInsetsOf(sheetContext).bottom,
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 36, height: 4, decoration: BoxDecoration(color: mutedText(sheetContext).withOpacity(.35), borderRadius: BorderRadius.circular(9))),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(child: Text('Buscar na conversa', style: TextStyle(color: mainText(sheetContext), fontSize: 17, fontWeight: FontWeight.w700))),
            _NexaPressable(onTap: () => Navigator.pop(sheetContext), child: AppSvgIcon('close', size: 20, color: mutedText(sheetContext))),
          ]),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(color: pillColor(sheetContext), borderRadius: BorderRadius.circular(16)),
            child: TextField(
              controller: searchController,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onSubmitted: (value) => Navigator.of(sheetContext).pop(value),
              style: TextStyle(color: mainText(sheetContext), fontSize: 15),
              decoration: InputDecoration(
                border: InputBorder.none,
                hintText: 'Pesquisar mensagem',
                hintStyle: TextStyle(color: mutedText(sheetContext)),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _NexaTextAction(label: 'Pesquisar', primary: true, onTap: () => Navigator.of(sheetContext).pop(searchController.text)),
        ]),
      )),
    );
    searchController.dispose();
    if (query == null || query.trim().isEmpty || !mounted) return;
    final needle = query.trim().toLowerCase();
    final matches = _messages.where((message) => message.text.toLowerCase().contains(needle)).toList(growable: false);
    if (matches.isEmpty) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(.38),
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => BrowseItModalSurface(
        safeArea: false,
        child: SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * .66,
        child: Column(children: [
          const SizedBox(height: 12),
          Container(width: 36, height: 4, decoration: BoxDecoration(color: mutedText(sheetContext).withOpacity(.35), borderRadius: BorderRadius.circular(9))),
          Padding(padding: const EdgeInsets.fromLTRB(18, 16, 18, 12), child: Row(children: [
            Expanded(child: Text('${matches.length} resultado(s)', style: TextStyle(color: mainText(sheetContext), fontSize: 17, fontWeight: FontWeight.w700))),
            _NexaPressable(onTap: () => Navigator.pop(sheetContext), child: AppSvgIcon('close', size: 20, color: mutedText(sheetContext))),
          ])),
          Expanded(child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 22),
            itemCount: matches.length,
            separatorBuilder: (_, __) => Divider(color: lineColor(sheetContext).withOpacity(.6), height: 18),
            itemBuilder: (ctx, index) => SelectableText(matches[index].text, style: TextStyle(color: mainText(ctx), fontSize: 13.5, height: 1.45)),
          )),
        ]),
      )),
    );
  }

  Future<void> _searchSavedConversations() async {
    final saved = await _historyFuture;
    if (!mounted) return;

    final controller = TextEditingController();
    final selected = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(.40),
      builder: (dialogContext) => FractionallySizedBox(
        heightFactor: .94,
        child: BrowseItModalSurface(
          backgroundColor: pageBg(dialogContext),
          safeArea: false,
          child: StatefulBuilder(
            builder: (dialogContext, setDialogState) {
              final query = controller.text.trim().toLowerCase();
              final matches = saved.where((item) {
                final title = item['title']?.toString().toLowerCase() ?? '';
                final messages = item['messages'];
                final content = messages is List
                    ? messages
                        .whereType<Map>()
                        .map((message) => message['text']?.toString() ?? '')
                        .join(' ')
                        .toLowerCase()
                    : '';
                return query.isEmpty ||
                    title.contains(query) ||
                    content.contains(query);
              }).toList(growable: false);

              return SafeArea(
                top: true,
                bottom: true,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 10, bottom: 4),
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: mutedText(dialogContext).withOpacity(.42),
                          borderRadius: BorderRadius.circular(9),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: Row(
                        children: [
                          _NexaPressable(
                            onTap: () => Navigator.of(dialogContext).pop(),
                            child: Container(
                              width: 40,
                              height: 40,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: settingsCardColor(dialogContext),
                                shape: BoxShape.circle,
                              ),
                              child: AppSvgIcon(
                                'back',
                                size: 20,
                                color: mainText(dialogContext),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Container(
                              height: 44,
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              decoration: BoxDecoration(
                                color: settingsCardColor(dialogContext),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Row(
                                children: [
                                  AppSvgIcon(
                                    'search',
                                    size: 19,
                                    color: mutedText(dialogContext),
                                  ),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: TextField(
                                      controller: controller,
                                      autofocus: true,
                                      onChanged: (_) => setDialogState(() {}),
                                      style: TextStyle(
                                        color: mainText(dialogContext),
                                        fontSize: 15,
                                      ),
                                      decoration: InputDecoration(
                                        border: InputBorder.none,
                                        hintText: 'Pesquisar conversas',
                                        hintStyle: TextStyle(
                                          color: mutedText(dialogContext),
                                          fontSize: 15,
                                        ),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  if (controller.text.isNotEmpty)
                                    _NexaPressable(
                                      onTap: () {
                                        controller.clear();
                                        setDialogState(() {});
                                      },
                                      child: AppSvgIcon(
                                        'close',
                                        size: 18,
                                        color: mutedText(dialogContext),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: matches.isEmpty
                          ? Center(
                              child: Text(
                                saved.isEmpty
                                    ? 'Sem conversas guardadas'
                                    : 'Nenhuma conversa encontrada',
                                style: TextStyle(
                                  color: mutedText(dialogContext),
                                  fontSize: 14,
                                ),
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(8, 4, 8, 20),
                              itemCount: matches.length,
                              itemBuilder: (ctx, index) {
                                final item = matches[index];
                                final title = item['title']?.toString().trim();
                                final messages = item['messages'];
                                final preview = messages is List &&
                                        messages.isNotEmpty &&
                                        messages.last is Map
                                    ? ((messages.last as Map)['text']
                                            ?.toString() ??
                                        '')
                                    : '';
                                return _NexaPressable(
                                  onTap: () =>
                                      Navigator.of(dialogContext).pop(item),
                                  scale: .985,
                                  child: Container(
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 11,
                                    ),
                                    decoration: BoxDecoration(
                                      color: pillColor(dialogContext),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          title == null || title.isEmpty
                                              ? 'Conversa'
                                              : title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: mainText(dialogContext),
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        if (preview.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            preview,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: mutedText(dialogContext),
                                              fontSize: 12,
                                              height: 1.35,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );

    controller.dispose();
    if (selected != null && mounted) {
      await _openSavedConversation(selected);
    }
  }

  Future<void> _shareConversation() async {
    if (_messages.isEmpty) {
      showBrowseItSnackbar(context, const SnackBar(content: Text('Ainda não existe uma conversa para partilhar.')));
      return;
    }
    final transcript = _messages
        .where((message) => !message.isStreaming && message.text.trim().isNotEmpty)
        .map((message) => '${message.role == _AiChatRole.user ? 'Utilizador' : 'BrowseIt AI'}:\n${message.text}')
        .join('\n\n');
    await SharePlus.instance.share(ShareParams(text: transcript, title: 'Conversa BrowseIt AI'));
  }

  Future<void> _handleConversationMenu(String value) async {
    switch (value) {
      case 'new':
        await _startNewConversation();
        break;
      case 'pin':
        await _togglePinnedConversation();
        break;
      case 'search':
        await _searchInConversation();
        break;
      case 'share':
        await _shareConversation();
        break;
      case 'close':
        await _saveConversation();
        if (mounted) Navigator.of(context).maybePop();
        break;
    }
  }

  Future<void> _openDrawer() async {
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    _historyFuture = _loadConversations();
    try {
      await _drawerController.animateTo(1, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
    } on TickerCanceled {
      // Um gesto de arrasto pode substituir a animação programática.
    }
  }

  Future<void> _closeDrawer() async {
    if (!mounted || _drawerController.value <= 0) return;
    try {
      await _drawerController.animateTo(0, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
    } on TickerCanceled {
      // Outro gesto pode cancelar a animação sem constituir uma falha.
    }
  }

  void _updateDrawerDrag(DragUpdateDetails details) {
    if (!mounted) return;
    try {
      final width = MediaQuery.sizeOf(context).width;
      if (width <= 0) return;
      _drawerController.stop();
      _drawerController.value = (_drawerController.value + details.delta.dx / width).clamp(0.0, 1.0).toDouble();
    } catch (error, stackTrace) {
      unawaited(DiagnosticsService.record(
        area: 'ai',
        title: 'Falha durante o gesto de arrastar o drawer',
        error: error,
        stackTrace: stackTrace,
        metadata: <String, Object?>{'gesture': 'drawer_horizontal_drag'},
      ));
    }
  }

  void _settleDrawerDrag(DragEndDetails details) {
    if (!mounted) return;
    try {
      final velocity = details.velocity.pixelsPerSecond.dx;
      final shouldOpen = velocity.abs() > 300 ? velocity > 0 : _drawerController.value > .5;
      unawaited(_settleDrawerAnimation(shouldOpen));
    } catch (error, stackTrace) {
      unawaited(DiagnosticsService.record(
        area: 'ai',
        title: 'Falha ao terminar o gesto do drawer',
        error: error,
        stackTrace: stackTrace,
        metadata: <String, Object?>{'gesture': 'drawer_horizontal_drag_end'},
      ));
    }
  }

  Future<void> _settleDrawerAnimation(bool open) async {
    if (!mounted) return;
    try {
      await _drawerController.animateTo(open ? 1 : 0, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
    } on TickerCanceled {
      // O utilizador iniciou um novo gesto antes de terminar a animação.
    }
  }

  Future<void> _openDrawerPage(Widget page) async {
    final navigator = Navigator.of(context);
    await _closeDrawer();
    if (!mounted || !navigator.mounted) return;
    await navigator.push<void>(BrowseItSlideUpRoute<void>(builder: (_) => page));
  }

  Widget _drawerSquareAction(BuildContext context, String icon, String label, FutureOr<void> Function() onTap) {
    return Expanded(
      child: _BrowseItDrawerQuickAction(
        label: label,
        onTap: onTap,
        icon: AppSvgIcon(icon, size: 22, color: mainText(context)),
      ),
    );
  }

  String _conversationTimeLabel(Object? raw) {
    final date = DateTime.tryParse(raw?.toString() ?? '');
    if (date == null) return '';
    final delta = DateTime.now().difference(date);
    if (delta.inMinutes < 1) return 'Agora';
    if (delta.inHours < 1) return 'Há ${delta.inMinutes} min';
    if (delta.inDays < 1) return 'Há ${delta.inHours} h';
    if (delta.inDays < 7) return 'Há ${delta.inDays} d';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  Widget _drawerGroupHeader(String label, bool expanded, VoidCallback onTap) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(color: mutedText(context), fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: .4))),
          AnimatedRotation(
            turns: expanded ? .5 : 0,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            child: AppSvgIcon('chevron-down', size: 16, color: mutedText(context)),
          ),
        ]),
      ),
    );
  }

  Widget _drawerConversationTile(BuildContext context, Map<String, dynamic> item) {
    final id = item['id']?.toString();
    final rawTitle = item['title']?.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    final title = rawTitle == null || rawTitle.isEmpty ? 'Conversa' : rawTitle;
    final selected = id != null && id == _currentConversationId;
    final time = _conversationTimeLabel(item['updatedAt']);
    return _BrowseItConversationTile(
      title: title,
      timeLabel: time,
      active: selected,
      onTap: () => _openSavedConversation(item),
      onLongPress: () => _showConversationOptions(item),
    );
  }

  List<QuickSite> _drawerShortcutSites() {
    final result = <QuickSite>[];
    final seen = <String>{};
    void add(QuickSite site) {
      final uri = Uri.tryParse(site.url);
      if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https') || uri.host.isEmpty) return;
      final host = uri.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
      if (seen.add(host) && result.length < 8) result.add(site);
    }
    for (final site in customSitesController.sites) {
      add(site);
    }
    for (final entry in activityController.entries) {
      if (entry.kind == ActivityKind.site) add(QuickSite(name: entry.title, url: entry.url));
      if (result.length >= 8) break;
    }
    return result;
  }

  Widget _drawerShortcutsSection(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([activityController, customSitesController]),
      builder: (context, _) {
        final sites = _drawerShortcutSites();
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _drawerGroupHeader('Atalhos de sites', _shortcutsExpanded, () => setState(() => _shortcutsExpanded = !_shortcutsExpanded)),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 260),
            sizeCurve: Curves.easeOutCubic,
            crossFadeState: _shortcutsExpanded ? CrossFadeState.showFirst : CrossFadeState.showSecond,
            firstChild: SizedBox(
              height: 47,
              child: ListView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                children: [
                  for (final site in sites)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: _NexaPressable(
                        onTap: () => openOrbitTab(context, site.url, title: site.name),
                        scale: .92,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: SizedBox(width: 39, height: 39, child: _drawerShortcutImage(site)),
                        ),
                      ),
                    ),
                  _NexaPressable(
                    onTap: _showAddSiteShortcut,
                    scale: .92,
                    child: Container(width: 39, height: 39, alignment: Alignment.center, decoration: BoxDecoration(color: settingsCardColor(context), shape: BoxShape.circle, border: Border.all(color: lineColor(context).withOpacity(.6))), child: AppSvgIcon('plus', size: 19, color: mainText(context))),
                  ),
                ],
              ),
            ),
            secondChild: const SizedBox(width: double.infinity, height: 0),
          ),
        ]);
      },
    );
  }

  Widget _drawerShortcutImage(QuickSite site) {
    final fallback = Container(color: settingsCardColor(context), alignment: Alignment.center, child: Text(site.name.isEmpty ? '?' : site.name.substring(0, 1).toUpperCase(), style: TextStyle(color: mainText(context), fontSize: 14, fontWeight: FontWeight.w700)));
    if (site.iconBase64 != null && site.iconBase64!.isNotEmpty) {
      try {
        final raw = site.iconBase64!;
        final comma = raw.indexOf(',');
        final bytes = base64Decode(raw.startsWith('data:') && comma >= 0 ? raw.substring(comma + 1) : raw);
        return Image.memory(bytes, fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback);
      } catch (_) {}
    }
    if (site.faviconUrl != null && site.faviconUrl!.startsWith('http')) {
      return Image.network(site.faviconUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback);
    }
    final uri = Uri.tryParse(site.url);
    final host = uri?.host ?? '';
    return Image.asset(
      faviconAssetForUrl(site.url),
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => host.isEmpty
          ? fallback
          : Image.network('https://www.google.com/s2/favicons?domain=${Uri.encodeComponent(host)}&sz=64', fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback),
    );
  }

  Future<void> _showAddSiteShortcut() async {
    final controller = TextEditingController();
    final url = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(.35),
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => BrowseItModalSheet(
        showHandle: false,
        child: Padding(
        padding: EdgeInsets.fromLTRB(18, 12, 18, 20 + MediaQuery.viewInsetsOf(sheetContext).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 36, height: 4, decoration: BoxDecoration(color: mutedText(sheetContext).withOpacity(.35), borderRadius: BorderRadius.circular(99))),
          const SizedBox(height: 16),
          Align(alignment: Alignment.centerLeft, child: Text('Adicionar atalho', style: TextStyle(color: mainText(sheetContext), fontSize: 17, fontWeight: FontWeight.w700))),
          const SizedBox(height: 12),
          Container(padding: const EdgeInsets.symmetric(horizontal: 14), decoration: BoxDecoration(color: pillColor(sheetContext), borderRadius: BorderRadius.circular(14)), child: TextField(controller: controller, autofocus: true, keyboardType: TextInputType.url, textInputAction: TextInputAction.done, onSubmitted: (value) => Navigator.pop(sheetContext, value), style: TextStyle(color: mainText(sheetContext)), decoration: InputDecoration(border: InputBorder.none, hintText: 'https://exemplo.com', hintStyle: TextStyle(color: mutedText(sheetContext))))),
          const SizedBox(height: 12),
          _NexaTextAction(label: 'Adicionar', primary: true, onTap: () => Navigator.pop(sheetContext, controller.text.trim())),
        ]),
      )),
    );
    controller.dispose();
    if (url == null || url.trim().isEmpty || !mounted) return;
    final candidate = url.trim();
    final uri = Uri.tryParse(candidate.contains('://') ? candidate : 'https://$candidate');
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https') || uri.host.isEmpty) return;
    final name = uri.host.replaceFirst(RegExp(r'^www\.'), '');
    await customSitesController.add(QuickSite(name: name, url: uri.toString()));
  }

  Future<void> _showConversationOptions(Map<String, dynamic> item) async {
    final id = item['id']?.toString();
    final pinned = item['pinned'] == true;
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(.38),
      useSafeArea: true,
      builder: (sheetContext) => BrowseItModalSheet(
        showHandle: false,
        child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 36, height: 4, decoration: BoxDecoration(color: mutedText(sheetContext).withOpacity(.35), borderRadius: BorderRadius.circular(99))),
          const SizedBox(height: 15),
          Text((item['title']?.toString() ?? 'Conversa').trim(), maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(color: mainText(sheetContext), fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          _sheetItem(sheetContext, 'new-chat', 'Abrir conversa', 'open'),
          _sheetItem(sheetContext, 'pin', pinned ? 'Desafixar' : 'Fixar', 'pin'),
          _sheetItem(sheetContext, 'edit', 'Renomear', 'rename'),
          _sheetItem(sheetContext, 'trash', 'Eliminar', 'delete', danger: true),
        ]),
      )),
    );
    if (!mounted || choice == null || id == null) return;
    if (choice == 'open') {
      await _openSavedConversation(item);
    } else if (choice == 'pin') {
      await _setConversationPinned(id, !pinned);
    } else if (choice == 'rename') {
      await _renameSavedConversation(item);
    } else if (choice == 'delete') {
      await _deleteSavedConversation(item);
    }
  }

  Widget _chatActionIcon(String name, {required double size, required Color color}) {
    final solarName = switch (name) {
      'thumbs_up' => 'heart',
      'thumbs_down' => 'heart-filled',
      _ => name,
    };
    return AppSvgIcon(solarName, size: size, color: color);
  }

  Widget _sheetItem(BuildContext context, String icon, String label, String value, {bool danger = false}) {
    final color = danger ? Theme.of(context).colorScheme.error : mainText(context);
    return _NexaPressable(
      onTap: () => Navigator.of(context).pop(value),
      scale: .985,
      child: Container(
        height: 48,
        margin: const EdgeInsets.symmetric(vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(13)),
        child: Row(children: [_chatActionIcon(icon, size: 19, color: color), const SizedBox(width: 12), Text(label, style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w500))]),
      ),
    );
  }

  Future<void> _setConversationPinned(String id, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    final values = prefs.getStringList(_historyKey) ?? <String>[];
    final updated = <String>[];
    for (final encoded in values) {
      try {
        final decoded = jsonDecode(encoded);
        if (decoded is Map && decoded['id']?.toString() == id) {
          final mutable = Map<String, dynamic>.from(decoded)..['pinned'] = value;
          updated.add(jsonEncode(mutable));
        } else {
          updated.add(encoded);
        }
      } catch (_) {}
    }
    await prefs.setStringList(_historyKey, updated);
    if (id == _currentConversationId) _isCurrentConversationPinned = value;
    if (!mounted) return;
    setState(() => _historyFuture = _loadConversations());
  }

  Future<void> _renameSavedConversation(Map<String, dynamic> item) async {
    final controller = TextEditingController(text: item['title']?.toString() ?? '');
    final title = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => BrowseItModalSheet(
        showHandle: false,
        child: Padding(
        padding: EdgeInsets.fromLTRB(18, 16, 18, 20 + MediaQuery.viewInsetsOf(sheetContext).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 36, height: 4, decoration: BoxDecoration(color: mutedText(sheetContext).withOpacity(.35), borderRadius: BorderRadius.circular(99))),
          const SizedBox(height: 16),
          Text('Renomear conversa', style: TextStyle(color: mainText(sheetContext), fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          Container(padding: const EdgeInsets.symmetric(horizontal: 14), decoration: BoxDecoration(color: pillColor(sheetContext), borderRadius: BorderRadius.circular(14)), child: TextField(controller: controller, autofocus: true, style: TextStyle(color: mainText(sheetContext)), decoration: InputDecoration(border: InputBorder.none, hintText: 'Nome da conversa', hintStyle: TextStyle(color: mutedText(sheetContext))))),
          const SizedBox(height: 12),
          _NexaTextAction(label: 'Guardar', primary: true, onTap: () => Navigator.of(sheetContext).pop(controller.text.trim())),
        ]),
      )),
    );
    controller.dispose();
    if (title == null || title.trim().isEmpty || !mounted) return;
    final prefs = await SharedPreferences.getInstance();
    final values = prefs.getStringList(_historyKey) ?? <String>[];
    final updated = <String>[];
    for (final encoded in values) {
      try {
        final decoded = jsonDecode(encoded);
        if (decoded is Map && decoded['id']?.toString() == item['id']?.toString()) {
          final mutable = Map<String, dynamic>.from(decoded)..['title'] = title.trim();
          updated.add(jsonEncode(mutable));
          item['title'] = title.trim();
        } else {
          updated.add(encoded);
        }
      } catch (_) {}
    }
    await prefs.setStringList(_historyKey, updated);
    if (mounted) setState(() => _historyFuture = _loadConversations());
  }

  Future<void> _deleteSavedConversation(Map<String, dynamic> item) async {
    final id = item['id']?.toString();
    if (id == null) return;
    final confirm = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (sheetContext) => BrowseItModalSheet(
        showHandle: false,
        child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 36, height: 4, decoration: BoxDecoration(color: mutedText(sheetContext).withOpacity(.35), borderRadius: BorderRadius.circular(99))),
          const SizedBox(height: 16),
          Text('Eliminar conversa?', style: TextStyle(color: mainText(sheetContext), fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 7),
          Text('Esta ação remove o histórico guardado neste dispositivo.', textAlign: TextAlign.center, style: TextStyle(color: mutedText(sheetContext), fontSize: 13)),
          const SizedBox(height: 16),
          Row(children: [Expanded(child: _NexaTextAction(label: 'Cancelar', onTap: () => Navigator.pop(sheetContext, false))), const SizedBox(width: 10), Expanded(child: _NexaTextAction(label: 'Eliminar', danger: true, onTap: () => Navigator.pop(sheetContext, true)))]),
        ]),
      )),
    );
    if (confirm != true || !mounted) return;
    final prefs = await SharedPreferences.getInstance();
    final values = prefs.getStringList(_historyKey) ?? <String>[];
    final updated = <String>[];
    for (final encoded in values) {
      try {
        final decoded = jsonDecode(encoded);
        if (decoded is Map && decoded['id']?.toString() != id) updated.add(encoded);
      } catch (_) {}
    }
    await prefs.setStringList(_historyKey, updated);
    if (_currentConversationId == id) {
      _currentConversationId = null;
      _isCurrentConversationPinned = false;
      setState(() => _messages.clear());
    }
    if (mounted) setState(() => _historyFuture = _loadConversations());
  }

  Widget _buildDrawer(BuildContext context) {
    final user = authController.value;
    final name = user?.displayName?.trim().isNotEmpty == true ? user!.displayName!.trim() : (user?.email ?? 'BrowseIt AI');
    final photo = user?.photoUrl;
    return SizedBox(
      width: MediaQuery.sizeOf(context).width,
      child: ColoredBox(
        color: pageBg(context),
        child: SafeArea(
          child: Stack(children: [
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const SizedBox(height: 52),
              Expanded(
                child: FutureBuilder<List<Map<String, dynamic>>>(
                  future: _historyFuture,
                  builder: (context, snapshot) {
                    final items = snapshot.data ?? const <Map<String, dynamic>>[];
                    final pinned = items.where((item) => item['pinned'] == true).toList(growable: false);
                    final recent = items.where((item) => item['pinned'] != true).toList(growable: false);
                    return ListView(
                      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                      padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                      children: [
                        if (snapshot.connectionState == ConnectionState.waiting && items.isEmpty)
                          const _BrowseItDrawerSkeleton()
                        else ...[
                          Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 12), child: Row(children: [
                            _drawerSquareAction(context, 'settings', 'Personalizar', () => _openDrawerPage(const SettingsScreen())),
                            const SizedBox(width: 10),
                            _drawerSquareAction(context, 'folder-open', 'Biblioteca', () => _openDrawerPage(const DocumentsScreen())),
                            const SizedBox(width: 10),
                            _drawerSquareAction(context, 'ai-models', 'Modelos de IA', () => _openDrawerPage(const AiModelsScreen())),
                          ])),
                          _drawerShortcutsSection(context),
                          if (items.isEmpty)
                            Padding(padding: const EdgeInsets.fromLTRB(24, 36, 24, 24), child: Text('Sem conversas ainda', textAlign: TextAlign.center, style: TextStyle(color: mutedText(context), fontSize: 14))),
                        ],
                        if (pinned.isNotEmpty) ...[
                          _drawerGroupHeader('Conversas fixadas', _pinnedExpanded, () => setState(() => _pinnedExpanded = !_pinnedExpanded)),
                          AnimatedCrossFade(
                            duration: const Duration(milliseconds: 260), sizeCurve: Curves.easeOutCubic,
                            crossFadeState: _pinnedExpanded ? CrossFadeState.showFirst : CrossFadeState.showSecond,
                            firstChild: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 12),
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(22)),
                              child: Column(children: [for (var i = 0; i < pinned.length; i++) _DrawerStaggeredItem(key: ValueKey('pinned-${pinned[i]['id']}'), index: i, child: _drawerConversationTile(context, pinned[i]))]),
                            ),
                            secondChild: const SizedBox(width: double.infinity, height: 0),
                          ),
                        ],
                        if (recent.isNotEmpty) ...[
                          _drawerGroupHeader('Todas as conversas', _recentExpanded, () => setState(() => _recentExpanded = !_recentExpanded)),
                          AnimatedCrossFade(
                            duration: const Duration(milliseconds: 260), sizeCurve: Curves.easeOutCubic,
                            crossFadeState: _recentExpanded ? CrossFadeState.showFirst : CrossFadeState.showSecond,
                            firstChild: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 12),
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(22)),
                              child: Column(children: [for (var i = 0; i < recent.length; i++) _DrawerStaggeredItem(key: ValueKey('recent-${recent[i]['id']}'), index: i, child: _drawerConversationTile(context, recent[i]))]),
                            ),
                            secondChild: const SizedBox(width: double.infinity, height: 0),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 84),
            ]),
            Positioned(
              top: 0, left: 0, right: 0,
              child: ClipRect(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                  child: Container(
                    height: 52,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(color: pageBg(context).withOpacity(.78), border: Border(bottom: BorderSide(color: lineColor(context).withOpacity(.10)))),
                    child: Row(children: [
                      _NexaPressable(
                        onTap: () => _openDrawerPage(const SettingsScreen()),
                        scale: .92,
                        child: ClipOval(
                          child: SizedBox(
                            width: 40, height: 40,
                            child: photo != null && photo.startsWith('http')
                                ? Image.network(photo, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Image.asset('images/avatar.png', fit: BoxFit.cover))
                                : Image.asset('images/avatar.png', fit: BoxFit.cover),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(context), fontSize: 15, fontWeight: FontWeight.w600))),
                      const SizedBox(width: 10),
                      _NexaPressable(
                        onTap: _closeDrawer,
                        child: Container(width: 40, height: 40, alignment: Alignment.center, decoration: BoxDecoration(color: settingsCardColor(context), shape: BoxShape.circle), child: AppSvgIcon('chevron-right', size: 17, color: mainText(context))),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
            Positioned(left: 0, right: 0, bottom: 0, child: _drawerBottomBar(context)),
          ]),
        ),
      ),
    );
  }

  Widget _drawerBottomBar(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final newChatColor = isDark ? Colors.white : accentColor(context);
    final newChatIconColor = isDark ? Colors.black : Colors.white;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.lightImpact();
              unawaited(_searchSavedConversations());
            },
            child: Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(999)),
              child: Row(children: [AppSvgIcon('search', size: 20, color: mutedText(context)), const SizedBox(width: 10), Text('Pesquisar', style: TextStyle(color: mutedText(context), fontSize: 15))]),
            ),
          ),
        ),
        const SizedBox(width: 10),
        _NexaPressable(
          onTap: () async { await _closeDrawer(); await _startNewConversation(); },
          scale: .92,
          child: Container(
            width: 48, height: 48, alignment: Alignment.center,
            decoration: BoxDecoration(color: newChatColor, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Colors.black.withOpacity(.12), blurRadius: 14, offset: const Offset(0, 4))]),
            child: AppSvgIcon('new-chat', size: 20, color: newChatIconColor),
          ),
        ),
      ]),
    );
  }

  Future<void> _showComposerActions() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(.38),
      useSafeArea: true,
      builder: (sheetContext) => BrowseItModalSheet(
        showHandle: false,
        child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 36, height: 4, decoration: BoxDecoration(color: mutedText(sheetContext).withOpacity(.35), borderRadius: BorderRadius.circular(99))),
          const SizedBox(height: 15),
          _sheetItem(sheetContext, 'folder-open', 'Biblioteca', 'library'),
          _sheetItem(sheetContext, 'settings', 'Personalizar', 'settings'),
        ]),
      )),
    );
    if (!mounted || action == null) return;
    await _openDrawerPage(action == 'library' ? const DocumentsScreen() : const SettingsScreen());
  }

  Future<void> _runSearch(String query) async {
    if (_isLoading || !mounted) return;
    final clean = query.trim();
    if (clean.isEmpty) return;

    final request = ++_requestId;
    setState(() {
      _activeAiTab = 0;
      _latestSearchQuery = clean;
      _aiImages = <Map<String, dynamic>>[];
      _isLoadingAiImages = false;
      _aiImagesError = null;
      _messages.add(_AiChatMessage(role: _AiChatRole.user, text: clean));
      _messages.add(_AiChatMessage(role: _AiChatRole.assistant, text: '', isStreaming: true));
      _isLoading = true;
    });
    _scrollToBottom();

    var diagnosticAreaActivated = false;
    try {
      await DiagnosticsService.setActiveArea('ai');
      diagnosticAreaActivated = true;
      final result = await BrowseItCloudSync.searchAi(
        clean,
        conversationId: _remoteConversationId,
      );
      if (!mounted || request != _requestId) return;

      final answer = result['answer']?.toString().trim() ?? '';
      if (answer.isEmpty) throw StateError('O OpenRouter não devolveu uma resposta válida.');
      final images = (result['images'] as List? ?? const <dynamic>[])
          .whereType<Map>()
          .take(100)
          .map((item) => Map<String, dynamic>.from(item))
          .toList(growable: false);
      final sources = (result['sources'] as List? ?? const <dynamic>[])
          .whereType<Map>()
          .take(50)
          .map((item) => Map<String, dynamic>.from(item))
          .toList(growable: false);

      _remoteConversationId = result['conversationId']?.toString() ?? _remoteConversationId;
      setState(() {
        _aiImages = images;
        _aiSources = sources;
        _messages.last.text = answer;
        _messages.last.isStreaming = false;
        _isLoading = false;
      });
      unawaited(_saveConversation());
      unawaited(BrowseItNotifications.aiResponse(clean, answer));
    } catch (error, stackTrace) {
      if (!mounted || request != _requestId) return;
      await DiagnosticsService.record(
        area: 'ai',
        title: 'Falha na geração de resposta OpenRouter',
        error: error,
        stackTrace: stackTrace,
        metadata: <String, Object?>{
          'provider': 'openrouter/free',
          'phase': 'request',
          'errorType': error.runtimeType.toString(),
        },
      );
      if (!mounted || request != _requestId) return;
      final message = error.toString().replaceFirst(RegExp(r'^(Bad state|Exception):\s*'), '');
      setState(() {
        _messages.last.text = message.isEmpty ? appText('answer_failed') : message;
        _messages.last.isStreaming = false;
        _isLoading = false;
      });
      unawaited(_saveConversation());
    } finally {
      if (diagnosticAreaActivated) {
        try {
          await DiagnosticsService.clearActiveArea('ai');
        } catch (_) {
          // A falha do serviço de diagnóstico não deve bloquear o chat.
        }
      }
    }
    if (mounted && request == _requestId) _scrollToBottom();
  }

  Widget _buildEmptyState(BuildContext context, {required double topPadding}) {
    return Padding(
      key: const ValueKey<String>('browseit-ai-empty'),
      padding: EdgeInsets.only(top: topPadding),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _BrowseItShimmerLogo(color: mainText(context), size: 112),
            const SizedBox(height: 14),
            Text(_browseItGreetingForNow(), textAlign: TextAlign.center, style: TextStyle(color: mainText(context), fontSize: 20, fontWeight: FontWeight.w400)),
          ]),
        ),
      ),
    );
  }

  Widget _buildUserBubble(BuildContext context, _AiChatMessage message) {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .75),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: pillColor(context),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(Theme.of(context).brightness == Brightness.dark ? .12 : .045), blurRadius: 10, offset: const Offset(0, 3))],
        ),
        child: SelectableText(message.text, style: TextStyle(color: mainText(context), fontSize: 14, height: 1.4)),
      ),
    );
  }

  Widget _messageAction(String asset, VoidCallback onTap, {bool selected = false}) {
    return _BrowseItMessageAction(
      asset: asset,
      selected: selected,
      onTap: onTap,
    );
  }

  Future<void> _regenerateAssistant(int index) async {
    if (_isLoading || index <= 0 || index >= _messages.length) return;
    final userIndex = index - 1;
    if (_messages[userIndex].role != _AiChatRole.user) return;
    final prompt = _messages[userIndex].text;
    setState(() {
      _messages.removeRange(userIndex, _messages.length);
      _messageLiked.removeWhere((key, _) => key >= userIndex);
      _messageDisliked.removeWhere((key, _) => key >= userIndex);
    });
    await _runSearch(prompt);
  }

  Widget _buildAssistantMessage(BuildContext context, _AiChatMessage message, int index) {
    final waiting = message.text.isEmpty && message.isStreaming;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 18),
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .92),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (waiting)
            Row(mainAxisSize: MainAxisSize.min, children: [const BrowseItLoader(size: 23, strokeWidth: 2.4), const SizedBox(width: 10), Text(appText('searching_answer'), style: TextStyle(color: mutedText(context), fontSize: 13))])
          else
            RichAiText(text: message.text, bodyTextStyle: TextStyle(color: mainText(context), fontSize: 15, height: 1.45)),
          if (!message.isStreaming && message.text.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(children: [
              _messageAction('thumbs_up', () => setState(() { final next = !(_messageLiked[index] ?? false); _messageLiked[index] = next; if (next) _messageDisliked[index] = false; }), selected: _messageLiked[index] ?? false),
              const SizedBox(width: 4),
              _messageAction('thumbs_down', () => setState(() { final next = !(_messageDisliked[index] ?? false); _messageDisliked[index] = next; if (next) _messageLiked[index] = false; }), selected: _messageDisliked[index] ?? false),
              const SizedBox(width: 4),
              _messageAction('copy', () => Clipboard.setData(ClipboardData(text: message.text))),
              const SizedBox(width: 4),
              _messageAction('refresh', () => unawaited(_regenerateAssistant(index))),
            ]),
          ],
        ]),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final color = mainText(context);
    Widget circleButton({required Widget icon, required String label, required VoidCallback onTap, GlobalKey? key}) {
      return Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          key: key,
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: settingsCardColor(context),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(Theme.of(context).brightness == Brightness.dark ? .18 : .08),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: icon,
          ),
        ),
      );
    }

    return Container(
      color: pageBg(context),
      padding: EdgeInsets.only(top: topInset + 6, bottom: 10, left: 16, right: 16),
      child: Row(children: [
        circleButton(
          label: 'Abrir conversas',
          onTap: () => unawaited(_openDrawer()),
          icon: AppSvgIcon('menu', size: 22, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(child: _buildAiTabs(context)),
        const SizedBox(width: 8),
        circleButton(
          key: _conversationMenuKey,
          label: 'Opções da conversa',
          onTap: () => unawaited(_showHeaderMenu()),
          icon: AppSvgIcon('more-vertical', size: 22, color: color),
        ),
      ]),
    );
  }

  Widget _buildAiTabs(BuildContext context) {
    const labels = <String>['Resposta', 'Imagens', 'Fontes'];
    return Container(
      height: 38,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: pillColor(context),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(children: [
        for (var index = 0; index < labels.length; index++)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (_activeAiTab != index) setState(() => _activeAiTab = index);
                if (index == 1 && _aiImages.isEmpty && !_isLoadingAiImages) {
                  unawaited(_loadAiImages());
                }
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 190),
                curve: Curves.easeOutCubic,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _activeAiTab == index ? settingsCardColor(context) : Colors.transparent,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  labels[index],
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  style: TextStyle(
                    color: _activeAiTab == index ? mainText(context) : mutedText(context),
                    fontSize: 10.5,
                    fontWeight: _activeAiTab == index ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }

  Future<void> _showHeaderMenu() async {
    final anchorContext = _conversationMenuKey.currentContext;
    final render = anchorContext?.findRenderObject();
    final overlay = Overlay.of(context);
    final overlayRender = overlay.context.findRenderObject();
    if (render is! RenderBox || !render.hasSize || overlayRender is! RenderBox || !overlayRender.hasSize) return;
    Offset anchor;
    try { anchor = render.localToGlobal(Offset.zero, ancestor: overlayRender); } catch (_) { return; }
    const popupWidth = 220.0;
    const popupHeight = 236.0;
    final left = (anchor.dx + render.size.width - popupWidth).clamp(8.0, (overlayRender.size.width - popupWidth - 8).clamp(8.0, double.infinity)).toDouble();
    final top = (anchor.dy + render.size.height + 6).clamp(8.0, (overlayRender.size.height - popupHeight - 8).clamp(8.0, double.infinity)).toDouble();
    final result = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Fechar menu',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (dialogContext, animation, secondaryAnimation) => Stack(children: [
        Positioned(
          left: left, top: top, width: popupWidth,
          child: Material(
            color: Colors.transparent,
            child: Container(
              decoration: BoxDecoration(color: popupSurfaceColor(dialogContext), borderRadius: BorderRadius.circular(22), border: Border.all(color: lineColor(dialogContext).withOpacity(.25)), boxShadow: [BoxShadow(color: Colors.black.withOpacity(Theme.of(dialogContext).brightness == Brightness.dark ? .45 : .15), blurRadius: 24, offset: const Offset(0, 8))]),
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
              _popupItem(dialogContext, 'new-chat', 'Nova conversa', 'new'),
              _popupItem(dialogContext, 'pin', _isCurrentConversationPinned ? 'Desafixar conversa' : 'Fixar conversa', 'pin', disabled: _messages.isEmpty),
              _popupItem(dialogContext, 'search', 'Buscar na conversa', 'search', disabled: _messages.isEmpty),
              _popupItem(dialogContext, 'share', 'Compartilhar', 'share', disabled: _messages.isEmpty),
                _popupItem(dialogContext, 'close', 'Fechar o chat', 'close'),
              ]),
            ),
          ),
        ),
      ]),
      transitionBuilder: (dialogContext, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
        return FadeTransition(opacity: curved, child: ScaleTransition(scale: Tween<double>(begin: .85, end: 1).animate(curved), alignment: Alignment.topRight, child: child));
      },
    );
    if (result != null && mounted) await _handleConversationMenu(result);
  }

  Widget _popupItem(BuildContext context, String icon, String label, String value, {bool disabled = false}) {
    final color = disabled ? mutedText(context).withOpacity(.4) : mainText(context);
    return InkWell(
      onTap: disabled
          ? null
          : () {
              HapticFeedback.lightImpact();
              Navigator.of(context).pop(value);
            },
      borderRadius: BorderRadius.circular(14),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 1, horizontal: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(14)),
        child: Row(
          children: [
            _chatActionIcon(icon, size: 18, color: color),
            const SizedBox(width: 10),
            Text(label, style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleSpeech({bool autoSubmit = false}) async {
    try {
      if (_speech.isListening) {
        await _speech.stop();
        if (mounted) setState(() => _isSpeechListening = false);
        return;
      }

      final available = await _speech.initialize(
        onStatus: (status) {
          if (!mounted) return;
          setState(() => _isSpeechListening = _speech.isListening);
        },
        onError: (error) {
          if (!mounted) return;
          setState(() => _isSpeechListening = false);
          showBrowseItSnackbar(context, 
            SnackBar(content: Text('Não foi possível usar o reconhecimento de voz: ${error.errorMsg}')),
          );
        },
      );
      if (!mounted) return;
      if (!available) {
        showBrowseItSnackbar(context, 
          const SnackBar(content: Text('O serviço de reconhecimento de voz não está disponível neste dispositivo.')),
        );
        return;
      }

      _speechAutoSubmit = autoSubmit;
      _speechBaseText = _controller.text.trim();
      await _speech.listen(onResult: (SpeechRecognitionResult result) {
        if (!mounted) return;
        final spoken = result.recognizedWords.trim();
        if (spoken.isEmpty) return;
        final nextText = _speechAutoSubmit
            ? spoken
            : <String>[_speechBaseText, spoken].where((value) => value.isNotEmpty).join(' ');
        _controller.value = TextEditingValue(
          text: nextText,
          selection: TextSelection.collapsed(offset: nextText.length),
        );
        setState(() => _isSpeechListening = _speech.isListening);
        if (result.finalResult && _speechAutoSubmit) {
          _speechAutoSubmit = false;
          unawaited(_speech.stop());
          _submit(nextText);
        }
      });
      if (mounted) setState(() => _isSpeechListening = _speech.isListening);
    } catch (error, stackTrace) {
      _speechAutoSubmit = false;
      if (mounted) setState(() => _isSpeechListening = false);
      unawaited(DiagnosticsService.record(
        area: 'ai',
        title: 'Falha no gesto de reconhecimento de voz',
        error: error,
        stackTrace: stackTrace,
        metadata: <String, Object?>{'gesture': 'composer_speech_button'},
      ));
      if (mounted) {
        showBrowseItSnackbar(context, 
          SnackBar(content: Text('Não foi possível iniciar o reconhecimento de voz: $error')),
        );
      }
    }
  }

  void _measureComposer() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final render = _composerKey.currentContext?.findRenderObject();
      if (render is! RenderBox || !render.hasSize) return;
      final next = render.size.height;
      if ((next - _composerHeight).abs() > 1) setState(() => _composerHeight = next);
    });
  }

  Widget _buildComposer(BuildContext context) {
    final hasText = _controller.text.trim().isNotEmpty;
    final focused = _inputFocus.hasFocus;
    final isExpanded = hasText || focused;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    _measureComposer();

    return Positioned(
      left: 0, right: 0, bottom: bottomInset,
      child: Container(
        key: _composerKey,
        padding: const EdgeInsets.fromLTRB(16, 28, 16, 0),
        decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [pageBg(context).withOpacity(0), pageBg(context)], stops: const [0, .45])),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 340),
            curve: Curves.easeOutCubic,
            constraints: BoxConstraints(minHeight: isExpanded ? 116 : 52, maxHeight: 220),
            decoration: BoxDecoration(
              color: inputBarTone(context),
              borderRadius: BorderRadius.circular(26),
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(isDark ? .28 : .10), blurRadius: 20, offset: const Offset(0, 6)),
                BoxShadow(color: Colors.black.withOpacity(isDark ? .14 : .04), blurRadius: 4, offset: const Offset(0, 1)),
              ],
            ),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                  reverse: true,
                  child: TextField(
                    controller: _controller,
                    focusNode: _inputFocus,
                    minLines: 1,
                    maxLines: null,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.send,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: _submit,
                    style: TextStyle(color: mainText(context), fontSize: 16.5, letterSpacing: .15, height: 1.35),
                    cursorColor: accentColor(context),
                    decoration: InputDecoration(hintText: 'Pergunte qualquer coisa aqui...', hintStyle: TextStyle(color: mutedText(context), fontSize: 16.5, letterSpacing: .15), border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, isDense: true, contentPadding: EdgeInsets.zero),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 12, 8),
                child: Row(children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _showComposerActions,
                    child: Container(
                      width: 36,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: settingsCardColor(context),
                        shape: BoxShape.circle,
                      ),
                      child: AppSvgIcon('plus', size: 20, color: mainText(context)),
                    ),
                  ),
                  const Spacer(),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _isLoading ? null : () => _toggleSpeech(),
                    child: Container(
                      width: 36,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _isSpeechListening ? pillColor(context) : settingsCardColor(context),
                        shape: BoxShape.circle,
                      ),
                      child: AppSvgIcon(
                        'microphone',
                        size: 22,
                        color: _isSpeechListening ? accentColor(context) : mutedText(context),
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _isLoading
                        ? _cancelCurrentGeneration
                        : (hasText ? () => _submit(_controller.text) : null),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      width: 36,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _isLoading
                            ? (isDark ? Colors.white : accentColor(context))
                            : hasText
                                ? accentColor(context)
                                : settingsCardColor(context),
                        shape: BoxShape.circle,
                      ),
                      child: AppSvgIcon(
                        _isLoading ? 'pause' : 'arrow-up',
                        size: _isLoading ? 16 : 20,
                        color: _isLoading
                            ? (isDark ? accentColor(context) : Colors.white)
                            : hasText
                                ? Colors.white
                                : mutedText(context).withOpacity(.45),
                      ),
                    ),
                  ),
                ]),
              ),
            ]),
          ),
          SizedBox(height: (bottomInset > 0 ? 8 : safeBottom + 6)),
        ]),
      ),
    );
  }

  Future<void> _loadAiImages() async {
    final query = _latestSearchQuery.trim();
    if (query.isEmpty || _isLoadingAiImages || _aiImages.isNotEmpty) return;
    final request = _requestId;
    setState(() {
      _isLoadingAiImages = true;
      _aiImagesError = null;
    });
    try {
      final images = await BrowseItCloudSync.searchAiImages(
        query,
        conversationId: _remoteConversationId,
      );
      if (!mounted || request != _requestId || query != _latestSearchQuery) return;
      setState(() {
        _aiImages = images.take(100).toList(growable: false);
        _isLoadingAiImages = false;
      });
      unawaited(_saveConversation());
    } catch (error) {
      if (!mounted || request != _requestId) return;
      setState(() {
        _aiImagesError = error.toString().replaceFirst(RegExp(r'^(Bad state|Exception):\s*'), '');
        _isLoadingAiImages = false;
      });
    }
  }

  Widget _buildAiImages(BuildContext context, double headerHeight, double bottomPadding) {
    if (_isLoadingAiImages) {
      return Center(
        child: Padding(
          padding: EdgeInsets.fromLTRB(28, headerHeight, 28, bottomPadding),
          child: const CircularProgressIndicator(strokeWidth: 2.2),
        ),
      );
    }
    if (_aiImagesError != null) {
      return Center(
        child: Padding(
          padding: EdgeInsets.fromLTRB(28, headerHeight, 28, bottomPadding),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_aiImagesError!, textAlign: TextAlign.center, style: TextStyle(color: mutedText(context), fontSize: 13)),
            const SizedBox(height: 12),
            TextButton(onPressed: () => unawaited(_loadAiImages()), child: const Text('Tentar novamente')),
          ]),
        ),
      );
    }
    if (_aiImages.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.fromLTRB(28, headerHeight, 28, bottomPadding),
          child: Text(
            'Não foram encontradas imagens nesta pesquisa.',
            textAlign: TextAlign.center,
            style: TextStyle(color: mutedText(context), fontSize: 13),
          ),
        ),
      );
    }
    return GridView.builder(
      padding: EdgeInsets.fromLTRB(14, headerHeight, 14, bottomPadding),
      itemCount: _aiImages.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.12,
      ),
      itemBuilder: (context, index) {
        final item = _aiImages[index];
        final imageUrl = item['imageUrl']?.toString() ?? item['image_url']?.toString() ?? '';
        final target = item['link']?.toString() ?? item['source']?.toString() ?? imageUrl;
        return GestureDetector(
          onTap: target.isEmpty ? null : () => openOrbitTab(context, target, title: item['title']?.toString() ?? 'Imagem'),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: Stack(fit: StackFit.expand, children: [
              if (imageUrl.isNotEmpty)
                Image.network(
                  imageUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    color: settingsCardColor(context),
                    alignment: Alignment.center,
                    child: AppSvgIcon('gallery', color: mutedText(context), size: 28),
                  ),
                )
              else
                ColoredBox(color: settingsCardColor(context)),
              Align(
                alignment: Alignment.bottomCenter,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  color: Colors.black.withOpacity(.55),
                  child: Text(
                    item['title']?.toString() ?? item['source']?.toString() ?? 'Imagem',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ]),
          ),
        );
      },
    );
  }

  Widget _buildAiSources(BuildContext context, double headerHeight, double bottomPadding) {
    if (_aiSources.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.fromLTRB(28, headerHeight, 28, bottomPadding),
          child: Text(
            'Não foram encontradas fontes nesta pesquisa.',
            textAlign: TextAlign.center,
            style: TextStyle(color: mutedText(context), fontSize: 13),
          ),
        ),
      );
    }
    return ListView.separated(
      padding: EdgeInsets.fromLTRB(15, headerHeight, 15, bottomPadding),
      itemCount: _aiSources.length,
      separatorBuilder: (_, __) => const SizedBox(height: 9),
      itemBuilder: (context, index) {
        final source = _aiSources[index];
        final url = source['link']?.toString() ?? source['url']?.toString() ?? '';
        final title = source['title']?.toString() ?? url;
        return GestureDetector(
          onTap: url.isEmpty ? null : () => openOrbitTab(context, url, title: title),
          child: Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(15)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(context), fontSize: 12.5, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(source['snippet']?.toString() ?? source['description']?.toString() ?? url, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: mutedText(context), fontSize: 11.5, height: 1.4)),
              if (url.isNotEmpty) ...[
                const SizedBox(height: 7),
                Text(Uri.tryParse(url)?.host ?? url, style: TextStyle(color: accentColor(context), fontSize: 10.5, fontWeight: FontWeight.w700)),
              ],
            ]),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final headerHeight = topInset + 6 + 40 + 10 + 12;
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final drawerWidth = MediaQuery.sizeOf(context).width;

    final bodyContent = Stack(children: [
      Positioned.fill(
        child: _activeAiTab == 1
            ? _buildAiImages(context, headerHeight, _composerHeight + keyboardInset + 16)
            : _activeAiTab == 2
                ? _buildAiSources(context, headerHeight, _composerHeight + keyboardInset + 16)
                : _messages.isEmpty
                    ? _buildEmptyState(context, topPadding: headerHeight)
                    : ListView.separated(
                        controller: _scrollController,
                        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                        padding: EdgeInsets.fromLTRB(16, headerHeight, 16, _composerHeight + keyboardInset + 12),
                        itemCount: _messages.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 0),
                        itemBuilder: (context, index) {
                          final message = _messages[index];
                          return RepaintBoundary(child: message.role == _AiChatRole.user ? _buildUserBubble(context, message) : _buildAssistantMessage(context, message, index));
                        },
                      ),
      ),
      _buildComposer(context),
      Positioned(top: 0, left: 0, right: 0, child: _buildTopBar(context)),
      if (_activeAiTab == 0 && _messages.length > 3)
        Positioned(
          right: 16, bottom: _composerHeight + keyboardInset + 12,
          child: _NexaPressable(
            onTap: () => _scrollToBottom(), scale: .90,
            child: Container(width: 44, height: 44, alignment: Alignment.center, decoration: BoxDecoration(color: settingsCardColor(context), shape: BoxShape.circle, boxShadow: [BoxShadow(color: Colors.black.withOpacity(.12), blurRadius: 14, offset: const Offset(0, 4))]), child: AppSvgIcon('arrow-down', size: 18, color: mainText(context))),
          ),
        ),
    ]);

    return AnimatedBuilder(
      animation: _drawerController,
      builder: (context, _) {
        final drawerOpen = _drawerController.value > .01;
        return PopScope(
          canPop: !drawerOpen,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop && drawerOpen) unawaited(_closeDrawer());
          },
          child: Scaffold(
            resizeToAvoidBottomInset: false,
            backgroundColor: pageBg(context),
            body: Stack(children: [
        GestureDetector(
          behavior: HitTestBehavior.deferToChild,
          onHorizontalDragStart: (_) => _drawerController.stop(),
          onHorizontalDragUpdate: _updateDrawerDrag,
          onHorizontalDragEnd: _settleDrawerDrag,
          child: AnimatedBuilder(
            animation: _drawerController,
            builder: (context, child) => Transform.translate(offset: Offset(drawerWidth * .25 * _drawerController.value, 0), child: child),
            child: bodyContent,
          ),
        ),
        AnimatedBuilder(
          animation: _drawerController,
          builder: (context, _) {
            final t = _drawerController.value;
            return Positioned.fill(
              child: IgnorePointer(
                ignoring: t < .01,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _closeDrawer,
                  onHorizontalDragStart: (_) => _drawerController.stop(),
                  onHorizontalDragUpdate: _updateDrawerDrag,
                  onHorizontalDragEnd: _settleDrawerDrag,
                  child: ColoredBox(color: Colors.black.withOpacity(.30 * t)),
                ),
              ),
            );
          },
        ),
        Positioned(
          top: 0, bottom: 0, left: 0, width: drawerWidth,
          child: AnimatedBuilder(
            animation: _drawerController,
            builder: (context, child) => Transform.translate(offset: Offset(-drawerWidth * (1 - _drawerController.value), 0), child: child),
            child: GestureDetector(
              onHorizontalDragStart: (_) => _drawerController.stop(),
              onHorizontalDragUpdate: _updateDrawerDrag,
              onHorizontalDragEnd: _settleDrawerDrag,
              child: _buildDrawer(context),
            ),
          ),
        ),
            ]),
          ),
        );
      },
    );
  }

}





class _BrowseItDrawerQuickAction extends StatefulWidget {
  const _BrowseItDrawerQuickAction({
    required this.label,
    required this.onTap,
    required this.icon,
  });

  final String label;
  final FutureOr<void> Function() onTap;
  final Widget icon;

  @override
  State<_BrowseItDrawerQuickAction> createState() =>
      _BrowseItDrawerQuickActionState();
}

class _BrowseItDrawerQuickActionState extends State<_BrowseItDrawerQuickAction> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (mounted && _pressed != value) setState(() => _pressed = value);
  }

  Future<void> _invokeTap() async {
    if (!mounted) return;
    try {
      HapticFeedback.lightImpact();
      await widget.onTap();
    } catch (error, stackTrace) {
      unawaited(DiagnosticsService.record(
        area: 'ai',
        title: 'Falha ao abrir uma ação do drawer',
        error: error,
        stackTrace: stackTrace,
        metadata: <String, Object?>{'gesture': 'drawer_quick_action', 'label': widget.label},
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapCancel: () => _setPressed(false),
      onTapUp: (_) => _setPressed(false),
      onTap: () => unawaited(_invokeTap()),
      child: AnimatedScale(
        scale: _pressed ? .95 : 1,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: AspectRatio(
          aspectRatio: 1,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            curve: Curves.easeOut,
            decoration: BoxDecoration(
              color: _pressed ? pillColor(context) : settingsCardColor(context),
              borderRadius: BorderRadius.circular(18),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                widget.icon,
                const SizedBox(height: 8),
                Text(
                  widget.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: mainText(context),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    height: 1.15,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BrowseItMessageAction extends StatefulWidget {
  const _BrowseItMessageAction({
    required this.asset,
    required this.onTap,
    this.selected = false,
  });

  final String asset;
  final VoidCallback onTap;
  final bool selected;

  @override
  State<_BrowseItMessageAction> createState() => _BrowseItMessageActionState();
}

class _BrowseItMessageActionState extends State<_BrowseItMessageAction> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (mounted && _pressed != value) setState(() => _pressed = value);
  }

  Future<void> _invokeTap() async {
    if (!mounted) return;
    try {
      await Future<void>.sync(widget.onTap);
    } catch (error, stackTrace) {
      unawaited(DiagnosticsService.record(
        area: 'ai',
        title: 'Falha numa ação da mensagem da IA',
        error: error,
        stackTrace: stackTrace,
        metadata: <String, Object?>{'gesture': 'assistant_message_action', 'asset': widget.asset},
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = mutedText(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapCancel: () => _setPressed(false),
      onTapUp: (_) => _setPressed(false),
      onTap: () => unawaited(_invokeTap()),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _pressed ? pillColor(context) : Colors.transparent,
          shape: BoxShape.circle,
        ),
        child: _iconForAction(widget.asset, color),
      ),
    );
  }

  Widget _iconForAction(String name, Color color) {
    final solarName = switch (name) {
      'thumbs_up' => 'heart',
      'thumbs_down' => 'heart-filled',
      _ => name,
    };
    return AppSvgIcon(solarName, size: 16, color: color);
  }

}

class _BrowseItConversationTile extends StatefulWidget {
  const _BrowseItConversationTile({
    required this.title,
    required this.timeLabel,
    required this.active,
    required this.onTap,
    required this.onLongPress,
  });

  final String title;
  final String timeLabel;
  final bool active;
  final Future<void> Function() onTap;
  final Future<void> Function() onLongPress;

  @override
  State<_BrowseItConversationTile> createState() =>
      _BrowseItConversationTileState();
}

class _BrowseItConversationTileState extends State<_BrowseItConversationTile> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (mounted && _pressed != value) setState(() => _pressed = value);
  }

  Future<void> _invoke(Future<void> Function() action, String gesture) async {
    if (!mounted) return;
    try {
      await action();
    } catch (error, stackTrace) {
      unawaited(DiagnosticsService.record(
        area: 'ai',
        title: 'Falha ao interagir com uma conversa guardada',
        error: error,
        stackTrace: stackTrace,
        metadata: <String, Object?>{'gesture': gesture},
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color background;
    if (widget.active) {
      background = isDark ? pillColor(context) : accentColor(context).withOpacity(.10);
    } else if (_pressed) {
      background = isDark ? softColor(context) : settingsCardColor(context);
    } else {
      background = Colors.transparent;
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapCancel: () => _setPressed(false),
      onTapUp: (_) => _setPressed(false),
      onTap: () {
        HapticFeedback.lightImpact();
        unawaited(_invoke(widget.onTap, 'tap'));
      },
      onLongPress: () {
        HapticFeedback.lightImpact();
        unawaited(_invoke(widget.onLongPress, 'long_press'));
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SelectionContainer.disabled(
              child: Text(
                widget.title,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: mainText(context),
                  fontSize: 15,
                  fontWeight: widget.active ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            if (widget.timeLabel.isNotEmpty) ...[
              const SizedBox(height: 3),
              SelectionContainer.disabled(
                child: Text(
                  widget.timeLabel,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: mutedText(context),
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BrowseItDrawerSkeleton extends StatelessWidget {
  const _BrowseItDrawerSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Row(children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              const Expanded(child: _BrowseItShimmerBox(height: 112, radius: 18, delayMs: 0)),
            ],
          ]),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: _BrowseItShimmerBox(width: 110, height: 12, radius: 6, delayMs: 160),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          child: SizedBox(
            height: 40,
            child: Row(children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                const _BrowseItShimmerBox(width: 39.2, height: 39.2, radius: 20, delayMs: 180),
              ],
            ]),
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: _BrowseItShimmerBox(width: 140, height: 12, radius: 6, delayMs: 360),
        ),
        for (var i = 0; i < 3; i++)
          _BrowseItSkeletonConversation(delayMs: 400 + i * 70),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 18, 16, 10),
          child: _BrowseItShimmerBox(width: 160, height: 12, radius: 6, delayMs: 640),
        ),
        for (var i = 0; i < 4; i++)
          _BrowseItSkeletonConversation(delayMs: 680 + i * 70),
      ],
    );
  }
}

class _BrowseItSkeletonConversation extends StatelessWidget {
  const _BrowseItSkeletonConversation({required this.delayMs});
  final int delayMs;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _BrowseItShimmerBox(width: double.infinity, height: 15, radius: 7, delayMs: delayMs),
        const SizedBox(height: 6),
        _BrowseItShimmerBox(width: 60, height: 11, radius: 6, delayMs: delayMs + 40),
      ]),
    );
  }
}

class _BrowseItShimmerBox extends StatefulWidget {
  const _BrowseItShimmerBox({
    this.width,
    required this.height,
    required this.radius,
    required this.delayMs,
  });

  final double? width;
  final double height;
  final double radius;
  final int delayMs;

  @override
  State<_BrowseItShimmerBox> createState() => _BrowseItShimmerBoxState();
}

class _BrowseItShimmerBoxState extends State<_BrowseItShimmerBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    Future<void>.delayed(Duration(milliseconds: widget.delayMs), () {
      if (mounted) _controller.repeat(reverse: true);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? Colors.white.withOpacity(.06) : Colors.black.withOpacity(.05);
    final highlight = dark ? Colors.white.withOpacity(.11) : Colors.black.withOpacity(.09);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: Color.lerp(base, highlight, Curves.easeInOut.transform(_controller.value)),
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}

class _DrawerStaggeredItem extends StatefulWidget {
  const _DrawerStaggeredItem({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<_DrawerStaggeredItem> createState() => _DrawerStaggeredItemState();
}

class _DrawerStaggeredItemState extends State<_DrawerStaggeredItem> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 260));
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _slide = Tween<Offset>(begin: const Offset(0, .08), end: Offset.zero).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    final delay = Duration(milliseconds: (widget.index * 28).clamp(0, 260));
    Future.delayed(delay, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(opacity: _fade, child: SlideTransition(position: _slide, child: widget.child));
}

class _NexaPressable extends StatefulWidget {
  const _NexaPressable({super.key, required this.child, this.onTap, this.onLongPress, this.scale = .92});
  final Widget child;
  final FutureOr<void> Function()? onTap;
  final FutureOr<void> Function()? onLongPress;
  final double scale;

  @override
  State<_NexaPressable> createState() => _NexaPressableState();
}

class _NexaPressableState extends State<_NexaPressable> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (mounted && _pressed != value) setState(() => _pressed = value);
  }

  Future<void> _invoke(FutureOr<void> Function()? action, String gesture) async {
    if (action == null || !mounted) return;
    try {
      await action();
    } catch (error, stackTrace) {
      // Gesture callbacks are isolated so a failed navigation or async action
      // is recorded with a useful control label instead of becoming an
      // unhandled exception inside GestureBinding.
      unawaited(DiagnosticsService.record(
        area: 'ai',
        title: 'Falha numa ação do chat',
        error: error,
        stackTrace: stackTrace,
        metadata: <String, Object?>{'gesture': gesture},
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => _setPressed(true) : null,
      onTapUp: enabled ? (_) => _setPressed(false) : null,
      onTapCancel: enabled ? () => _setPressed(false) : null,
      onTap: widget.onTap == null ? null : () => unawaited(_invoke(widget.onTap, 'tap')),
      onLongPress: widget.onLongPress == null ? null : () => unawaited(_invoke(widget.onLongPress, 'long_press')),
      child: AnimatedScale(
        scale: _pressed ? widget.scale : 1,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

class _NexaTextAction extends StatelessWidget {
  const _NexaTextAction({required this.label, required this.onTap, this.primary = false, this.danger = false});
  final String label;
  final VoidCallback onTap;
  final bool primary;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foreground = danger ? Theme.of(context).colorScheme.error : (primary ? (isDark ? Colors.black : Colors.white) : mainText(context));
    final background = primary ? (isDark ? Colors.white : accentColor(context)) : (danger ? Theme.of(context).colorScheme.error.withOpacity(.10) : pillColor(context));
    return _NexaPressable(
      onTap: onTap,
      scale: .97,
      child: Container(height: 46, alignment: Alignment.center, decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(14)), child: Text(label, style: TextStyle(color: foreground, fontSize: 14, fontWeight: FontWeight.w700))),
    );
  }
}

class _BrowseItShimmerLogo extends StatefulWidget {
  const _BrowseItShimmerLogo({required this.color, required this.size});
  final Color color;
  final double size;
  @override
  State<_BrowseItShimmerLogo> createState() => _BrowseItShimmerLogoState();
}

class _BrowseItShimmerLogoState extends State<_BrowseItShimmerLogo> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();
  }
  @override
  void dispose() { _controller.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final logo = SvgPicture.asset('assets/images/logo.svg', width: widget.size, height: widget.size, colorFilter: ColorFilter.mode(widget.color, BlendMode.srcIn));
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (bounds) {
          final shift = (_controller.value * 2 - 1) * bounds.width * 1.5;
          return LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, colors: [widget.color.withOpacity(0), widget.color.withOpacity(0), widget.color.withOpacity(.55), widget.color.withOpacity(0), widget.color.withOpacity(0)], stops: const [0, .35, .5, .65, 1]).createShader(bounds.shift(Offset(shift, 0)));
        },
        child: logo,
      ),
    );
  }
}


String _browseItGreetingForNow() {
  final now = DateTime.now();
  final hour = now.hour;
  final weekday = now.weekday;
  List<String> pool;

  if (hour < 5) {
    pool = [
      'Ainda acordado pela madrugada, vamos nessa!',
      'A esta hora? Respeito. O que criamos?',
      'Madrugada produtiva. Diz o que precisas.',
      'A cidade dorme, nós trabalhamos.',
      'Silêncio lá fora, ideias aqui dentro.',
    ];
  } else if (hour < 12) {
    pool = [
      'Bom dia! O que vamos criar hoje?',
      'Café pronto? Vamos a isto.',
      'Manhã fresca, ideias novas.',
      'Bom dia! Por onde começamos?',
      'Começar o dia com o pé direito.',
    ];
  } else if (hour < 14) {
    pool = [
      'Boa tarde! Já almoçaste? Vamos trabalhar.',
      'Meio do dia, meio do caminho.',
      'Boa tarde! O que temos para hoje?',
    ];
  } else if (hour < 19) {
    pool = [
      'Boa tarde! Em que estamos a trabalhar?',
      'A tarde é longa, o tempo é curto. Vamos lá.',
      'Boa tarde! Diz o que precisas.',
      'A meio da tarde, cheio de ideias?',
    ];
  } else if (hour < 23) {
    pool = [
      'Boa noite! Vamos fechar o dia com chave de ouro.',
      'Boa noite! O que criamos agora?',
      'A noite é jovem, as ideias também.',
      'Boa noite! Diz-me o que tens em mente.',
    ];
  } else {
    pool = [
      'É tarde, mas as boas ideias não têm hora.',
      'Quase meia-noite e ainda a criar. Adoro.',
      'Última hora do dia, primeira boa ideia.',
    ];
  }

  if (weekday == DateTime.friday && hour >= 16) {
    pool = [...pool, 'Sexta à tarde! Vamos fechar isto com estilo.'];
  }
  if (weekday == DateTime.saturday || weekday == DateTime.sunday) {
    pool = [...pool, 'Fim de semana e continuas a criar? Isso é dedicação.'];
  }
  if (now.month == 1 && now.day == 1) {
    pool = ['Feliz Ano Novo! Vamos começar bem.'];
  }
  if (now.month == 12 && now.day == 25) {
    pool = ['Feliz Natal! O que vamos criar hoje?'];
  }

  final seed = now.year * 100000 + now.month * 1000 + now.day * 24 + hour;
  return pool[seed % pool.length];
}
