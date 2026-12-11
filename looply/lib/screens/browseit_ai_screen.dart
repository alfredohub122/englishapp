import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:material_ui/material_ui.dart';


import '../localization.dart';
import '../models.dart';
import '../theme.dart';
import '../services/local_ai_models_service.dart';
import '../services/diagnostics_service.dart';
import '../widgets/material_symbols.dart';
import '../widgets/rich_ai_text.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/looply_loader.dart';
import '../shell/slide_up_push_route.dart';
import 'settings_screen.dart';
import 'documents_screen.dart';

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

class _BrowseItAiScreenState extends State<BrowseItAiScreen> {
  late final TextEditingController _controller;
  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _isSpeechListening = false;
  bool _speechAutoSubmit = false;
  String _speechBaseText = '';
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  late Future<List<Map<String, dynamic>>> _historyFuture;
  String? _currentConversationId;
  bool _isCurrentConversationPinned = false;
  final List<_AiChatMessage> _messages = <_AiChatMessage>[];
  final ScrollController _scrollController = ScrollController();
  bool _isLoading = false;
  int _requestId = 0;
  final StringBuffer _streamBuffer = StringBuffer();
  Timer? _streamUpdateTimer;
  static const String _historyKey = 'browseit_ai_chat_history_v1';

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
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
    unawaited(LocalAiModelsService.stopGeneration(unload: true));
    _requestId++;
    _streamUpdateTimer?.cancel();
    _streamBuffer.clear();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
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
    if (_isLoading) {
      await LocalAiModelsService.stopGeneration();
      if (LocalAiModelsService.isGenerating) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('A IA ainda está a parar a resposta anterior. Tenta novamente dentro de alguns segundos.')));
        return;
      }
    }
    _requestId++;
    _streamUpdateTimer?.cancel();
    _streamUpdateTimer = null;
    _streamBuffer.clear();
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    _controller.clear();
    setState(() {
      _messages.clear();
      _isLoading = false;
    });
    _currentConversationId = null;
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
      final snapshot = <String, Object>{
        'id': _currentConversationId!,
        'title': (entries.firstWhere((m) => m.role == _AiChatRole.user, orElse: () => entries.first).text).trim(),
        'updatedAt': DateTime.now().toIso8601String(),
        'pinned': _isCurrentConversationPinned,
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
    if (_isLoading) {
      await LocalAiModelsService.stopGeneration();
      if (LocalAiModelsService.isGenerating || !mounted) return;
    }
    final rawMessages = item['messages'];
    if (rawMessages is! List) return;
    _requestId++;
    _streamUpdateTimer?.cancel();
    _streamUpdateTimer = null;
    _streamBuffer.clear();
    setState(() {
      _messages
        ..clear()
        ..addAll(rawMessages.whereType<Map>().map((message) => _AiChatMessage(
          role: message['role'] == 'assistant' ? _AiChatRole.assistant : _AiChatRole.user,
          text: message['text']?.toString() ?? '',
        )));
      _isLoading = false;
    });
    _currentConversationId = item['id']?.toString();
    _isCurrentConversationPinned = item['pinned'] == true;
    _scaffoldKey.currentState?.closeDrawer();
    _scrollToBottom();
  }

  Future<void> _togglePinnedConversation() async {
    if (_messages.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ainda não existe uma conversa para fixar.')));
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
    if (_messages.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Esta conversa ainda não tem mensagens.')));
      return;
    }
    final searchController = TextEditingController();
    final query = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: popupSurfaceColor(dialogContext),
        surfaceTintColor: Colors.transparent,
        title: Text('Buscar na conversa', style: TextStyle(color: mainText(dialogContext))),
        content: TextField(
          controller: searchController,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
          style: TextStyle(color: mainText(dialogContext)),
          decoration: InputDecoration(hintText: 'Pesquisar mensagem', hintStyle: TextStyle(color: mutedText(dialogContext))),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(searchController.text), child: const Text('Buscar')),
        ],
      ),
    );
    searchController.dispose();
    if (query == null || query.trim().isEmpty || !mounted) return;
    final needle = query.trim().toLowerCase();
    final matches = _messages.where((message) => message.text.toLowerCase().contains(needle)).toList(growable: false);
    if (matches.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Não foram encontradas mensagens com esse texto.')));
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: popupSurfaceColor(dialogContext),
        surfaceTintColor: Colors.transparent,
        title: Text('${matches.length} resultado(s)', style: TextStyle(color: mainText(dialogContext))),
        content: SizedBox(
          width: 360,
          height: 300,
          child: ListView.separated(
            itemCount: matches.length,
            separatorBuilder: (_, __) => Divider(color: lineColor(dialogContext)),
            itemBuilder: (context, index) => Text(matches[index].text, style: TextStyle(color: mainText(context), fontSize: 13, height: 1.4)),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Fechar'))],
      ),
    );
  }

  Future<void> _shareConversation() async {
    if (_messages.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ainda não existe uma conversa para partilhar.')));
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

  void _openDrawerPage(Widget page) {
    _scaffoldKey.currentState?.closeDrawer();
    Navigator.of(context).push<void>(BrowseItSlideUpRoute<void>(builder: (_) => page));
  }

  Widget _drawerAction(BuildContext context, String icon, String label, VoidCallback onTap) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 21, vertical: 15),
          child: Row(children: [
            AppSvgIcon(icon, size: 24, color: mainText(context)),
            const SizedBox(width: 18),
            Text(label, style: TextStyle(color: mainText(context), fontSize: 15.5, fontWeight: FontWeight.w500)),
          ]),
        ),
      ),
    );
  }

  Widget _drawerConversationTile(BuildContext context, Map<String, dynamic> item) {
    final id = item['id']?.toString();
    final title = item['title']?.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    final selected = id != null && id == _currentConversationId;
    final pinned = item['pinned'] == true;
    return Material(
      color: selected ? pillColor(context).withOpacity(.75) : Colors.transparent,
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: () => unawaited(_openSavedConversation(item)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
          child: Row(children: [
            Expanded(child: Text(title == null || title.isEmpty ? 'Conversa' : title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(context), fontSize: 13.5, fontWeight: selected ? FontWeight.w700 : FontWeight.w500))),
            if (pinned) ...[
              const SizedBox(width: 8),
              AppSvgIcon('pin', size: 24, color: mutedText(context)),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _buildDrawer(BuildContext context) {
    final drawerWidth = (MediaQuery.sizeOf(context).width * .84).clamp(280.0, 380.0).toDouble();
    return Drawer(
      width: drawerWidth,
      backgroundColor: popupSurfaceColor(context),
      surfaceTintColor: Colors.transparent,
      child: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 22, 18, 17),
            child: Row(children: [
              Expanded(child: Text('BrowseIt AI', style: TextStyle(color: mainText(context), fontSize: 25, fontWeight: FontWeight.w700, letterSpacing: -.5))),
              IconButton(onPressed: () => _scaffoldKey.currentState?.closeDrawer(), icon: AppSvgIcon('close', size: 24, color: mutedText(context))),
            ]),
          ),
          _drawerAction(context, 'settings', 'Personalizar', () => _openDrawerPage(const SettingsScreen())),
          _drawerAction(context, 'folder-open', 'Biblioteca', () => _openDrawerPage(const DocumentsScreen())),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 27, 20, 10),
            child: Text('Chats', style: TextStyle(color: mutedText(context), fontSize: 13, fontWeight: FontWeight.w700)),
          ),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _historyFuture,
              builder: (context, snapshot) {
                final items = snapshot.data ?? const <Map<String, dynamic>>[];
                if (snapshot.connectionState == ConnectionState.waiting && items.isEmpty) {
                  return const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)));
                }
                if (items.isEmpty) {
                  return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('As tuas conversas aparecerão aqui.', textAlign: TextAlign.center, style: TextStyle(color: mutedText(context), fontSize: 13))));
                }
                final pinned = items.where((item) => item['pinned'] == true).toList(growable: false);
                final recent = items.where((item) => item['pinned'] != true).toList(growable: false);
                return ListView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), children: [
                  if (pinned.isNotEmpty) ...[
                    Padding(padding: const EdgeInsets.fromLTRB(9, 3, 9, 8), child: Text('Fixados', style: TextStyle(color: mutedText(context), fontSize: 11.5, fontWeight: FontWeight.w700))),
                    ...pinned.map((item) => _drawerConversationTile(context, item)),
                    const SizedBox(height: 18),
                  ],
                  if (recent.isNotEmpty) ...[
                    if (pinned.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(9, 3, 9, 8), child: Text('Recentes', style: TextStyle(color: mutedText(context), fontSize: 11.5, fontWeight: FontWeight.w700))),
                    ...recent.map((item) => _drawerConversationTile(context, item)),
                  ],
                ]);
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
            child: FilledButton.icon(
              onPressed: () {
                _scaffoldKey.currentState?.closeDrawer();
                unawaited(_startNewConversation());
              },
              icon: AppSvgIcon('new-chat', size: 24, color: Colors.white),
              label: const Text('Nova conversa'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), shape: const StadiumBorder()),
            ),
          ),
        ]),
      ),
    );
  }

  Future<void> _showComposerActions() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: popupSurfaceColor(context),
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: AppSvgIcon('folder-open', size: 24, color: mainText(sheetContext)), title: Text('Biblioteca', style: TextStyle(color: mainText(sheetContext))), onTap: () => Navigator.pop(sheetContext, 'library')),
          ListTile(leading: AppSvgIcon('settings', size: 24, color: mainText(sheetContext)), title: Text('Personalizar', style: TextStyle(color: mainText(sheetContext))), onTap: () => Navigator.pop(sheetContext, 'settings')),
        ]),
      ),
    );
    if (!mounted || action == null) return;
    _openDrawerPage(action == 'library' ? const DocumentsScreen() : const SettingsScreen());
  }

  void _queueStreamToken(String token, int request) {
    if (!mounted || request != _requestId || token.isEmpty) return;
    _streamBuffer.write(token);
    _streamUpdateTimer ??= Timer(const Duration(milliseconds: 40), () {
      _streamUpdateTimer = null;
      if (!mounted || request != _requestId) {
        _streamBuffer.clear();
        return;
      }
      final chunk = _streamBuffer.toString();
      _streamBuffer.clear();
      if (chunk.isNotEmpty && _messages.isNotEmpty) {
        setState(() => _messages.last.text += chunk);
        // Keep the list anchored without launching a new animation for every
        // stream batch; this reduces layout work on low-memory Android phones.
        _scrollToBottom(animate: false);
      }
    });
  }

  void _flushStreamTokens(int request) {
    _streamUpdateTimer?.cancel();
    _streamUpdateTimer = null;
    if (!mounted || request != _requestId) {
      _streamBuffer.clear();
      return;
    }
    final chunk = _streamBuffer.toString();
    _streamBuffer.clear();
    if (chunk.isNotEmpty && _messages.isNotEmpty) {
      setState(() => _messages.last.text += chunk);
    }
  }

  Future<void> _runSearch(String query) async {
    if (_isLoading || !mounted) return;
    final clean = query.trim();
    if (clean.isEmpty || !mounted) return;
    final request = ++_requestId;
    _streamUpdateTimer?.cancel();
    _streamUpdateTimer = null;
    _streamBuffer.clear();

    setState(() {
      _messages.add(_AiChatMessage(role: _AiChatRole.user, text: clean));
      _messages.add(_AiChatMessage(role: _AiChatRole.assistant, text: '', isStreaming: true));
      _isLoading = true;
    });
    _scrollToBottom();

    await DiagnosticsService.setActiveArea('ai');
    try {
      await LocalAiModelsService.restoreSelected();
      final localModelId = LocalAiModelsService.activeModelId.value;
      if (localModelId == null) {
        throw StateError('Para usar a IA, abre Definições > Modelos de IA, descarrega um modelo e seleciona-o. As perguntas ficam no dispositivo.');
      }
      final previousMessages = _messages.length > 2
          ? _messages.sublist(0, _messages.length - 2)
          : const <_AiChatMessage>[];
      final conversation = previousMessages
          .where((message) => !message.isStreaming && message.text.trim().isNotEmpty)
          .map((message) => <String, String>{
                'role': message.role == _AiChatRole.assistant ? 'assistant' : 'user',
                'content': message.text,
              })
          .toList(growable: false);
      final answer = await LocalAiModelsService.generate(
        clean,
        conversation: conversation,
        onToken: (token) => _queueStreamToken(token, request),
      );
      if (!mounted || request != _requestId) return;
      _flushStreamTokens(request);
      setState(() {
        _messages.last.text = answer;
        _messages.last.isStreaming = false;
        _isLoading = false;
      });
      unawaited(_saveConversation());
    } catch (error, stackTrace) {
      await DiagnosticsService.record(
        area: 'ai',
        title: 'Falha na geração de resposta',
        error: error,
        stackTrace: stackTrace,
        metadata: <String, Object?>{
          'activeModelId': LocalAiModelsService.activeModelId.value ?? 'none',
          'generationInProgress': LocalAiModelsService.isGenerating,
          'phase': 'load-or-inference',
        },
      );
      if (!mounted || request != _requestId) return;
      _flushStreamTokens(request);
      final message = error.toString().replaceFirst(RegExp(r'^(Bad state|Exception):\s*'), '');
      setState(() {
        final partial = _messages.last.text.trim();
        if (partial.isNotEmpty) {
          _messages.last.text = '$partial\n\n[Resposta interrompida: ${message.isEmpty ? appText('answer_failed') : message}]';
        } else {
          _messages.last.text = message.isEmpty ? appText('answer_failed') : message;
        }
        _messages.last.isStreaming = false;
        _isLoading = false;
      });
      unawaited(_saveConversation());
    } finally {
      await DiagnosticsService.clearActiveArea('ai');
    }
    _scrollToBottom();
  }

  Widget _buildEmptyState(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ringColor = isDark ? const Color(0xFFA8A8A8) : const Color(0xFFD4D7DB);
    return Center(
      key: const ValueKey<String>('browseit-ai-empty'),
      child: SizedBox(
        width: 212,
        height: 212,
        child: CustomPaint(
          painter: _LooplySplashRingPainter(ringColor),
          isComplex: false,
          willChange: false,
        ),
      ),
    );
  }

  Widget _buildUserBubble(BuildContext context, _AiChatMessage message) {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
          color: pillColor(context),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(24),
            topRight: Radius.circular(24),
            bottomLeft: Radius.circular(24),
            bottomRight: Radius.circular(7),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message.text,
              style: TextStyle(color: mainText(context), fontSize: 15.5, height: 1.4, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAssistantMessage(BuildContext context, _AiChatMessage message) {
    final muted = mutedText(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: message.text.isEmpty && message.isStreaming
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const BrowseItLoader(size: 23, strokeWidth: 2.4),
                  const SizedBox(width: 10),
                  Text(appText('searching_answer'), style: TextStyle(color: muted, fontSize: 13)),
                ],
              )
            : RichAiText(
                text: message.text,
                bodyTextStyle: TextStyle(color: mainText(context), fontSize: 15.5, height: 1.5),
              ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final iconColor = mainText(context);
    Widget iconButton(String icon, String label, VoidCallback action) => Semantics(
      button: true,
      label: label,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: action,
          child: SizedBox(width: 46, height: 46, child: Center(child: AppSvgIcon(icon, color: iconColor, size: 24))),
        ),
      ),
    );
    return Container(
      padding: EdgeInsets.only(top: topInset),
      decoration: BoxDecoration(color: pageBg(context)),
      child: SizedBox(
        height: 64,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(children: [
            iconButton('menu', 'Abrir conversas', () {
              setState(() => _historyFuture = _loadConversations());
              _scaffoldKey.currentState?.openDrawer();
            }),
            const SizedBox(width: 9),
            Expanded(child: Text('BrowseIt AI', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(context), fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -.2))),
            iconButton('new-chat', 'Nova conversa', () => unawaited(_startNewConversation())),
            PopupMenuButton<String>(
              tooltip: 'Mais opções',
              icon: AppSvgIcon('more', color: iconColor, size: 24),
              color: popupSurfaceColor(context),
              elevation: 12,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
              onSelected: (value) => unawaited(_handleConversationMenu(value)),
              itemBuilder: (context) => [
                PopupMenuItem(value: 'pin', child: Row(children: [AppSvgIcon('pin', size: 24, color: iconColor), const SizedBox(width: 13), Text(_isCurrentConversationPinned ? 'Desafixar conversa' : 'Fixar conversa', style: TextStyle(color: mainText(context)))])),
                PopupMenuItem(value: 'search', child: Row(children: [AppSvgIcon('search-in-page', size: 24, color: iconColor), const SizedBox(width: 13), Text('Buscar na conversa', style: TextStyle(color: mainText(context)))])),
                PopupMenuItem(value: 'share', child: Row(children: [AppSvgIcon('share', size: 24, color: iconColor), const SizedBox(width: 13), Text('Compartilhar', style: TextStyle(color: mainText(context)))])),
                PopupMenuItem(value: 'close', child: Row(children: [AppSvgIcon('close', size: 24, color: iconColor), const SizedBox(width: 13), Text('Fechar o chat', style: TextStyle(color: mainText(context)))])),
              ],
            ),
          ]),
        ),
      ),
    );
  }

  Future<void> _toggleSpeech({bool autoSubmit = false}) async {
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Não foi possível usar o reconhecimento de voz: ${error.errorMsg}')),
        );
      },
    );
    if (!mounted) return;
    if (!available) {
      ScaffoldMessenger.of(context).showSnackBar(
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
  }

  Widget _buildComposer(BuildContext context) {
    final canSubmit = _controller.text.trim().isNotEmpty;
    final enabled = canSubmit && !_isLoading;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return Padding(
      // Mantém a barra ligeiramente acima da navegação Android, com margem
      // consistente em dispositivos com e sem gesture navigation.
      padding: EdgeInsets.fromLTRB(16, 8, 16, 21 + (bottomInset > 0 ? 2 : 0)),
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.fromLTRB(8, 6, 6, 6),
        decoration: BoxDecoration(
          color: inputBarTone(context),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.transparent, width: 0),
        ),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Mais opções',
              onPressed: _showComposerActions,
              icon: AppSvgIcon('plus', size: 24, color: mutedText(context)),
              visualDensity: VisualDensity.compact,
            ),
            Expanded(
              child: TextField(
                controller: _controller,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() {}),
                onSubmitted: _submit,
                style: TextStyle(color: mainText(context), fontSize: 16, height: 1.35),
                cursorColor: accentColor(context),
                decoration: InputDecoration(
                  hintText: 'Message',
                  hintStyle: TextStyle(color: mutedText(context).withOpacity(.95), fontSize: 16),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 2),
                ),
              ),
            ),
            const SizedBox(width: 2),
            IconButton(
              tooltip: _isSpeechListening ? 'Parar ditado' : 'Ditado por voz',
              onPressed: () => _toggleSpeech(),
              visualDensity: VisualDensity.compact,
              icon: AppSvgIcon(
                'microphone',
                size: 24,
                color: _isSpeechListening ? accentColor(context) : mutedText(context),
              ),
            ),
            const SizedBox(width: 3),
            Material(
              color: enabled
                  ? accentColor(context)
                  : (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black),
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: enabled
                    ? () => _submit(_controller.text)
                    : () => _toggleSpeech(autoSubmit: true),
                child: SizedBox(
                  width: 46,
                  height: 46,
                  child: Center(
                    child: enabled
                        ? AppMaterialIcon(AppIcons.arrowUp, size: 25, color: Colors.white)
                        : AppSvgIcon(
                            'voice',
                            size: 24,
                            color: Theme.of(context).brightness == Brightness.dark ? Colors.black : Colors.white,
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: pageBg(context),
      drawer: _buildDrawer(context),
      drawerScrimColor: Colors.black.withOpacity(.42),
      body: Stack(
        children: [
          Positioned.fill(
            child: SafeArea(
              child: Column(
                children: [
                  const SizedBox(height: 64),
                  Expanded(
                    child: _messages.isEmpty
                        ? _buildEmptyState(context)
                        : ListView.separated(
                            controller: _scrollController,
                            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                            padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
                            itemCount: _messages.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 22),
                            itemBuilder: (context, index) {
                              final message = _messages[index];
                              return message.role == _AiChatRole.user
                                  ? _buildUserBubble(context, message)
                                  : _buildAssistantMessage(context, message);
                            },
                          ),
                  ),
                  _buildComposer(context),
                ],
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _buildTopBar(context),
          ),
        ],
      ),
    );
  }
}


/// The same neutral circular ring used by the native splash in both themes.
/// Geometry mirrors the Android VectorDrawable viewport (1000 x 1000).
class _LooplySplashRingPainter extends CustomPainter {
  const _LooplySplashRingPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = side * .082
      ..isAntiAlias = true;
    canvas.drawCircle(
      Offset(size.width / 2, size.height / 2),
      side * .25,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _LooplySplashRingPainter oldDelegate) =>
      oldDelegate.color != color;
}
