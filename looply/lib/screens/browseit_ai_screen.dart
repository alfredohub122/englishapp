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
import '../widgets/looply_loader.dart';
import '../services/browseit_notifications.dart';
import '../services/diagnostics_service.dart';
import '../widgets/rich_ai_text.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/looply_dialog.dart';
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
    List<Map<String, dynamic>> sources = const <Map<String, dynamic>>[],
  }) : sources = sources;

  final _AiChatRole role;
  String text;
  bool isStreaming;
  List<Map<String, dynamic>> sources;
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

class _BrowseItAiScreenState extends State<BrowseItAiScreen> with TickerProviderStateMixin {
  late final TextEditingController _controller;
  final AudioRecorder _voiceRecorder = AudioRecorder();
  StreamSubscription<Amplitude>? _voiceAmplitudeSubscription;
  final ValueNotifier<double> _voiceLevel = ValueNotifier<double>(0);
  bool _isSpeechListening = false;
  bool _isTranscribingSpeech = false;
  late final AnimationController _drawerController;
  late final AnimationController _waveRiseController;
  late final AnimationController _crestRiseController;
  late final AnimationController _waveDriftController;
  late final AnimationController _composerEntranceController;
  final FocusNode _inputFocus = FocusNode();
  bool _pinnedExpanded = true;
  bool _recentExpanded = true;
  bool _shortcutsExpanded = true;
  final Map<int, bool> _messageLiked = <int, bool>{};
  final Map<int, bool> _messageDisliked = <int, bool>{};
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
  bool _isLoadingAiImages = false;
  String? _imagesQueryLoaded;
  MethodChannel? _nativeChannel;
  int? _nativeViewId;
  bool _nativeDrawerOpen = false;
  bool _nativePageLoaded = false;
  bool _createNativeView = false;
  Timer? _nativeCreateTimer;
  bool _nativeWebViewReady = false;
  bool _nativeWebViewFailed = false;
  bool _nativeRenderScheduled = false;
  int _nativeRenderRevision = 0;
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
    _waveRiseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1550),
    );
    _crestRiseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    );
    _waveDriftController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 6800),
    );
    _composerEntranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 820),
    );
    _inputFocus.addListener(_onComposerFocusChanged);
    _historyFuture = _loadConversations();

    // Paint the shared-route loader first. The Android WebView is created only
    // after the 300 ms route transition, keeping its UI-thread initialization
    // away from the entrance animation.
    _nativeCreateTimer = Timer(const Duration(milliseconds: 340), () {
      if (!mounted || _createNativeView) return;
      setState(() => _createNativeView = true);
    });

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
    _scheduleNativeRender();
  }

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _scheduleNativeRender();
  }

  String _cssColor(Color color) {
    final rgb = color.toARGB32() & 0x00FFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0')}';
  }

  void _onNativePlatformViewCreated(int viewId) {
    _nativeViewId = viewId;
    if (mounted) {
      setState(() {
        _nativePageLoaded = false;
        _nativeWebViewReady = false;
        _nativeWebViewFailed = false;
      });
    }

    final channel = MethodChannel('browseit/ai_webview/$viewId');
    _nativeChannel = channel;
    channel.setMethodCallHandler(_handleNativeMethodCall);

    // Android can finish loading before Flutter registers this channel handler.
    // Querying the page state closes that race without leaving the loader stuck.
    unawaited(_checkNativePageLoaded(channel));

    _scheduleNativeRender();
    if (_controller.text.isNotEmpty) {
      unawaited(channel.invokeMethod<void>('setPrompt', _controller.text));
    }
  }

  Future<void> _checkNativePageLoaded(MethodChannel channel) async {
    try {
      final loadState = await channel.invokeMapMethod<String, bool>('getLoadState');
      if (!mounted || channel != _nativeChannel || loadState == null) return;
      if (loadState['pageLoadFailed'] == true && !_nativeWebViewFailed) {
        setState(() => _nativeWebViewFailed = true);
      }
      if (loadState['pageLoaded'] == true) {
        await _onNativePageLoaded();
      }
    } catch (_) {
      // The view may still be initializing its method channel.
    }
  }

  Future<void> _onNativePageLoaded() async {
    if (!mounted || _nativePageLoaded) return;
    // This flag is internal to the bridge; avoiding setState here also avoids
    // scheduling a competing render before the first native visual-state wait.
    _nativePageLoaded = true;
    await _renderNativeState();

    final channel = _nativeChannel;
    if (channel != null && mounted) {
      await channel.invokeMethod<void>('prepareDisplay');
    }
  }

  void _scheduleNativeRender() {
    if (!mounted ||
        _nativeChannel == null ||
        !_nativePageLoaded ||
        _nativeRenderScheduled) return;
    _nativeRenderScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _nativeRenderScheduled = false;
      if (mounted) unawaited(_renderNativeState());
    });
  }

  Future<void> _renderNativeState() async {
    final channel = _nativeChannel;
    if (!mounted || channel == null || !_nativePageLoaded) return;
    final revision = ++_nativeRenderRevision;
    try {
      final history = await _historyFuture;
      if (!mounted || channel != _nativeChannel || revision != _nativeRenderRevision) return;
      final dark = Theme.of(context).brightness == Brightness.dark;
      final topInset = MediaQuery.viewPaddingOf(context).top.round();
      final payload = <String, Object?>{
        'messages': _messages.asMap().entries.map((entry) {
          final index = entry.key;
          final message = entry.value;
          return <String, Object?>{
            'role': message.role == _AiChatRole.user ? 'user' : 'assistant',
            'text': message.text,
            'isStreaming': message.isStreaming,
            'sources': message.sources,
            'liked': _messageLiked[index] ?? false,
            'disliked': _messageDisliked[index] ?? false,
          };
        }).toList(growable: false),
        'images': _aiImages,
        'sources': _aiSources,
        'history': history,
        'loading': _isLoading,
        'tab': _activeAiTab,
        'pinned': _isCurrentConversationPinned,
        'currentConversationId': _currentConversationId,
        'greeting': _browseItGreetingForNow(context),
        'isDark': dark,
        'safeTop': topInset,
        'safeBottom': 0,
        'accent': _cssColor(accentColor(context)),
        'background': _cssColor(pageBg(context)),
        'surface': _cssColor(settingsCardColor(context)),
        'input': _cssColor(inputBarTone(context)),
        'text': _cssColor(mainText(context)),
        'muted': _cssColor(mutedText(context)),
        'line': _cssColor(lineColor(context)),
        'transcribing': _isTranscribingSpeech,
        'listening': _isSpeechListening,
      };
      await channel.invokeMethod<void>('render', payload);
    } catch (_) {
      // A WebView can be recreated while Flutter is synchronizing its state.
    }
  }

  Future<void> _handleNativeMethodCall(MethodCall call) async {
    if (!mounted || call.method != 'event') return;
    final raw = call.arguments;
    if (raw is! String || raw.isEmpty) return;

    Map<String, dynamic> event;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      event = Map<String, dynamic>.from(decoded);
    } catch (_) {
      return;
    }

    final name = event['event']?.toString() ?? '';
    switch (name) {
      case 'pageLoaded':
        await _onNativePageLoaded();
        break;
      case 'ready':
        if (!_nativeWebViewReady) {
          setState(() => _nativeWebViewReady = true);
        }
        if (widget.initialQuery.trim().isEmpty) {
          Future<void>.delayed(const Duration(milliseconds: 180), () {
            if (mounted && !_isLoading && !_isSpeechListening && !_nativeDrawerOpen) {
              unawaited(
                _nativeChannel?.invokeMethod<void>('focus') ??
                    Future<void>.value(),
              );
            }
          });
        }
        break;
      case 'loadError':
        if (!_nativeWebViewFailed) {
          setState(() => _nativeWebViewFailed = true);
        }
        break;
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
      case 'newConversation':
        await _startNewConversation();
        break;
      case 'stopGeneration':
        _cancelCurrentGeneration();
        break;
      case 'changeTab':
        final index = (event['index'] as num?)?.toInt() ?? 0;
        _selectAiTab(index.clamp(0, 2).toInt());
        break;
      case 'drawerState':
        final open = event['open'] == true;
        if (_nativeDrawerOpen != open) {
          setState(() => _nativeDrawerOpen = open);
        }
        break;
      case 'openConversation':
        final id = event['id']?.toString();
        if (id == null) break;
        final history = await _historyFuture;
        for (final item in history) {
          if (item['id']?.toString() == id) {
            await _openSavedConversation(item);
            break;
          }
        }
        break;
      case 'historyAction':
        final id = event['id']?.toString();
        final action = event['action']?.toString();
        if (id == null || action == null) break;
        final history = await _historyFuture;
        Map<String, dynamic>? item;
        for (final candidate in history) {
          if (candidate['id']?.toString() == id) {
            item = candidate;
            break;
          }
        }
        final selectedItem = item;
        if (selectedItem == null) break;
        switch (action) {
          case 'pin':
            await _setConversationPinned(id, selectedItem['pinned'] != true);
            break;
          case 'rename':
            await _renameSavedConversation(selectedItem);
            break;
          case 'delete':
            await _deleteSavedConversation(selectedItem);
            break;
        }
        break;
      case 'conversationMenu':
        await _handleConversationMenu(event['value']?.toString() ?? '');
        break;
      case 'messageAction':
        final index = (event['index'] as num?)?.toInt();
        final action = event['action']?.toString();
        if (index == null || index < 0 || index >= _messages.length || action == null) break;
        switch (action) {
          case 'copy':
            await Clipboard.setData(ClipboardData(text: _messages[index].text));
            break;
          case 'like':
            setState(() {
              final next = !(_messageLiked[index] ?? false);
              _messageLiked[index] = next;
              if (next) _messageDisliked[index] = false;
            });
            break;
          case 'dislike':
            setState(() {
              final next = !(_messageDisliked[index] ?? false);
              _messageDisliked[index] = next;
              if (next) _messageLiked[index] = false;
            });
            break;
          case 'regenerate':
            await _regenerateAssistant(index);
            break;
        }
        break;
      case 'openLibrary':
        await _showComposerActions();
        break;
      case 'startVoiceInput':
        unawaited(_recordVoicePrompt(autoSubmit: true));
        break;
      case 'openUrl':
        final rawUrl = event['url']?.toString() ?? '';
        final uri = Uri.tryParse(rawUrl);
        if (uri == null ||
            (uri.scheme != 'https' && uri.scheme != 'http') ||
            uri.host.isEmpty) {
          break;
        }
        openOrbitTab(
          context,
          uri.toString(),
          title: event['title']?.toString() ?? uri.host,
        );
        break;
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
    unawaited(_voiceAmplitudeSubscription?.cancel() ?? Future<void>.value());
    unawaited(_voiceRecorder.dispose());
    _voiceLevel.dispose();
    _requestId++;
    _controller.dispose();
    _inputFocus.removeListener(_onComposerFocusChanged);
    _inputFocus.dispose();
    _drawerController.dispose();
    _waveRiseController.dispose();
    _crestRiseController.dispose();
    _waveDriftController.dispose();
    _composerEntranceController.dispose();
    _nativeCreateTimer?.cancel();
    _scrollController.dispose();
    _nativeChannel?.setMethodCallHandler(null);
    _nativeChannel = null;
    _nativeViewId = null;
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
    unawaited(_nativeChannel?.invokeMethod<void>('clearPrompt') ?? Future<void>.value());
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
    unawaited(_nativeChannel?.invokeMethod<void>('clearPrompt') ?? Future<void>.value());
    setState(() {
      _messages.clear();
      _messageLiked.clear();
      _messageDisliked.clear();
      _aiImages = <Map<String, dynamic>>[];
      _aiSources = <Map<String, dynamic>>[];
      _imagesQueryLoaded = null;
      _isLoadingAiImages = false;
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
        'messages': entries.map((m) => <String, Object?>{'role': m.role == _AiChatRole.user ? 'user' : 'assistant', 'text': m.text, 'sources': m.sources}).toList(growable: false),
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
      _scheduleNativeRender();
    } catch (_) {}
  }

  Future<void> _openSavedConversation(Map<String, dynamic> item) async {
    await _saveConversation();
    if (_isLoading) _cancelCurrentGeneration();
    if (!mounted) return;
    final rawMessages = item['messages'];
    if (rawMessages is! List) return;
    final restoredSources = (item['sources'] as List? ?? const <dynamic>[])
        .whereType<Map>()
        .map((value) => Map<String, dynamic>.from(value))
        .toList(growable: false);
    final restoredMessages = rawMessages.whereType<Map>().map((message) {
      final messageSources = (message['sources'] as List? ?? const <dynamic>[])
          .whereType<Map>()
          .map((value) => Map<String, dynamic>.from(value))
          .toList(growable: false);
      return _AiChatMessage(
        role: message['role'] == 'assistant' ? _AiChatRole.assistant : _AiChatRole.user,
        text: message['text']?.toString() ?? '',
        sources: messageSources,
      );
    }).toList(growable: false);
    // Históricos antigos guardavam as fontes apenas no nível da conversa.
    if (restoredSources.isNotEmpty && restoredMessages.every((message) => message.sources.isEmpty)) {
      for (final message in restoredMessages.reversed) {
        if (message.role == _AiChatRole.assistant) {
          message.sources = restoredSources;
          break;
        }
      }
    }
    setState(() {
      _messageLiked.clear();
      _messageDisliked.clear();
      _messages
        ..clear()
        ..addAll(restoredMessages);
      _aiImages = (item['images'] as List? ?? const <dynamic>[])
          .whereType<Map>()
          .map((value) => Map<String, dynamic>.from(value))
          .toList(growable: false);
      _aiSources = restoredSources;
      _imagesQueryLoaded = null;
      _isLoadingAiImages = false;
      _activeAiTab = 0;
      _isLoading = false;
    });
    _currentConversationId = item['id']?.toString();
    _remoteConversationId = item['remoteConversationId']?.toString();
    final savedUserMessages = _messages.where((message) => message.role == _AiChatRole.user).toList(growable: false);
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
      showBrowseItSnackbar(context, SnackBar(content: Text(appText('pin_conversation_missing', context))));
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
            Expanded(child: Text(appText('search_conversation_action', sheetContext), style: TextStyle(color: mainText(sheetContext), fontSize: 17, fontWeight: FontWeight.w700))),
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
                hintText: appText('search_message', sheetContext),
                hintStyle: TextStyle(color: mutedText(sheetContext)),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _NexaTextAction(label: appText('search_action', sheetContext), primary: true, onTap: () => Navigator.of(sheetContext).pop(searchController.text)),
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
                                        hintText: appText('search_conversation', context),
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
                                    ? appText('no_saved_conversations', dialogContext)
                                    : appText('no_conversations_found', dialogContext),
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
      showBrowseItSnackbar(context, SnackBar(content: Text(appText('share_conversation_missing', context))));
      return;
    }
    final transcript = _messages
        .where((message) => !message.isStreaming && message.text.trim().isNotEmpty)
        .map((message) => '${message.role == _AiChatRole.user ? appText('you', context) : 'BrowseIt AI'}:\n${message.text}')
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
    final channel = _nativeChannel;
    if (channel != null) {
      try {
        await channel.invokeMethod<void>('openDrawer');
        return;
      } catch (_) {}
    }
    try {
      await _drawerController.animateTo(
        1,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    } on TickerCanceled {}
  }

  Future<void> _closeDrawer() async {
    if (!mounted) return;
    final channel = _nativeChannel;
    if (channel != null) {
      try {
        await channel.invokeMethod<void>('closeDrawer');
      } catch (_) {}
      if (_nativeDrawerOpen && mounted) {
        setState(() => _nativeDrawerOpen = false);
      }
      return;
    }
    if (_drawerController.value <= 0) return;
    try {
      await _drawerController.animateTo(
        0,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    } on TickerCanceled {}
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
        title: appText('diag_ai_drawer_drag_title', context),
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
        title: appText('diag_ai_drawer_end_title', context),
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
    if (delta.inMinutes < 1) return appText('now', context);
    if (delta.inHours < 1) return appText('minutes_ago', context).replaceAll('{count}', delta.inMinutes.toString());
    if (delta.inDays < 1) return appText('hours_ago', context).replaceAll('{count}', delta.inHours.toString());
    if (delta.inDays < 7) return appText('days_ago', context).replaceAll('{count}', delta.inDays.toString());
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
          Align(alignment: Alignment.centerLeft, child: Text(appText('add_shortcut', sheetContext), style: TextStyle(color: mainText(sheetContext), fontSize: 17, fontWeight: FontWeight.w700))),
          const SizedBox(height: 12),
          Container(padding: const EdgeInsets.symmetric(horizontal: 14), decoration: BoxDecoration(color: pillColor(sheetContext), borderRadius: BorderRadius.circular(14)), child: TextField(controller: controller, autofocus: true, keyboardType: TextInputType.url, textInputAction: TextInputAction.done, onSubmitted: (value) => Navigator.pop(sheetContext, value), style: TextStyle(color: mainText(sheetContext)), decoration: InputDecoration(border: InputBorder.none, hintText: 'https://exemplo.com', hintStyle: TextStyle(color: mutedText(sheetContext))))),
          const SizedBox(height: 12),
          _NexaTextAction(label: appText('add', sheetContext), primary: true, onTap: () => Navigator.pop(sheetContext, controller.text.trim())),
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
          Text((item['title']?.toString() ?? appText('conversation', sheetContext)).trim(), maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(color: mainText(sheetContext), fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          _sheetItem(sheetContext, 'new-chat', appText('open_conversations', sheetContext), 'open'),
          _sheetItem(sheetContext, 'pin', pinned ? appText('unpin_conversation', sheetContext) : appText('pin_conversation', sheetContext), 'pin'),
          _sheetItem(sheetContext, 'edit', appText('rename_conversation', sheetContext), 'rename'),
          _sheetItem(sheetContext, 'trash', appText('delete', sheetContext), 'delete', danger: true),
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
          Text(appText('rename_conversation', sheetContext), style: TextStyle(color: mainText(sheetContext), fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          Container(padding: const EdgeInsets.symmetric(horizontal: 14), decoration: BoxDecoration(color: pillColor(sheetContext), borderRadius: BorderRadius.circular(14)), child: TextField(controller: controller, autofocus: true, style: TextStyle(color: mainText(sheetContext)), decoration: InputDecoration(border: InputBorder.none, hintText: appText('conversation_name', sheetContext), hintStyle: TextStyle(color: mutedText(sheetContext))))),
          const SizedBox(height: 12),
          _NexaTextAction(label: appText('save_action', sheetContext), primary: true, onTap: () => Navigator.of(sheetContext).pop(controller.text.trim())),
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
          Text(appText('delete_conversation_title', sheetContext), style: TextStyle(color: mainText(sheetContext), fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 7),
          Text(appText('delete_conversation_description', sheetContext), textAlign: TextAlign.center, style: TextStyle(color: mutedText(sheetContext), fontSize: 13)),
          const SizedBox(height: 16),
          Row(children: [Expanded(child: _NexaTextAction(label: appText('cancel', sheetContext), onTap: () => Navigator.pop(sheetContext, false))), const SizedBox(width: 10), Expanded(child: _NexaTextAction(label: appText('delete', sheetContext), danger: true, onTap: () => Navigator.pop(sheetContext, true)))]),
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
                            _drawerSquareAction(context, 'settings', appText('personalize', context), () => _openDrawerPage(const SettingsScreen())),
                            const SizedBox(width: 10),
                            _drawerSquareAction(context, 'folder-open', appText('library', context), () => _openDrawerPage(const DocumentsScreen())),
                            const SizedBox(width: 10),
                            _drawerSquareAction(context, 'ai-models', appText('ai_models', context), () => _openDrawerPage(const AiModelsScreen())),
                          ])),
                          _drawerShortcutsSection(context),
                          if (items.isEmpty)
                            Padding(padding: const EdgeInsets.fromLTRB(24, 36, 24, 24), child: Text(appText('no_conversations_yet', context), textAlign: TextAlign.center, style: TextStyle(color: mutedText(context), fontSize: 14))),
                        ],
                        if (pinned.isNotEmpty) ...[
                          _drawerGroupHeader(appText('pinned_conversations', context), _pinnedExpanded, () => setState(() => _pinnedExpanded = !_pinnedExpanded)),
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
                          _drawerGroupHeader(appText('all_conversations', context), _recentExpanded, () => setState(() => _recentExpanded = !_recentExpanded)),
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
                decoration: BoxDecoration(color: pageBg(context), border: Border(bottom: BorderSide(color: lineColor(context).withOpacity(.10)))),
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
              child: Row(children: [AppSvgIcon('search', size: 20, color: mutedText(context)), const SizedBox(width: 10), Text(appText('search_action', context), style: TextStyle(color: mutedText(context), fontSize: 15))]),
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
          _sheetItem(sheetContext, 'folder-open', appText('library', sheetContext), 'library'),
          _sheetItem(sheetContext, 'settings', appText('personalize', sheetContext), 'settings'),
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
      _aiImages = <Map<String, dynamic>>[];
      _aiSources = <Map<String, dynamic>>[];
      _imagesQueryLoaded = null;
      _isLoadingAiImages = false;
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
      if (answer.isEmpty) throw StateError(appText('ai_openrouter_empty_response', context));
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
        _imagesQueryLoaded = images.isNotEmpty ? clean : null;
        _messages.last.text = answer;
        _messages.last.sources = sources;
        _messages.last.isStreaming = false;
        _isLoading = false;
      });
      unawaited(_saveConversation());
      unawaited(BrowseItNotifications.aiResponse(clean, answer));
      if (_activeAiTab == 1 && images.isEmpty) {
        unawaited(_loadAiImagesForCurrentQuery());
      }
    } catch (error, stackTrace) {
      if (!mounted || request != _requestId) return;
      await DiagnosticsService.record(
        area: 'ai',
        title: appText('ai_openrouter_error_title', context),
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
        _messages.last.text = message.isEmpty ? appText('answer_failed', context) : message;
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
            Text(_browseItGreetingForNow(context), textAlign: TextAlign.center, style: TextStyle(color: mainText(context), fontSize: 20, fontWeight: FontWeight.w400)),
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
          if (waiting)
            Row(mainAxisSize: MainAxisSize.min, children: [const BrowseItLoader(size: 23, strokeWidth: 2.4), const SizedBox(width: 10), Text(appText('searching_answer', context), style: TextStyle(color: mutedText(context), fontSize: 13))])
          else
            RichAiText(text: message.text, bodyTextStyle: TextStyle(color: mainText(context), fontSize: 15, height: 1.45)),
          if (!message.isStreaming && message.sources.isNotEmpty)
            _buildMessageSources(context, message.sources),
          if (!message.isStreaming && message.text.trim().isNotEmpty) ...[
            const SizedBox(height: 9),
            Row(children: [
              _messageAction('thumbs_up', () => setState(() { final next = !(_messageLiked[index] ?? false); _messageLiked[index] = next; if (next) _messageDisliked[index] = false; }), selected: _messageLiked[index] ?? false),
              const SizedBox(width: 7),
              _messageAction('thumbs_down', () => setState(() { final next = !(_messageDisliked[index] ?? false); _messageDisliked[index] = next; if (next) _messageLiked[index] = false; }), selected: _messageDisliked[index] ?? false),
              const SizedBox(width: 7),
              _messageAction('copy', () => Clipboard.setData(ClipboardData(text: message.text))),
              const SizedBox(width: 7),
              _messageAction('refresh', () => unawaited(_regenerateAssistant(index))),
            ]),
          ],
        ]),
      ),
    );
  }

  Widget _buildMessageSources(BuildContext context, List<Map<String, dynamic>> sources) {
    if (sources.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(appText('ai_tab_sources', context), style: TextStyle(color: mutedText(context), fontSize: 11.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 7),
          for (final source in sources.take(5)) ...[
            _AiInlineSourceCard(source: source),
            const SizedBox(height: 7),
          ],
        ],
      ),
    );
  }

  Widget _buildTopBar(BuildContext context) {
    final color = mainText(context);
    final surface = pillColor(context);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final tabsWidth = math.max(130.0, math.min(screenWidth - 118.0, 220.0)).toDouble();

    Widget roundedAction({required Widget icon, required String label, required VoidCallback onTap}) {
      return Semantics(
        button: true,
        label: label,
        child: Container(
          width: 43,
          height: 43,
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(17),
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(.13), blurRadius: 12, offset: const Offset(0, 3))],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(17),
            child: Stack(children: [
              Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _InsetAccentGlowPainter(accentColor(context).withOpacity(.35), 17)))),
              Material(
                color: Colors.transparent,
                child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(17), child: Center(child: icon)),
              ),
            ]),
          ),
        ),
      );
    }

    return SizedBox(
      height: 45,
      child: Row(children: [
        roundedAction(
          label: appText('open_conversations', context),
          onTap: () => unawaited(_openDrawer()),
          icon: AppSvgIcon('menu', size: 22, color: color),
        ),
        const Spacer(),
        SizedBox(width: tabsWidth, height: 44, child: _buildAiTabs(context)),
        const Spacer(),
        Container(
          width: 43,
          height: 43,
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(17),
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(.13), blurRadius: 12, offset: const Offset(0, 3))],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(17),
            child: Stack(children: [
              Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _InsetAccentGlowPainter(accentColor(context).withOpacity(.35), 17)))),
              Center(child: LooplyPopupMenuButton<String>(
                tooltip: appText('conversation_options', context),
                svgIcon: 'more-vertical',
                iconColor: color,
                menuWidth: 220,
                actions: <LooplyPopupAction<String>>[
                  LooplyPopupAction(value: 'new', label: appText('new_conversation', context), svgIcon: 'new-chat'),
                  LooplyPopupAction(value: 'pin', label: _isCurrentConversationPinned ? appText('unpin_conversation', context) : appText('pin_conversation', context), svgIcon: 'pin'),
                  LooplyPopupAction(value: 'search', label: appText('search_conversation_action', context), svgIcon: 'search'),
                  LooplyPopupAction(value: 'share', label: appText('share_action', context), svgIcon: 'share'),
                  LooplyPopupAction(value: 'close', label: appText('close_chat', context), svgIcon: 'close'),
                ],
                onSelected: (value) => unawaited(_handleConversationMenu(value)),
              )),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _buildAiTabs(BuildContext context) {
    return BrowseItSlidingTabs(
      labels: <String>[appText('ai_tab_answer', context), appText('ai_tab_images', context)],
      selectedIndex: _activeAiTab,
      height: 44,
      fontSize: 11.5,
      borderRadius: 14,
      onSelected: _selectAiTab,
    );
  }

  void _selectAiTab(int index) {
    if (_activeAiTab == index) return;
    setState(() => _activeAiTab = index);
    if (index == 1 && _aiImages.isEmpty) unawaited(_loadAiImagesForCurrentQuery());
  }

  Future<void> _loadAiImagesForCurrentQuery() async {
    if (_isLoadingAiImages || _isLoading) return;
    String query = '';
    for (final message in _messages.reversed) {
      if (message.role == _AiChatRole.user) { query = message.text.trim(); break; }
    }
    if (query.isEmpty || _imagesQueryLoaded == query) return;
    final requestId = _requestId;
    setState(() => _isLoadingAiImages = true);
    try {
      final images = await BrowseItCloudSync.searchAiImages(query, conversationId: _remoteConversationId);
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _aiImages = images;
        _imagesQueryLoaded = query;
        _isLoadingAiImages = false;
      });
      unawaited(_saveConversation());
    } catch (error, stackTrace) {
      if (!mounted || requestId != _requestId) return;
      setState(() => _isLoadingAiImages = false);
      unawaited(DiagnosticsService.record(
        area: 'ai',
        title: appText('diag_ai_message_action_title', context),
        error: error,
        stackTrace: stackTrace,
        metadata: <String, Object?>{'phase': 'serper_images'},
      ));
    }
  }

  Future<void> _recordVoicePrompt({bool autoSubmit = false}) async {
    if (_isLoading || _isTranscribingSpeech || _isSpeechListening) return;

    File? audioFile;
    var shouldTranscribe = false;
    try {
      final permitted = await _voiceRecorder.hasPermission();
      if (!permitted) {
        if (mounted) {
          showBrowseItSnackbar(context, SnackBar(content: Text(appText('microphone_permission', context))));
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
      if (mounted) setState(() => _isSpeechListening = false);

      if (!shouldTranscribe) {
        final path = recordedPath ?? audioFile.path;
        final discarded = File(path);
        if (await discarded.exists()) await discarded.delete();
        return;
      }

      final path = recordedPath ?? audioFile.path;
      audioFile = File(path);
      if (!await audioFile.exists()) {
        throw StateError(appText('recording_not_saved', context));
      }
      final byteLength = await audioFile.length();
      if (byteLength < 512) {
        throw StateError(appText('speech_not_detected', context));
      }
      if (byteLength > 3.3 * 1024 * 1024) {
        throw StateError(appText('recording_too_large', context));
      }

      if (mounted) setState(() => _isTranscribingSpeech = true);
      final audioBase64 = base64Encode(await audioFile.readAsBytes());
      final transcript = await BrowseItCloudSync.transcribeAiAudio(
        audioBase64: audioBase64,
        format: 'wav',
      );
      if (!mounted) return;
      if (transcript.trim().isEmpty) {
        showBrowseItSnackbar(context, SnackBar(content: Text(appText('no_words_recognized', context))));
        return;
      }

      final existing = _controller.text.trim();
      final combined = <String>[existing, transcript.trim()].where((value) => value.isNotEmpty).join(' ');
      _controller.value = TextEditingValue(
        text: combined,
        selection: TextSelection.collapsed(offset: combined.length),
      );
      unawaited(_nativeChannel?.invokeMethod<void>('setPrompt', combined) ?? Future<void>.value());
      setState(() {});
      if (autoSubmit) {
        _submit(combined);
      } else {
        unawaited(_nativeChannel?.invokeMethod<void>('focus'));
      }
    } catch (error, stackTrace) {
      if (mounted) {
        showBrowseItSnackbar(context, SnackBar(content: Text(appText('transcription_failed', context).replaceAll('{error}', error.toString()))));
      }
      unawaited(DiagnosticsService.record(
        area: 'ai',
        title: appText('diag_ai_voice_transcribe_title', context),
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
      if (mounted) setState(() => _isTranscribingSpeech = false);
    }
  }

  bool _composerWraps(BuildContext context, double stackWidth) {
    final value = _controller.text;
    if (value.contains('\n')) return true;
    if (value.isEmpty) return false;
    final style = TextStyle(
      color: mainText(context),
      fontSize: 15,
      height: 1.4,
      letterSpacing: -.15,
    );
    final painter = TextPainter(
      text: TextSpan(text: value, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: math.max(90.0, stackWidth - 142).toDouble());
    return painter.height > 22.5;
  }

  Widget _buildComposer(BuildContext context) {
    final hasText = _controller.text.trim().isNotEmpty;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = mutedText(context);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final stackWidth = math.min(screenWidth - 36, 470.0).toDouble();
    final isMultiline = _composerWraps(context, stackWidth);

    Widget plusButton({required bool pill}) {
      return Semantics(
        button: true,
        label: appText('attach_file_library', context),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _showComposerActions,
          child: Container(
            width: pill ? 46 : 40,
            height: pill ? 36 : 40,
            alignment: Alignment.center,
            decoration: pill
                ? BoxDecoration(
                    color: pillColor(context),
                    border: Border.all(color: lineColor(context).withOpacity(.70)),
                    borderRadius: BorderRadius.circular(999),
                  )
                : null,
            child: AppSvgIcon('plus', size: pill ? 19 : 21, color: muted),
          ),
        ),
      );
    }

    Widget roundAction() {
      final actionColor = _isLoading
          ? (isDark ? Colors.white : accentColor(context))
          : hasText
              ? accentColor(context).withOpacity(.14)
              : (_isSpeechListening ? accentColor(context).withOpacity(.16) : accentColor(context).withOpacity(.12));
      final foreground = _isLoading
          ? (isDark ? Colors.black : Colors.white)
          : hasText || _isSpeechListening
              ? accentColor(context)
              : accentColor(context);
      return Semantics(
        button: true,
        label: _isLoading
            ? appText('stop_response', context)
            : hasText
                ? appText('send_message', context)
                : appText('dictate_by_voice', context),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _isLoading
              ? _cancelCurrentGeneration
              : _isTranscribingSpeech
                  ? null
                  : hasText
                      ? () => _submit(_controller.text)
                      : () => unawaited(_recordVoicePrompt(autoSubmit: true)),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 230),
            curve: Curves.easeOutCubic,
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: actionColor, shape: BoxShape.circle),
            child: _isTranscribingSpeech
                ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: foreground))
                : _isLoading
                    ? Icon(Icons.stop_rounded, size: 17, color: foreground)
                    : hasText
                        ? AppSvgIcon('arrow-up', size: 21, color: foreground)
                        : AppSvgIcon('microphone', size: 21, color: foreground),
          ),
        ),
      );
    }

    final surface = isDark ? const Color(0xFF202124) : Colors.white;
    final border = lineColor(context).withOpacity(isDark ? .62 : .72);
    final composerRadius = isMultiline ? 27.0 : 9999.0;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: surface,
        border: Border.all(color: border, width: 1),
        borderRadius: BorderRadius.circular(composerRadius),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(isDark ? .32 : .14), blurRadius: 27, offset: const Offset(0, 9)),
          BoxShadow(color: Colors.black.withOpacity(isDark ? .12 : .045), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(composerRadius),
        child: Stack(children: [
          Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _InsetAccentGlowPainter(accentColor(context).withOpacity(.35), composerRadius)))),
          Padding(
            padding: EdgeInsets.fromLTRB(10, isMultiline ? 10 : 8, 9, 8),
            child: AnimatedSize(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(crossAxisAlignment: isMultiline ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
            Expanded(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: isMultiline ? 54 : 48, maxHeight: isMultiline ? 132 : 48),
                child: TextField(
                  controller: _controller,
                  focusNode: _inputFocus,
                  minLines: 1,
                  maxLines: isMultiline ? 5 : 1,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.send,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: _submit,
                  style: TextStyle(color: mainText(context), fontSize: 15.5, letterSpacing: -.15, height: 1.4),
                  cursorColor: accentColor(context),
                  decoration: InputDecoration(
                    hintText: appText('ai_prompt_anything', context),
                    hintStyle: TextStyle(color: muted.withOpacity(.92), fontSize: 15.5),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.fromLTRB(5, isMultiline ? 9 : 13, 5, 8),
                  ),
                ),
              ),
            ),
            if (!isMultiline) ...[
              const SizedBox(width: 3),
              plusButton(pill: false),
              const SizedBox(width: 3),
              roundAction(),
            ],
          ]),
          if (isMultiline) ...[
            const SizedBox(height: 3),
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 0, 1, 0),
              child: Row(children: [
                plusButton(pill: true),
                const Spacer(),
                roundAction(),
              ]),
            ),
          ],
              ]),
            ),
          ),
        ]),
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
          child: _isLoadingAiImages
              ? const BrowseItLoader(size: 25, strokeWidth: 2.4)
              : Text(
            appText('ai_images_placeholder', context),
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
      itemCount: _aiImages.length.clamp(0, 100).toInt(),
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


  double _responseCardHeight(BuildContext context) {
    final media = MediaQuery.of(context);
    final maxHeight = math.max(150.0, math.min(math.min(media.size.height * .56, 620.0), media.size.height - media.viewInsets.bottom - 210.0)).toDouble();
    if (_activeAiTab != 0) return maxHeight;
    final usableWidth = math.max(180.0, math.min(media.size.width - 76.0, 430.0)).toDouble();
    final charsPerLine = math.max(22.0, usableWidth / 7.3).toDouble();
    var estimatedBody = 22.0;
    for (final message in _messages) {
      final lines = message.text.isEmpty
          ? 2
          : math.max(1, (message.text.length / charsPerLine).ceil() + '\n'.allMatches(message.text).length);
      estimatedBody += math.min(lines, 70).toDouble() * 21.5 + (message.role == _AiChatRole.user ? 27.0 : 40.0);
      if (message.role == _AiChatRole.assistant && message.sources.isNotEmpty) {
        estimatedBody += 24.0 + math.min(message.sources.length, 5) * 58.0;
      }
    }
    if (_isLoading) estimatedBody += 42;
    final minHeight = math.min(150.0, maxHeight).toDouble();
    return (estimatedBody + 18.0).clamp(minHeight, maxHeight).toDouble();
  }

  Widget _buildResponseCard(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? settingsCardColor(context) : Colors.white;
    final maxCardHeight = _responseCardHeight(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      height: maxCardHeight,
      width: double.infinity,
      decoration: BoxDecoration(
        color: surface,
        border: Border.all(color: lineColor(context).withOpacity(isDark ? .65 : .78), width: .8),
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(isDark ? .34 : .13), blurRadius: 30, offset: const Offset(0, 11)),
          BoxShadow(color: Colors.black.withOpacity(isDark ? .12 : .045), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _InsetAccentGlowPainter(accentColor(context).withOpacity(.35), 30)))),
        Column(children: [
          Expanded(
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(30)),
              child: _activeAiTab == 1
                  ? _buildAiImages(context, 0, 14)
                  : ListView.separated(
                      controller: _scrollController,
                      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
                      itemCount: _messages.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 0),
                      itemBuilder: (context, index) {
                        final message = _messages[index];
                        return RepaintBoundary(
                          child: message.role == _AiChatRole.user
                              ? _buildUserBubble(context, message)
                              : _buildAssistantMessage(context, message, index),
                        );
                      },
                    ),
            ),
          ),
        ]),
      ]),
    );
  }

  Widget _buildOverlayWaves() {
    return LayoutBuilder(
      builder: (context, constraints) => AnimatedBuilder(
        animation: Listenable.merge(<Listenable>[_waveRiseController, _crestRiseController, _waveDriftController]),
        builder: (context, _) {
          final width = constraints.maxWidth;
          final height = constraints.maxHeight;
          final rise = Curves.easeOutCubic.transform(_waveRiseController.value);
          final crestRise = Curves.easeOutCubic.transform(_crestRiseController.value);
          final drift = _waveDriftController.value;
          final waveHeight = math.min(height * .91, 900.0).toDouble();
          final crestHeight = math.min(height * .76, 730.0).toDouble();
          return Stack(clipBehavior: Clip.none, children: [
            Positioned(
              left: -width * .22,
              right: -width * .22,
              bottom: -height * .16,
              height: waveHeight,
              child: IgnorePointer(
                child: Transform.translate(
                  offset: Offset((drift - .5) * width * .024, (1 - rise) * waveHeight * .58),
                  child: Transform.scale(
                    scaleY: .38 + rise * .62,
                    child: CustomPaint(
                      painter: _AiOverlayWavePainter(crest: false, opacity: rise, drift: drift),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: -width * .34,
              right: -width * .34,
              bottom: -height * .23,
              height: crestHeight,
              child: IgnorePointer(
                child: Transform.translate(
                  offset: Offset((.5 - drift) * width * .036, (1 - crestRise) * crestHeight * .72 + 10),
                  child: Transform.scale(
                    scaleY: .30 + crestRise * .70,
                    child: CustomPaint(
                      painter: _AiOverlayWavePainter(crest: true, opacity: crestRise * .72, drift: drift),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ),
          ]);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;

    return PopScope<void>(
      canPop: !_nativeDrawerOpen,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _nativeDrawerOpen) {
          unawaited(_closeDrawer());
        }
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: pageBg(context),
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (_createNativeView)
              AndroidView(
                viewType: 'browseit/ai_webview',
                creationParams: <String, Object>{
                  'isDark': dark,
                  'safeTop': MediaQuery.viewPaddingOf(context).top.round(),
                  'safeBottom': 0,
                  'accent': _cssColor(accentColor(context)),
                },
                creationParamsCodec: const StandardMessageCodec(),
                onPlatformViewCreated: _onNativePlatformViewCreated,
              ),
            if (!_nativeWebViewReady)
              Positioned.fill(
                child: ColoredBox(
                  color: pageBg(context),
                  child: Center(
                    child: _nativeWebViewFailed
                        ? Text(
                            'Não foi possível carregar a IA.',
                            style: TextStyle(color: mutedText(context), fontSize: 13),
                          )
                        : const BrowseItLoader(size: 34, strokeWidth: 3),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

}
class _AiOverlayWavePainter extends CustomPainter {
  const _AiOverlayWavePainter({required this.crest, required this.opacity, required this.drift});

  final bool crest;
  final double opacity;
  final double drift;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || opacity <= 0) return;
    final rect = Offset.zero & size;
    final oval = Rect.fromLTWH(
      size.width * (crest ? .02 : .04),
      size.height * (crest ? .23 : .16),
      size.width * (crest ? .96 : .92),
      size.height * 1.18,
    ).shift(Offset((drift - .5) * size.width * (crest ? .028 : .018), 0));
    final colors = crest
        ? <Color>[
            const Color(0x4D202329),
            const Color(0x2620242A),
            const Color(0x16101418),
            Colors.transparent,
          ]
        : <Color>[
            const Color(0x70202024),
            const Color(0x52202024),
            const Color(0x2812161B),
            Colors.transparent,
          ];
    final stops = crest ? const <double>[0, .38, .66, 1] : const <double>[0, .34, .63, 1];
    canvas.saveLayer(rect, Paint());
    final glow = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0, .72),
        radius: crest ? 1.05 : .98,
        colors: colors.map((color) => color.withOpacity(color.opacity * opacity)).toList(growable: false),
        stops: stops,
      ).createShader(oval);
    canvas.drawOval(oval, glow);
    final mask = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: <Color>[Colors.black, Colors.black, Color(0xCC000000), Color(0x47000000), Colors.transparent],
        stops: <double>[0, .43, .65, .82, 1],
      ).createShader(rect)
      ..blendMode = BlendMode.dstIn;
    canvas.drawRect(rect, mask);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AiOverlayWavePainter oldDelegate) =>
      oldDelegate.crest != crest || oldDelegate.opacity != opacity || oldDelegate.drift != drift;
}

class _AiInlineSourceCard extends StatelessWidget {
  const _AiInlineSourceCard({required this.source});
  final Map<String, dynamic> source;

  @override
  Widget build(BuildContext context) {
    final rawUrl = (source['link'] ?? source['url'] ?? '').toString().trim();
    final parsedUri = Uri.tryParse(rawUrl);
    final Uri? uri = parsedUri != null &&
            (parsedUri.scheme == 'https' || parsedUri.scheme == 'http') &&
            parsedUri.host.isNotEmpty
        ? parsedUri
        : null;
    final title = (source['title'] ?? (uri?.host ?? appText('ai_tab_sources', context))).toString().trim();
    final snippet = (source['snippet'] ?? source['description'] ?? '').toString().trim();
    final host = (uri?.host ?? '').replaceFirst(RegExp(r'^www\.'), '');

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: uri == null ? null : () => openOrbitTab(context, uri!.toString(), title: title),
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          decoration: BoxDecoration(
            color: settingsCardColor(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: lineColor(context).withOpacity(.55), width: .7),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(.055), blurRadius: 8, offset: const Offset(0, 2)),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(7),
                  child: SizedBox(width: 28, height: 28, child: _AiSourceFavicon(url: uri?.toString() ?? '')),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title.isEmpty ? host : title, maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: mainText(context), fontSize: 12.2, fontWeight: FontWeight.w600, height: 1.2)),
                      if (snippet.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(snippet, maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: mutedText(context), fontSize: 11, height: 1.25)),
                      ],
                      if (host.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(host, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: mutedText(context).withOpacity(.82), fontSize: 10.5)),
                      ],
                    ],
                  ),
                ),
                if (uri != null) ...[
                  const SizedBox(width: 7),
                  Icon(Icons.open_in_new_rounded, size: 16, color: mutedText(context)),
                ],
              ],
            ),
          ),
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
        showBrowseItSnackbar(context, SnackBar(content: Text('${appText('recording_action_failed', context).replaceAll('{action}', appText(_paused ? 'resume_recording' : 'pause_recording', context)).replaceAll('{error}', error.toString())}')));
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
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
                Text(_paused ? appText('recording_paused', context) : appText('listening', context), style: TextStyle(color: text, fontSize: 16, fontWeight: FontWeight.w700)),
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
            Text(_paused ? appText('voice_recording_tip_paused', context) : appText('voice_recording_tip', context), textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 12.5, height: 1.4)),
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
                  child: Text(appText('cancel', context)),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _changingPause ? null : _togglePause,
                  icon: Icon(_paused ? Icons.play_arrow_rounded : Icons.pause_rounded, size: 18),
                  label: Text(_paused ? appText('resume', context) : appText('pause', context)),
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
                  child: Text(appText('confirm_ok', context)),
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
        title: appText('diag_ai_drawer_action_title', context),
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

class _InsetAccentGlowPainter extends CustomPainter {
  const _InsetAccentGlowPainter(this.color, this.radius);
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final outerRadius = math.min(radius, size.shortestSide / 2).toDouble();
    final clip = RRect.fromRectAndRadius(bounds, Radius.circular(outerRadius));
    final inset = math.min(13.0, size.shortestSide * .23).toDouble();
    final innerRect = bounds.deflate(inset);
    if (innerRect.width <= 0 || innerRect.height <= 0) return;
    final innerRadius = math.max(0.0, outerRadius - inset).toDouble();
    final glowPath = RRect.fromRectAndRadius(innerRect, Radius.circular(innerRadius));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = inset * 2 + 5;
    canvas.save();
    canvas.clipRRect(clip);
    canvas.drawRRect(glowPath, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _InsetAccentGlowPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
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
        title: appText('diag_ai_message_action_title', context),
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
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _pressed || widget.selected ? accentColor(context).withOpacity(.13) : pillColor(context).withOpacity(.72),
          shape: BoxShape.circle,
          border: Border.all(color: lineColor(context).withOpacity(.68), width: .7),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(.09), blurRadius: 7, offset: const Offset(0, 2))],
        ),
        child: _iconForAction(widget.asset, widget.selected ? accentColor(context) : color),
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
        title: appText('diag_ai_saved_conversation_title', context),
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
        title: appText('diag_ai_chat_action_title', context),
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


String _browseItGreetingForNow(BuildContext context) {
  final now = DateTime.now();
  final hour = now.hour;
  final weekday = now.weekday;
  final key = hour < 5
      ? 'ai_greeting_early'
      : hour < 12
          ? 'ai_greeting_morning'
          : hour < 14
              ? 'ai_greeting_noon'
              : hour < 19
                  ? 'ai_greeting_afternoon'
                  : hour < 23
                      ? 'ai_greeting_evening'
                      : 'ai_greeting_late';
  var greeting = appText(key, context);
  if (weekday == DateTime.friday && hour >= 16) {
    greeting = appText('friday_greeting', context);
  } else if (weekday == DateTime.saturday || weekday == DateTime.sunday) {
    greeting = appText('weekend_greeting', context);
  }
  return greeting;
}
