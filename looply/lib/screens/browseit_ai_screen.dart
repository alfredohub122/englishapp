import 'dart:async';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show FontFeature;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter/scheduler.dart' show TickerCanceled;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';


import '../widgets/browseit_snackbar.dart';
import '../localization.dart';
import '../auth_service.dart';
import '../cloud_sync.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/category_pill.dart';
import '../services/browseit_notifications.dart';
import '../services/diagnostics_service.dart';
import '../widgets/rich_ai_text.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/looply_dialog.dart';
import '../widgets/looply_loader.dart';
import '../widgets/looply_popup.dart';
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
  const BrowseItAiScreen({
    super.key,
    this.initialQuery = '',
    this.initialSearchWeb = false,
  });

  final String initialQuery;

  /// Compatibilidade com versões da SearchScreen que ainda enviam esta flag.
  /// A pesquisa é decidida automaticamente pelo Worker; o valor é intencionalmente ignorado.
  final bool initialSearchWeb;

  @override
  State<BrowseItAiScreen> createState() => _BrowseItAiScreenState();
}

class _BrowseItAiScreenState extends State<BrowseItAiScreen> with SingleTickerProviderStateMixin {
  late final TextEditingController _controller;
  final AudioRecorder _voiceRecorder = AudioRecorder();
  StreamSubscription<Amplitude>? _voiceAmplitudeSubscription;
  final ValueNotifier<double> _voiceLevel = ValueNotifier<double>(0);
  bool _isSpeechListening = false;
  bool _isTranscribingSpeech = false;
  late final AnimationController _drawerController;
  final FocusNode _inputFocus = FocusNode();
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
  static const String _historyKey = 'browseit_ai_chat_history_v1';
  static const String _aiNativeViewType = 'browseit/ai_webview';
  MethodChannel? _aiWebViewChannel;
  int? _aiWebViewId;
  int _aiWebViewSyncVersion = 0;
  bool _aiWebDrawerOpen = false;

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
  void didChangeDependencies() {
    super.didChangeDependencies();
    unawaited(_syncAiWebView());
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
    unawaited(_voiceAmplitudeSubscription?.cancel() ?? Future<void>.value());
    unawaited(_voiceRecorder.dispose());
    _voiceLevel.dispose();
    _requestId++;
    _controller.dispose();
    _inputFocus.removeListener(_onComposerFocusChanged);
    _inputFocus.dispose();
    _drawerController.dispose();
    _scrollController.dispose();
    _aiWebViewChannel?.setMethodCallHandler(null);
    _aiWebViewChannel = null;
    _aiWebViewId = null;
    super.dispose();
  }

  void _onAiWebViewCreated(int viewId) {
    _aiWebViewId = viewId;
    final channel = MethodChannel('browseit/ai_webview/$viewId');
    _aiWebViewChannel?.setMethodCallHandler(null);
    _aiWebViewChannel = channel;
    channel.setMethodCallHandler(_handleAiWebViewCall);
    unawaited(_syncAiWebView());
  }

  Future<dynamic> _handleAiWebViewCall(MethodCall call) async {
    if (call.method != 'event' || !mounted) return null;
    Map<String, dynamic> event;
    try {
      final raw = call.arguments;
      if (raw is String) {
        final decoded = jsonDecode(raw);
        if (decoded is! Map) return null;
        event = Map<String, dynamic>.from(decoded);
      } else if (raw is Map) {
        event = Map<String, dynamic>.from(raw);
      } else {
        return null;
      }
    } catch (_) {
      return null;
    }

    final action = event['event']?.toString() ?? event['action']?.toString() ?? '';
    switch (action) {
      case 'sendPrompt':
        _submit(event['query']?.toString() ?? '');
        break;
      case 'promptChanged':
        final value = event['value']?.toString() ?? '';
        _controller.value = TextEditingValue(
          text: value,
          selection: TextSelection.collapsed(offset: value.length),
        );
        break;
      case 'drawerState':
        final open = event['open'] == true;
        if (mounted && open != _aiWebDrawerOpen) {
          setState(() => _aiWebDrawerOpen = open);
        }
        break;
      case 'stopGeneration':
        _cancelCurrentGeneration();
        break;
      case 'newConversation':
        await _startNewConversation();
        break;
      case 'conversationMenu':
        await _handleConversationMenu(event['value']?.toString() ?? '');
        break;
      case 'openConversation':
        final id = event['id']?.toString();
        if (id != null) {
          final history = await _loadConversations();
          for (final item in history) {
            if (item['id']?.toString() == id) {
              await _openSavedConversation(item);
              break;
            }
          }
        }
        break;
      case 'historyAction':
        final id = event['id']?.toString();
        if (id != null) {
          final history = await _loadConversations();
          Map<String, dynamic>? selected;
          for (final item in history) {
            if (item['id']?.toString() == id) {
              selected = item;
              break;
            }
          }
          if (selected != null) {
            switch (event['action']?.toString()) {
              case 'pin':
                await _setConversationPinned(id, selected['pinned'] != true);
                break;
              case 'rename':
                await _renameSavedConversation(selected);
                break;
              case 'delete':
                await _deleteSavedConversation(selected);
                break;
            }
          }
        }
        break;
      case 'changeTab':
        final index = (event['index'] as num?)?.toInt() ?? 0;
        if (index >= 0 && index <= 2 && mounted) {
          setState(() => _activeAiTab = index);
          unawaited(_syncAiWebView());
        }
        break;
      case 'messageAction':
        final index = (event['index'] as num?)?.toInt() ?? -1;
        final messageAction = event['action']?.toString() ?? '';
        if (index >= 0 && index < _messages.length) {
          if (messageAction == 'copy') {
            await Clipboard.setData(ClipboardData(text: _messages[index].text));
            _aiWebViewChannel?.invokeMethod<void>('toast', 'Resposta copiada');
          } else if (messageAction == 'like' || messageAction == 'dislike') {
            setState(() {
              if (messageAction == 'like') {
                final next = !(_messageLiked[index] ?? false);
                _messageLiked[index] = next;
                if (next) _messageDisliked[index] = false;
              } else {
                final next = !(_messageDisliked[index] ?? false);
                _messageDisliked[index] = next;
                if (next) _messageLiked[index] = false;
              }
            });
            unawaited(_syncAiWebView());
          } else if (messageAction == 'regenerate') {
            await _regenerateAssistant(index);
          }
        }
        break;
      case 'openUrl':
        final url = event['url']?.toString() ?? '';
        final uri = Uri.tryParse(url);
        if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http') && uri.host.isNotEmpty) {
          openOrbitTab(context, uri.toString(), title: event['title']?.toString());
        }
        break;
      case 'openLibrary':
        await _openDrawerPage(const DocumentsScreen());
        break;
      case 'addSiteShortcut':
        await _showAddSiteShortcut();
        break;
      case 'openPage':
        switch (event['page']?.toString()) {
          case 'library':
            await _openDrawerPage(const DocumentsScreen());
            break;
          case 'models':
            await _openDrawerPage(const AiModelsScreen());
            break;
          case 'settings':
            await _openDrawerPage(const SettingsScreen());
            break;
        }
        break;
      case 'voice':
        await _recordVoicePrompt();
        break;
      default:
        break;
    }
    return null;
  }

  Future<void> _syncAiWebView() async {
    final channel = _aiWebViewChannel;
    if (!mounted || channel == null) return;
    final syncVersion = ++_aiWebViewSyncVersion;
    try {
      final history = await _loadConversations();
      if (!mounted || channel != _aiWebViewChannel || syncVersion != _aiWebViewSyncVersion) return;
      final dark = Theme.of(context).brightness == Brightness.dark;
      String hex(Color color) => '#${(color.value & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
      String rgba(Color color) => 'rgba(${color.red},${color.green},${color.blue},${color.opacity.toStringAsFixed(3)})';
      final media = MediaQuery.of(context);
      final payload = <String, dynamic>{
        'messages': _messages.asMap().entries.map((entry) => <String, dynamic>{
          'role': entry.value.role == _AiChatRole.user ? 'user' : 'assistant',
          'text': entry.value.text,
          'isStreaming': entry.value.isStreaming,
          'liked': _messageLiked[entry.key] == true,
          'disliked': _messageDisliked[entry.key] == true,
        }).toList(growable: false),
        'images': _aiImages,
        'sources': _aiSources,
        'history': history.map((item) => <String, dynamic>{
          'id': item['id']?.toString() ?? '',
          'title': item['title']?.toString() ?? 'Nova conversa',
          'updatedAt': item['updatedAt']?.toString() ?? '',
          'pinned': item['pinned'] == true,
        }).toList(growable: false),
        'loading': _isLoading,
        'tab': _activeAiTab,
        'pinned': _isCurrentConversationPinned,
        'currentConversationId': _currentConversationId,
        'greeting': _browseItGreetingForNow(),
        'isDark': dark,
        'safeTop': media.padding.top,
        'safeBottom': media.padding.bottom,
        'accent': hex(accentColor(context)),
        'background': hex(pageBg(context)),
        'surface': hex(settingsCardColor(context)),
        'input': hex(inputBarTone(context)),
        'text': hex(mainText(context)),
        'muted': hex(mutedText(context)),
        'line': rgba(lineColor(context).withOpacity(.14)),
        'transcribing': _isTranscribingSpeech,
        'listening': _isSpeechListening,
      };
      if (!mounted || channel != _aiWebViewChannel || syncVersion != _aiWebViewSyncVersion) return;
      await channel.invokeMethod<void>('render', payload);
    } on MissingPluginException {
      // A tela Flutter continua sem falhar se a integração Kotlin ainda não estiver registada.
    } on PlatformException {
      // Uma WebView que esteja a ser recriada receberá o estado no próximo onPlatformViewCreated.
    } catch (_) {
      // A ponte de apresentação não deve interromper a geração de respostas.
    }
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
      _activeAiTab = 0;
      _isLoading = false;
    });
    _currentConversationId = null;
    _remoteConversationId = null;
    _isCurrentConversationPinned = false;
    _aiWebViewChannel?.invokeMethod<void>('clearPrompt');
    unawaited(_syncAiWebView());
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
      unawaited(_syncAiWebView());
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
    _isCurrentConversationPinned = item['pinned'] == true;
    await _closeDrawer();
    _aiWebViewChannel?.invokeMethod<void>('clearPrompt');
    _scrollToBottom();
    unawaited(_syncAiWebView());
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
    unawaited(_syncAiWebView());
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
    unawaited(_syncAiWebView());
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
    unawaited(_syncAiWebView());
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
    unawaited(_syncAiWebView());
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
    unawaited(_syncAiWebView());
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
                            firstChild: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: Column(children: [
                                for (var i = 0; i < pinned.length; i++) ...[
                                  _DrawerStaggeredItem(key: ValueKey('pinned-${pinned[i]['id']}'), index: i, child: _drawerConversationTile(context, pinned[i])),
                                  if (i != pinned.length - 1) Divider(height: 1, thickness: .55, indent: 14, endIndent: 14, color: lineColor(context).withOpacity(.42)),
                                ],
                              ]),
                            ),
                            secondChild: const SizedBox(width: double.infinity, height: 0),
                          ),
                        ],
                        if (recent.isNotEmpty) ...[
                          _drawerGroupHeader('Todas as conversas', _recentExpanded, () => setState(() => _recentExpanded = !_recentExpanded)),
                          AnimatedCrossFade(
                            duration: const Duration(milliseconds: 260), sizeCurve: Curves.easeOutCubic,
                            crossFadeState: _recentExpanded ? CrossFadeState.showFirst : CrossFadeState.showSecond,
                            firstChild: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: Column(children: [
                                for (var i = 0; i < recent.length; i++) ...[
                                  _DrawerStaggeredItem(key: ValueKey('recent-${recent[i]['id']}'), index: i, child: _drawerConversationTile(context, recent[i])),
                                  if (i != recent.length - 1) Divider(height: 1, thickness: .55, indent: 14, endIndent: 14, color: lineColor(context).withOpacity(.42)),
                                ],
                              ]),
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
              child: Container(
                height: 52,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0, .56, 1],
                    colors: [
                      pageBg(context).withOpacity(.28),
                      pageBg(context).withOpacity(.76),
                      pageBg(context).withOpacity(.98),
                    ],
                  ),
                  border: Border(bottom: BorderSide(color: lineColor(context).withOpacity(.10))),
                ),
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
            decoration: BoxDecoration(color: newChatColor, shape: BoxShape.circle),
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

  Future<bool> _streamAssistantAnswer(String answer, int request) async {
    if (_messages.isEmpty || _messages.last.role != _AiChatRole.assistant) return false;
    final channel = _aiWebViewChannel;
    if (channel == null) {
      _messages.last.text = answer;
      return true;
    }

    final runes = answer.runes.toList(growable: false);
    const chunkSize = 18;
    for (var offset = 0; offset < runes.length; offset += chunkSize) {
      if (!mounted || request != _requestId || _messages.isEmpty || !_messages.last.isStreaming) {
        return false;
      }
      final end = offset + chunkSize < runes.length ? offset + chunkSize : runes.length;
      final chunk = String.fromCharCodes(runes.sublist(offset, end));
      _messages.last.text += chunk;
      try {
        await channel.invokeMethod<void>('appendStreamChunk', chunk);
      } on PlatformException {
        // Se a WebView estiver a ser recriada, o texto completo é sincronizado no fim.
      } on MissingPluginException {
        // A lista Dart continua a guardar o texto mesmo sem a ponte nativa.
      }
      if (offset % (chunkSize * 3) == 0) {
        _scrollToBottom(animate: false);
      }
      await Future<void>.delayed(const Duration(milliseconds: 18));
    }
    return mounted && request == _requestId;
  }

  List<Map<String, dynamic>> _normalizeAiImages(Iterable<dynamic> values) {
    final normalized = <Map<String, dynamic>>[];
    final seenUrls = <String>{};
    for (final value in values) {
      if (value is! Map) continue;
      final item = Map<String, dynamic>.from(value);
      final rawUrl = (item['imageUrl'] ?? item['image_url'] ?? item['url'] ??
              item['thumbnailUrl'] ?? item['thumbnail_url'])
          ?.toString()
          .trim();
      if (rawUrl == null || rawUrl.isEmpty) continue;
      final uri = Uri.tryParse(rawUrl);
      if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http') || uri.host.isEmpty) continue;
      final url = uri.toString();
      if (!seenUrls.add(url)) continue;
      item['imageUrl'] = url;
      normalized.add(item);
    }
    return normalized;
  }

  Future<void> _loadAllAiImages({
    required String query,
    required String? conversationId,
    required int request,
    required List<Map<String, dynamic>> initialImages,
  }) async {
    try {
      // The dedicated image route is queried for every prompt. Merge it with
      // the images already included in /ai/search without a client-side cap.
      final fetched = await BrowseItCloudSync.searchAiImages(
        query,
        conversationId: conversationId,
      );
      if (!mounted || request != _requestId) return;
      final combined = _normalizeAiImages(<dynamic>[...initialImages, ...fetched]);
      final oldUrls = _aiImages.map((image) => image['imageUrl']).toList(growable: false);
      final newUrls = combined.map((image) => image['imageUrl']).toList(growable: false);
      final unchanged = oldUrls.length == newUrls.length &&
          List<int>.generate(oldUrls.length, (index) => index)
              .every((index) => oldUrls[index] == newUrls[index]);
      if (unchanged) return;
      setState(() => _aiImages = combined);
      unawaited(_syncAiWebView());
      unawaited(_saveConversation());
    } catch (_) {
      // Keep every usable image already returned by /ai/search if the
      // dedicated image route is temporarily unavailable.
    }
  }

  Future<void> _runSearch(String query) async {
    if (_isLoading || !mounted) return;
    final clean = query.trim();
    if (clean.isEmpty) return;

    final request = ++_requestId;
    setState(() {
      _activeAiTab = 0;
      _aiImages = <Map<String, dynamic>>[];
      _aiSources = <Map<String, dynamic>>[];
      _messages.add(_AiChatMessage(role: _AiChatRole.user, text: clean));
      _messages.add(_AiChatMessage(role: _AiChatRole.assistant, text: '', isStreaming: true));
      _isLoading = true;
    });
    _scrollToBottom();
    unawaited(_syncAiWebView());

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
      final images = _normalizeAiImages(
        result['images'] as List? ?? const <dynamic>[],
      );
      final sources = (result['sources'] as List? ?? const <dynamic>[])
          .whereType<Map>()
          .take(50)
          .map((item) => Map<String, dynamic>.from(item))
          .toList(growable: false);

      _remoteConversationId = result['conversationId']?.toString() ?? _remoteConversationId;
      setState(() {
        _aiImages = images;
        _aiSources = sources;
      });
      unawaited(_loadAllAiImages(
        query: clean,
        conversationId: _remoteConversationId,
        request: request,
        initialImages: images,
      ));
      // Primeiro sincroniza o estado de espera e os resultados auxiliares;
      // depois apresenta a resposta progressivamente na WebView.
      await _syncAiWebView();
      final streamed = await _streamAssistantAnswer(answer, request);
      if (!streamed || !mounted || request != _requestId) return;
      setState(() {
        _messages.last.isStreaming = false;
        _isLoading = false;
      });
      unawaited(_saveConversation());
      unawaited(BrowseItNotifications.aiResponse(clean, answer));
      unawaited(_syncAiWebView());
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
      unawaited(_syncAiWebView());
    } finally {
      if (diagnosticAreaActivated) {
        try {
          await DiagnosticsService.clearActiveArea('ai');
        } catch (_) {
          // A falha do serviço de diagnóstico não deve bloquear o chat.
        }
      }
    }
    if (mounted && request == _requestId) {
      _scrollToBottom();
      unawaited(_syncAiWebView());
    }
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
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, .035),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            ),
            child: waiting
                ? Row(
                    key: ValueKey<String>('assistant-waiting-$index'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const BrowseItLoader(size: 23, strokeWidth: 2.4),
                      const SizedBox(width: 10),
                      Text(
                        appText('searching_answer'),
                        style: TextStyle(color: mutedText(context), fontSize: 13),
                      ),
                    ],
                  )
                : Padding(
                    key: ValueKey<String>('assistant-answer-$index'),
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                    child: RichAiText(
                      text: message.text,
                      bodyTextStyle: TextStyle(
                        color: mainText(context),
                        fontSize: 15,
                        height: 1.45,
                      ),
                    ),
                  ),
          ),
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
            ),
            child: icon,
          ),
        ),
      );
    }

    final surface = pageBg(context);
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, .62, 1],
          colors: [
            surface.withOpacity(.30),
            surface.withOpacity(.78),
            surface.withOpacity(.98),
          ],
        ),
        border: Border(bottom: BorderSide(color: lineColor(context).withOpacity(.10))),
      ),
      padding: EdgeInsets.only(top: topInset + 6, bottom: 10, left: 16, right: 10),
      child: Row(children: [
            circleButton(
              label: 'Abrir conversas',
              onTap: () => unawaited(_openDrawer()),
              icon: SvgPicture.asset(
                'assets/icons/nexa/menu-line.svg',
                width: 22,
                height: 22,
                colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(child: _buildAiTabs(context)),
            const SizedBox(width: 4),
            SizedBox.square(
              dimension: 40,
              child: ClipOval(
                child: Material(
                  color: settingsCardColor(context),
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: LooplyPopupMenuButton<String>(
                    tooltip: 'Opções da conversa',
                    svgIcon: 'more-vertical',
                    iconColor: color,
                    menuWidth: 220,
                    actions: <LooplyPopupAction<String>>[
                      const LooplyPopupAction(value: 'new', label: 'Nova conversa', svgIcon: 'new-chat'),
                      LooplyPopupAction(value: 'pin', label: _isCurrentConversationPinned ? 'Desafixar conversa' : 'Fixar conversa', svgIcon: 'pin'),
                      const LooplyPopupAction(value: 'search', label: 'Buscar na conversa', svgIcon: 'search'),
                      const LooplyPopupAction(value: 'share', label: 'Compartilhar', svgIcon: 'share'),
                      const LooplyPopupAction(value: 'close', label: 'Fechar o chat', svgIcon: 'close'),
                    ],
                    onSelected: (value) => unawaited(_handleConversationMenu(value)),
                  ),
                ),
              ),
            ),
          ]),
    );
  }

  Widget _buildAiTabs(BuildContext context) {
    return BrowseItSlidingTabs(
      labels: const <String>['Resposta', 'Imagens', 'Fontes'],
      selectedIndex: _activeAiTab,
      height: 42,
      fontSize: 12.5,
      onSelected: (index) {
        if (_activeAiTab != index) setState(() => _activeAiTab = index);
      },
    );
  }

  Future<void> _recordVoicePrompt({bool autoSubmit = false}) async {
    if (_isLoading || _isTranscribingSpeech || _isSpeechListening) return;

    File? audioFile;
    var shouldTranscribe = false;
    try {
      final permitted = await _voiceRecorder.hasPermission();
      if (!permitted) {
        if (mounted) {
          showBrowseItSnackbar(context, const SnackBar(content: Text('Permite o acesso ao microfone para ditar a tua pergunta.')));
        }
        return;
      }

      final directory = await getTemporaryDirectory();
      audioFile = File('${directory.path}/browseit-ai-${DateTime.now().microsecondsSinceEpoch}.wav');
      await _voiceRecorder.start(
        const RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: 16000,
          numChannels: 1,
          autoGain: true,
          echoCancel: true,
          noiseSuppress: true,
        ),
        path: audioFile.path,
      );
      if (!mounted) {
        await _voiceRecorder.cancel();
        return;
      }

      setState(() => _isSpeechListening = true);
      unawaited(_syncAiWebView());
      _voiceLevel.value = 0;
      await _voiceAmplitudeSubscription?.cancel();
      _voiceAmplitudeSubscription = _voiceRecorder
          .onAmplitudeChanged(const Duration(milliseconds: 75))
          .listen((amplitude) {
        final db = amplitude.current.isFinite ? amplitude.current : -80.0;
        final normalized = ((db + 58.0) / 48.0).clamp(0.0, 1.0).toDouble();
        _voiceLevel.value = normalized;
      }, onError: (_) => _voiceLevel.value = 0);

      shouldTranscribe = await showDialog<bool>(
            context: context,
            barrierDismissible: false,
            barrierColor: Colors.black.withOpacity(.46),
            builder: (dialogContext) => _BrowseItVoiceCaptureDialog(
              amplitude: _voiceLevel,
              onPause: () => _voiceRecorder.pause(),
              onResume: () => _voiceRecorder.resume(),
            ),
          ) ??
          false;

      final recordedPath = await _voiceRecorder.stop();
      await _voiceAmplitudeSubscription?.cancel();
      _voiceAmplitudeSubscription = null;
      if (mounted) {
        setState(() => _isSpeechListening = false);
        unawaited(_syncAiWebView());
      }

      if (!shouldTranscribe) {
        final path = recordedPath ?? audioFile.path;
        final discarded = File(path);
        if (await discarded.exists()) await discarded.delete();
        return;
      }

      final path = recordedPath ?? audioFile.path;
      audioFile = File(path);
      if (!await audioFile.exists()) {
        throw StateError('A gravação não foi guardada corretamente.');
      }
      final byteLength = await audioFile.length();
      if (byteLength < 512) {
        throw StateError('Não foi detetada fala suficiente. Tenta novamente.');
      }
      if (byteLength > 3.3 * 1024 * 1024) {
        throw StateError('A gravação ficou demasiado grande. Tenta uma gravação mais curta.');
      }

      if (mounted) {
        setState(() => _isTranscribingSpeech = true);
        unawaited(_syncAiWebView());
      }
      final audioBase64 = base64Encode(await audioFile.readAsBytes());
      final transcript = await BrowseItCloudSync.transcribeAiAudio(
        audioBase64: audioBase64,
        format: 'wav',
      );
      if (!mounted) return;
      if (transcript.trim().isEmpty) {
        showBrowseItSnackbar(context, const SnackBar(content: Text('Não foi possível reconhecer palavras nesta gravação.')));
        return;
      }

      final existing = _controller.text.trim();
      final combined = <String>[existing, transcript.trim()].where((value) => value.isNotEmpty).join(' ');
      _controller.value = TextEditingValue(
        text: combined,
        selection: TextSelection.collapsed(offset: combined.length),
      );
      _aiWebViewChannel?.invokeMethod<void>('setPrompt', combined);
      setState(() {});
      if (autoSubmit) {
        _submit(combined);
        _aiWebViewChannel?.invokeMethod<void>('clearPrompt');
      } else {
        _aiWebViewChannel?.invokeMethod<void>('focus');
      }
    } catch (error, stackTrace) {
      if (mounted) {
        showBrowseItSnackbar(context, SnackBar(content: Text('Não foi possível transcrever o áudio: $error')));
      }
      unawaited(DiagnosticsService.record(
        area: 'ai',
        title: 'Falha na gravação ou transcrição de voz OpenRouter',
        error: error,
        stackTrace: stackTrace,
        metadata: <String, Object?>{'provider': 'fish-audio/transcribe-2-pro:free'},
      ));
      try {
        if (await _voiceRecorder.isRecording()) await _voiceRecorder.cancel();
      } catch (_) {}
      await _voiceAmplitudeSubscription?.cancel();
      _voiceAmplitudeSubscription = null;
      if (mounted) setState(() => _isSpeechListening = false);
    } finally {
      if (audioFile != null) {
        try {
          if (await audioFile.exists()) await audioFile.delete();
        } catch (_) {}
      }
      if (mounted) {
        setState(() => _isTranscribingSpeech = false);
        unawaited(_syncAiWebView());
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
    final muted = mutedText(context);
    _measureComposer();

    Widget circleAction({
      required Widget icon,
      required VoidCallback? onTap,
      Color? background,
      double size = 36,
      String? semanticLabel,
    }) {
      return Semantics(
        button: true,
        label: semanticLabel,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: background ?? settingsCardColor(context),
              shape: BoxShape.circle,
            ),
            child: icon,
          ),
        ),
      );
    }

    Widget micButton() => circleAction(
      semanticLabel: 'Ditar por voz',
      onTap: _isLoading || _isTranscribingSpeech ? null : () => unawaited(_recordVoicePrompt()),
      background: _isSpeechListening ? accentColor(context).withOpacity(.14) : settingsCardColor(context),
      icon: SvgPicture.asset(
        'assets/icons/nexa/mic.svg',
        width: 20,
        height: 20,
        colorFilter: ColorFilter.mode(_isSpeechListening ? accentColor(context) : mainText(context), BlendMode.srcIn),
      ),
    );

    Widget sendButton({bool compact = false}) {
      final canSend = hasText && !_isLoading && !_isTranscribingSpeech;
      return circleAction(
        semanticLabel: _isLoading ? 'Parar resposta' : 'Enviar mensagem',
        size: compact ? 38 : 36,
        background: _isLoading ? (isDark ? Colors.white : accentColor(context)) : (canSend ? accentColor(context) : settingsCardColor(context)),
        onTap: _isLoading ? _cancelCurrentGeneration : (canSend ? () => _submit(_controller.text) : null),
        icon: _isLoading
            ? Icon(Icons.stop_rounded, size: 17, color: isDark ? Colors.black : Colors.white)
            : SvgPicture.asset(
                'assets/icons/nexa/arrow-up.svg',
                width: 21,
                height: 21,
                colorFilter: ColorFilter.mode(canSend ? Colors.white : muted.withOpacity(.5), BlendMode.srcIn),
              ),
      );
    }

    Widget plusButton() => circleAction(
      semanticLabel: 'Anexar ficheiro ou abrir biblioteca',
      onTap: _showComposerActions,
      icon: AppSvgIcon('plus', size: 21, color: mainText(context)),
    );

    final panelSurface = pageBg(context);

    return AnimatedPositioned(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      left: 0,
      right: 0,
      bottom: bottomInset,
      child: Container(
        key: _composerKey,
        padding: EdgeInsets.fromLTRB(12, isExpanded ? 12 : 8, 12, bottomInset > 0 ? 8 : safeBottom + 6),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, .22, .62, 1],
            colors: [
              panelSurface.withOpacity(0),
              panelSurface.withOpacity(.34),
              panelSurface.withOpacity(.82),
              panelSurface,
            ],
          ),
        ),
        child: AnimatedContainer(
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutCubic,
              constraints: BoxConstraints(minHeight: isExpanded ? 116 : 58, maxHeight: 230),
              decoration: BoxDecoration(
                color: inputBarTone(context),
                borderRadius: BorderRadius.circular(28),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: AnimatedSize(
                  duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: isExpanded
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 54, maxHeight: 150),
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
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
                                style: TextStyle(color: mainText(context), fontSize: 16, letterSpacing: .1, height: 1.35),
                                cursorColor: accentColor(context),
                                decoration: InputDecoration(
                                  hintText: 'Pergunte qualquer coisa aqui...',
                                  hintStyle: TextStyle(color: muted, fontSize: 16),
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  isDense: true,
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(10, 2, 10, 8),
                            child: Row(children: [
                              plusButton(),
                              const Spacer(),
                              if (_isTranscribingSpeech)
                                const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 10),
                                  child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                                )
                              else
                                micButton(),
                              const SizedBox(width: 8),
                              sendButton(),
                            ]),
                          ),
                        ],
                      )
                    : SizedBox(
                        height: 58,
                        child: Row(
                          children: [
                            const SizedBox(width: 9),
                            plusButton(),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                child: TextField(
                                  controller: _controller,
                                  focusNode: _inputFocus,
                                  minLines: 1,
                                maxLines: 1,
                                textInputAction: TextInputAction.send,
                                textCapitalization: TextCapitalization.sentences,
                                onChanged: (_) => setState(() {}),
                                onSubmitted: _submit,
                                style: TextStyle(color: mainText(context), fontSize: 15.5, height: 1.25),
                                cursorColor: accentColor(context),
                                decoration: InputDecoration(
                                  hintText: 'Pergunte qualquer coisa...',
                                  hintStyle: TextStyle(color: muted, fontSize: 15.5),
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  isDense: true,
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            ),
                            ),
                            const SizedBox(width: 6),
                            if (_isTranscribingSpeech)
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 8),
                                child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                              )
                            else
                              micButton(),
                            const SizedBox(width: 7),
                            circleAction(
                              semanticLabel: 'Conversar por voz',
                              size: 39,
                              background: Colors.white,
                              onTap: _isTranscribingSpeech || _isLoading ? null : () => unawaited(_recordVoicePrompt(autoSubmit: true)),
                              icon: AppSvgIcon('voice', size: 21, color: const Color(0xFF202124)),
                            ),
                            const SizedBox(width: 8),
                          ],
                        ),
                      ),
                ),
              ),
            ),
          ),
    );
  }

  void _openAiImageViewer(String url, String heroTag) {
    Navigator.of(context).push<void>(PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, __, ___) => _BrowseItAiImageViewer(url: url, heroTag: heroTag),
      transitionsBuilder: (_, animation, __, child) => FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
        child: child,
      ),
    ));
  }

  Widget _buildAiImages(BuildContext context, double headerHeight, double bottomPadding) {
    if (_aiImages.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.fromLTRB(28, headerHeight, 28, bottomPadding),
          child: Text(
            'As imagens aparecem aqui quando a pergunta precisa de informação visual da internet.',
            textAlign: TextAlign.center,
            style: TextStyle(color: mutedText(context), fontSize: 13),
          ),
        ),
      );
    }
    return MasonryGridView.count(
      padding: EdgeInsets.fromLTRB(14, headerHeight, 14, bottomPadding),
      crossAxisCount: 2,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      itemCount: _aiImages.length,
      itemBuilder: (context, index) {
        final item = _aiImages[index];
        final imageUrl = item['imageUrl']?.toString() ?? item['image_url']?.toString() ?? '';
        if (imageUrl.isEmpty) return const SizedBox.shrink();
        final width = (item['imageWidth'] as num?)?.toDouble() ?? (item['width'] as num?)?.toDouble();
        final height = (item['imageHeight'] as num?)?.toDouble() ?? (item['height'] as num?)?.toDouble();
        final ratio = (width != null && height != null && width > 0 && height > 0)
            ? (width / height).clamp(.62, 1.8).toDouble()
            : (index.isEven ? .88 : 1.12);
        final heroTag = 'browseit-ai-image-$index-${imageUrl.hashCode}';
        return GestureDetector(
          onTap: () => _openAiImageViewer(imageUrl, heroTag),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: Hero(
              tag: heroTag,
              child: AspectRatio(
                aspectRatio: ratio,
                child: Image.network(
                  imageUrl,
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.medium,
                  gaplessPlayback: true,
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;
                    return ColoredBox(
                      color: settingsCardColor(context),
                      child: Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            value: progress.expectedTotalBytes == null
                                ? null
                                : progress.cumulativeBytesLoaded / progress.expectedTotalBytes!,
                          ),
                        ),
                      ),
                    );
                  },
                  errorBuilder: (_, __, ___) => ColoredBox(
                    color: settingsCardColor(context),
                    child: Center(child: AppSvgIcon('gallery', color: mutedText(context), size: 28)),
                  ),
                ),
              ),
            ),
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
              Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: _AiSourceFavicon(url: url),
                ),
                const SizedBox(width: 9),
                Expanded(child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(context), fontSize: 12.5, fontWeight: FontWeight.w800))),
              ]),
              const SizedBox(height: 7),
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
    final background = pageBg(context);
    if (!Platform.isAndroid) {
      return Scaffold(
        backgroundColor: background,
        body: const Center(
          child: Text('A versão HTML nativa do BrowseIt AI está disponível no Android.'),
        ),
      );
    }
    return PopScope(
      canPop: !_aiWebDrawerOpen,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _aiWebDrawerOpen) {
          _aiWebViewChannel?.invokeMethod<void>('closeDrawer');
          setState(() => _aiWebDrawerOpen = false);
        }
      },
      child: Scaffold(
        backgroundColor: background,
        body: AndroidView(
          viewType: _aiNativeViewType,
          layoutDirection: TextDirection.ltr,
          creationParams: <String, dynamic>{
            'isDark': Theme.of(context).brightness == Brightness.dark,
            'safeTop': MediaQuery.paddingOf(context).top,
            'safeBottom': MediaQuery.paddingOf(context).bottom,
            'accent': '#${(accentColor(context).value & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}',
          },
          creationParamsCodec: const StandardMessageCodec(),
          onPlatformViewCreated: _onAiWebViewCreated,
        ),
      ),
    );
  }

}





class _AiSourceFavicon extends StatelessWidget {
  const _AiSourceFavicon({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) {
    final host = Uri.tryParse(url)?.host ?? '';
    if (host.isEmpty) return Container(width: 25, height: 25, color: settingsCardColor(context), child: const Icon(Icons.public, size: 15));
    return Image.network(
      'https://www.google.com/s2/favicons?domain=${Uri.encodeComponent(host)}&sz=64',
      width: 25,
      height: 25,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => Container(width: 25, height: 25, color: settingsCardColor(context), alignment: Alignment.center, child: Icon(Icons.public, size: 15, color: mutedText(context))),
    );
  }
}

class _BrowseItVoiceCaptureDialog extends StatefulWidget {
  const _BrowseItVoiceCaptureDialog({
    required this.amplitude,
    required this.onPause,
    required this.onResume,
  });

  final ValueListenable<double> amplitude;
  final Future<void> Function() onPause;
  final Future<void> Function() onResume;

  @override
  State<_BrowseItVoiceCaptureDialog> createState() => _BrowseItVoiceCaptureDialogState();
}

class _BrowseItVoiceCaptureDialogState extends State<_BrowseItVoiceCaptureDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _waveController;
  final Stopwatch _stopwatch = Stopwatch()..start();
  Timer? _clock;
  bool _paused = false;
  bool _changingPause = false;
  int _seconds = 0;

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _seconds = _stopwatch.elapsed.inSeconds);
      if (_seconds >= 55) Navigator.of(context).pop(true);
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    _waveController.dispose();
    super.dispose();
  }

  String get _timeLabel {
    final minutes = (_seconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (_seconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Future<void> _togglePause() async {
    if (_changingPause) return;
    setState(() => _changingPause = true);
    try {
      if (_paused) {
        await widget.onResume();
        _stopwatch.start();
        _waveController.repeat();
      } else {
        await widget.onPause();
        _stopwatch.stop();
        _waveController.stop();
      }
      if (mounted) setState(() => _paused = !_paused);
    } catch (error) {
      if (mounted) {
        showBrowseItSnackbar(context, SnackBar(content: Text('Não foi possível ${_paused ? 'retomar' : 'pausar'} a gravação: $error')));
      }
    } finally {
      if (mounted) setState(() => _changingPause = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    return Dialog(
      backgroundColor: pageBg(context),
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 21, 20, 17),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: accentColor(context).withOpacity(.13), shape: BoxShape.circle),
                alignment: Alignment.center,
                child: Icon(Icons.mic_rounded, color: accentColor(context), size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_paused ? 'Gravação pausada' : 'A ouvir...', style: TextStyle(color: text, fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(_timeLabel, style: TextStyle(color: muted, fontSize: 12, fontFeatures: const [FontFeature.tabularFigures()])),
              ])),
              if (!_paused) Container(width: 7, height: 7, decoration: BoxDecoration(color: accentColor(context), shape: BoxShape.circle)),
            ]),
            const SizedBox(height: 22),
            SizedBox(
              height: 76,
              width: double.infinity,
              child: AnimatedBuilder(
                animation: _waveController,
                builder: (context, _) => ValueListenableBuilder<double>(
                  valueListenable: widget.amplitude,
                  builder: (context, level, _) => CustomPaint(
                    painter: _BrowseItVoiceWavePainter(
                      level: _paused ? 0 : level,
                      phase: _waveController.value * math.pi * 2,
                      color: accentColor(context),
                      paused: _paused,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(_paused ? 'Podes retomar quando estiveres pronto.' : 'Fala naturalmente. A gravação será transcrita pela IA.', textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 12.5, height: 1.4)),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: text,
                    side: BorderSide(color: lineColor(context)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: const Text('Cancelar'),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _changingPause ? null : _togglePause,
                  icon: Icon(_paused ? Icons.play_arrow_rounded : Icons.pause_rounded, size: 18),
                  label: Text(_paused ? 'Retomar' : 'Pausar'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: text,
                    side: BorderSide(color: lineColor(context)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  style: FilledButton.styleFrom(
                    backgroundColor: accentColor(context),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: const Text('OK'),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

class _BrowseItVoiceWavePainter extends CustomPainter {
  const _BrowseItVoiceWavePainter({required this.level, required this.phase, required this.color, required this.paused});

  final double level;
  final double phase;
  final Color color;
  final bool paused;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color..strokeCap = StrokeCap.round..strokeWidth = 3.1;
    const count = 35;
    const gap = 5.2;
    final totalWidth = (count - 1) * gap;
    final startX = (size.width - totalWidth) / 2;
    final centerY = size.height / 2;
    for (var i = 0; i < count; i++) {
      final waveA = math.sin(i * .58 + phase * 1.3).abs();
      final waveB = math.cos(i * .21 - phase * .85).abs();
      final envelope = (.22 + waveA * .48 + waveB * .30) * level;
      final height = paused ? 5.0 : (5.0 + envelope * (size.height * .72));
      final x = startX + i * gap;
      canvas.drawLine(Offset(x, centerY - height / 2), Offset(x, centerY + height / 2), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _BrowseItVoiceWavePainter oldDelegate) =>
      oldDelegate.level != level || oldDelegate.phase != phase || oldDelegate.color != color || oldDelegate.paused != paused;
}

class _BrowseItAiImageViewer extends StatelessWidget {
  const _BrowseItAiImageViewer({required this.url, required this.heroTag});
  final String url;
  final String heroTag;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    body: Stack(children: [
      Positioned.fill(
        child: Center(
          child: Hero(
            tag: heroTag,
            child: InteractiveViewer(
              minScale: 1,
              maxScale: 5,
              child: Image.network(url, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined, color: Colors.white54, size: 48)),
            ),
          ),
        ),
      ),
      Positioned(
        top: MediaQuery.paddingOf(context).top + 8,
        right: 12,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.of(context).pop(),
          child: const Padding(padding: EdgeInsets.all(10), child: AppSvgIcon('close', color: Colors.white, size: 24)),
        ),
      ),
    ]),
  );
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
    final activeBackground = Theme.of(context).brightness == Brightness.dark
        ? pillColor(context)
        : settingsCardColor(context);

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
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOutCubic,
        width: double.infinity,
        margin: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        decoration: BoxDecoration(
          color: widget.active
              ? activeBackground
              : (_pressed ? pillColor(context).withOpacity(.55) : Colors.transparent),
          borderRadius: BorderRadius.circular(widget.active ? 13 : 8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectionContainer.disabled(
              child: Text(
                widget.title,
                textAlign: TextAlign.left,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: mainText(context),
                  fontSize: 14.5,
                  fontWeight: widget.active ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            if (widget.timeLabel.isNotEmpty) ...[
              const SizedBox(height: 3),
              SelectionContainer.disabled(
                child: Text(
                  widget.timeLabel,
                  textAlign: TextAlign.left,
                  style: TextStyle(
                    color: mutedText(context),
                    fontSize: 11.5,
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

/// Rota de Container Transform do BrowseIt AI.
/// A superfície expande com cantos arredondados e termina em ecrã completo;
/// a mesma curva é usada no sentido inverso para o regresso ser igualmente suave.
class BrowseItAiOverlayRoute<T> extends PopupRoute<T> {
  BrowseItAiOverlayRoute({required this.builder, RouteSettings? settings})
      : super(settings: settings);

  final WidgetBuilder builder;

  @override
  Color? get barrierColor => const Color(0x18000000);

  @override
  bool get barrierDismissible => false;

  @override
  String? get barrierLabel => null;

  @override
  bool get opaque => false;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 480);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 420);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => builder(context);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final progress = CurvedAnimation(
      parent: animation,
      curve: Curves.easeInOutCubicEmphasized,
      reverseCurve: Curves.easeInOutCubicEmphasized,
    );
    return AnimatedBuilder(
      animation: progress,
      child: RepaintBoundary(child: child),
      builder: (context, animatedChild) {
        final t = progress.value;
        final size = MediaQuery.sizeOf(context);
        final width = size.width * (.91 + .09 * t);
        final height = size.height * (.93 + .07 * t);
        return Opacity(
          opacity: .94 + .06 * t,
          child: Align(
            alignment: Alignment.center,
            child: SizedBox(
              width: width,
              height: height,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28 * (1 - t)),
                clipBehavior: Clip.antiAlias,
                child: animatedChild,
              ),
            ),
          ),
        );
      },
    );
  }
}
