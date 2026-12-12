import 'dart:async';
import 'dart:convert';
import 'dart:ui' show ImageFilter;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:material_ui/material_ui.dart';


import '../localization.dart';
import '../models.dart';
import '../theme.dart';
import '../services/local_ai_models_service.dart';
import '../services/browseit_notifications.dart';
import '../services/diagnostics_service.dart';
import '../widgets/material_symbols.dart';
import '../widgets/rich_ai_text.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/looply_loader.dart';
import '../shell/slide_up_push_route.dart';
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

class _BrowseItAiScreenState extends State<BrowseItAiScreen> {
  late final TextEditingController _controller;
  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _isSpeechListening = false;
  bool _speechAutoSubmit = false;
  String _speechBaseText = '';
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final GlobalKey _headerMenuAnchorKey = GlobalKey();
  late final FocusNode _composerFocusNode;
  bool _pinnedExpanded = true;
  bool _allExpanded = true;
  String? _currentConversationTitle;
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
    _composerFocusNode = FocusNode()..addListener(_onComposerFocusChanged);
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
    _composerFocusNode.removeListener(_onComposerFocusChanged);
    _composerFocusNode.dispose();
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
    if (_isLoading) {
      await LocalAiModelsService.stopGeneration();
      if (LocalAiModelsService.isGenerating) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(appText('generation_stopping'))));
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
    _currentConversationTitle = null;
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
        'title': (_currentConversationTitle ?? entries.firstWhere((m) => m.role == _AiChatRole.user, orElse: () => entries.first).text).trim(),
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
    _currentConversationTitle = item['title']?.toString();
    _isCurrentConversationPinned = item['pinned'] == true;
    _scaffoldKey.currentState?.closeDrawer();
    _scrollToBottom();
  }

  Future<void> _togglePinnedConversation() async {
    if (_messages.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(appText('empty_pin_message'))));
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(appText('empty_search_message'))));
      return;
    }
    final searchController = TextEditingController();
    final query = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: popupSurfaceColor(dialogContext),
        surfaceTintColor: Colors.transparent,
        title: Text(appText('search_in_conversation'), style: TextStyle(color: mainText(dialogContext))),
        content: TextField(
          controller: searchController,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
          style: TextStyle(color: mainText(dialogContext)),
          decoration: InputDecoration(hintText: appText('search_message_hint'), hintStyle: TextStyle(color: mutedText(dialogContext))),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: Text(appText('cancel'))),
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(searchController.text), child: Text(appText('search'))),
        ],
      ),
    );
    searchController.dispose();
    if (query == null || query.trim().isEmpty || !mounted) return;
    final needle = query.trim().toLowerCase();
    final matches = _messages.where((message) => message.text.toLowerCase().contains(needle)).toList(growable: false);
    if (matches.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(appText('empty_search_results'))));
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: popupSurfaceColor(dialogContext),
        surfaceTintColor: Colors.transparent,
        title: Text('${matches.length} ${appText('search_results')}', style: TextStyle(color: mainText(dialogContext))),
        content: SizedBox(
          width: 360,
          height: 300,
          child: ListView.separated(
            itemCount: matches.length,
            separatorBuilder: (_, __) => Divider(color: lineColor(dialogContext)),
            itemBuilder: (context, index) => Text(matches[index].text, style: TextStyle(color: mainText(context), fontSize: 13, height: 1.4)),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: Text(appText('close')))],
      ),
    );
  }

  Future<void> _shareConversation() async {
    if (_messages.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(appText('empty_share_message'))));
      return;
    }
    final transcript = _messages
        .where((message) => !message.isStreaming && message.text.trim().isNotEmpty)
        .map((message) => '${message.role == _AiChatRole.user ? appText('user_label') : appText('assistant_label')}:\n${message.text}')
        .join('\n\n');
    await SharePlus.instance.share(ShareParams(text: transcript, title: appText('share_conversation')));
  }

  Future<void> _handleConversationMenu(String value) async {
    switch (value) {
      case 'new':
        await _startNewConversation();
        break;
      case 'rename':
        await _renameCurrentConversation();
        break;
      case 'delete':
        await _deleteCurrentConversation();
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

  Future<void> _renameCurrentConversation() async {
    if (_messages.isEmpty) return;
    await _saveConversation();
    final id = _currentConversationId;
    if (id == null) return;
    await _renameSavedConversation(<String, dynamic>{
      'id': id,
      'title': _currentConversationTitle ?? _messages.first.text,
    });
  }

  Future<void> _deleteCurrentConversation() async {
    if (_messages.isEmpty) return;
    await _saveConversation();
    final id = _currentConversationId;
    if (id == null) return;
    await _deleteSavedConversation(<String, dynamic>{
      'id': id,
      'title': _currentConversationTitle ?? _messages.first.text,
    });
  }

  void _openDrawerPage(Widget page) {
    _scaffoldKey.currentState?.closeDrawer();
    Navigator.of(context).push<void>(BrowseItSlideUpRoute<void>(builder: (_) => page));
  }

  Widget _drawerQuickAction(
    BuildContext context, {
    required String icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Material(
        color: panelColor(context),
        borderRadius: BorderRadius.circular(17),
        child: InkWell(
          borderRadius: BorderRadius.circular(17),
          onTap: onTap,
          child: SizedBox(
            height: 82,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 11),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppSvgIcon(icon, size: 22, color: accentColor(context)),
                  const SizedBox(height: 8),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: mainText(context),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _drawerSectionHeader(
    BuildContext context,
    String label,
    bool expanded,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Row(
          children: [
            Text(
              label,
              style: TextStyle(
                color: mutedText(context),
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: .35,
              ),
            ),
            const Spacer(),
            AnimatedRotation(
              turns: expanded ? .5 : 0,
              duration: const Duration(milliseconds: 200),
              child: AppSvgIcon(
                'chevron-down',
                size: 16,
                color: mutedText(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _conversationTimeLabel(Map<String, dynamic> item) {
    final date = DateTime.tryParse(item['updatedAt']?.toString() ?? '');
    if (date == null) return '';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(date.year, date.month, date.day);
    final difference = today.difference(day).inDays;
    if (difference == 0) {
      return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    }
    if (difference == 1) return appText('yesterday');
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  Widget _drawerConversationTile(BuildContext context, Map<String, dynamic> item) {
    final id = item['id']?.toString();
    final rawTitle = item['title']?.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    final title = rawTitle == null || rawTitle.isEmpty
        ? appText('new_conversation')
        : rawTitle;
    final selected = id != null && id == _currentConversationId;
    final timeLabel = _conversationTimeLabel(item);

    return Material(
      color: selected
          ? (Theme.of(context).brightness == Brightness.dark
              ? pillColor(context)
              : accentColor(context).withOpacity(.09))
          : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => unawaited(_openSavedConversation(item)),
        onLongPress: () => unawaited(_showConversationOptions(item)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: mainText(context),
                  fontSize: 14.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
              if (timeLabel.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  timeLabel,
                  style: TextStyle(
                    color: mutedText(context),
                    fontSize: 11.5,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDrawerBottomBar(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(12, 8, 12, 8 + bottom),
      child: Row(
        children: [
          Expanded(
            child: Material(
              color: panelColor(context),
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: _showHistorySearch,
                child: SizedBox(
                  height: 48,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      children: [
                        AppSvgIcon('search', size: 20, color: mutedText(context)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            appText('search_conversations'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: mutedText(context), fontSize: 14),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Material(
            color: accentColor(context),
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () {
                _scaffoldKey.currentState?.closeDrawer();
                unawaited(_startNewConversation());
              },
              child: SizedBox(
                width: 48,
                height: 48,
                child: Center(
                  child: AppSvgIcon(
                    'new-chat',
                    size: 21,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDrawer(BuildContext context) {
    final drawerWidth = MediaQuery.sizeOf(context).width;

    return Drawer(
      width: drawerWidth,
      elevation: 0,
      backgroundColor: pageBg(context),
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: SafeArea(
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 52),
                Expanded(
                  child: FutureBuilder<List<Map<String, dynamic>>>(
                    future: _historyFuture,
                    builder: (context, snapshot) {
                      final allItems = snapshot.data ?? const <Map<String, dynamic>>[];
                      if (snapshot.connectionState == ConnectionState.waiting && allItems.isEmpty) {
                        return const Center(child: BrowseItLoader(size: 22, strokeWidth: 2));
                      }

                      final pinned = allItems.where((item) => item['pinned'] == true).toList(growable: false);
                      final recent = allItems.where((item) => item['pinned'] != true).toList(growable: false);
                      final hasConversations = allItems.isNotEmpty;

                      return ListView(
                        padding: const EdgeInsets.fromLTRB(4, 8, 4, 12),
                        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 14),
                            child: Row(
                              children: [
                                _drawerQuickAction(
                                  context,
                                  icon: 'ai-models',
                                  label: appText('ai_models'),
                                  onTap: () => _openDrawerPage(const AiModelsScreen()),
                                ),
                                const SizedBox(width: 10),
                                _drawerQuickAction(
                                  context,
                                  icon: 'folder-open',
                                  label: appText('library'),
                                  onTap: () => _openDrawerPage(const DocumentsScreen()),
                                ),
                                const SizedBox(width: 10),
                                _drawerQuickAction(
                                  context,
                                  icon: 'settings',
                                  label: appText('personalize'),
                                  onTap: () => _openDrawerPage(const SettingsScreen()),
                                ),
                              ],
                            ),
                          ),
                          if (!hasConversations)
                            Padding(
                              padding: const EdgeInsets.only(top: 22, bottom: 24),
                              child: Center(
                                child: Text(
                                  appText('empty_conversations'),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: mutedText(context), fontSize: 13),
                                ),
                              ),
                            ),
                          if (pinned.isNotEmpty) ...[
                            _drawerSectionHeader(
                              context,
                              appText('pinned_conversations'),
                              _pinnedExpanded,
                              () => setState(() => _pinnedExpanded = !_pinnedExpanded),
                            ),
                            AnimatedCrossFade(
                              duration: const Duration(milliseconds: 260),
                              sizeCurve: Curves.easeOutCubic,
                              firstCurve: Curves.easeOut,
                              secondCurve: Curves.easeOut,
                              crossFadeState: _pinnedExpanded ? CrossFadeState.showFirst : CrossFadeState.showSecond,
                              firstChild: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: pinned.map((item) => _drawerConversationTile(context, item)).toList(growable: false),
                              ),
                              secondChild: const SizedBox(width: double.infinity, height: 0),
                            ),
                          ],
                          if (recent.isNotEmpty) ...[
                            _drawerSectionHeader(
                              context,
                              appText('all_conversations'),
                              _allExpanded,
                              () => setState(() => _allExpanded = !_allExpanded),
                            ),
                            AnimatedCrossFade(
                              duration: const Duration(milliseconds: 260),
                              sizeCurve: Curves.easeOutCubic,
                              firstCurve: Curves.easeOut,
                              secondCurve: Curves.easeOut,
                              crossFadeState: _allExpanded ? CrossFadeState.showFirst : CrossFadeState.showSecond,
                              firstChild: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: recent.map((item) => _drawerConversationTile(context, item)).toList(growable: false),
                              ),
                              secondChild: const SizedBox(width: double.infinity, height: 0),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 64),
              ],
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: ClipRect(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                  child: Container(
                    height: 52,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: pageBg(context).withOpacity(.78),
                      border: Border(bottom: BorderSide(color: lineColor(context).withOpacity(.10))),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: accentColor(context),
                          ),
                          child: Center(
                            child: AppSvgIcon('ai-models', size: 22, color: Colors.white),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'BrowseIt AI',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: mainText(context), fontSize: 15, fontWeight: FontWeight.w600),
                          ),
                        ),
                        Material(
                          color: panelColor(context),
                          shape: const CircleBorder(),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => _scaffoldKey.currentState?.closeDrawer(),
                            child: SizedBox(
                              width: 40,
                              height: 40,
                              child: Center(child: AppSvgIcon('close', size: 18, color: mainText(context))),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _buildDrawerBottomBar(context),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showHistorySearch() async {
    final items = await _historyFuture;
    if (!mounted) return;
    final controller = TextEditingController();
    final selected = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: popupSurfaceColor(context),
      barrierColor: Colors.black.withOpacity(.35),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final query = controller.text.trim().toLowerCase();
          final matches = items.where((item) {
            final title = item['title']?.toString().toLowerCase() ?? '';
            return query.isEmpty || title.contains(query);
          }).toList(growable: false);
          return SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(18, 12, 18, 18 + MediaQuery.viewInsetsOf(sheetContext).bottom),
              child: SizedBox(
                height: MediaQuery.sizeOf(sheetContext).height * .68,
                child: Column(
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(color: mutedText(sheetContext).withOpacity(.35), borderRadius: BorderRadius.circular(99)),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(appText('search_conversations'), style: TextStyle(color: mainText(sheetContext), fontSize: 17, fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: controller,
                      autofocus: true,
                      onChanged: (_) => setSheetState(() {}),
                      style: TextStyle(color: mainText(sheetContext), fontSize: 15),
                      decoration: InputDecoration(
                        hintText: appText('search_conversations'),
                        hintStyle: TextStyle(color: mutedText(sheetContext)),
                        prefixIcon: Padding(
                          padding: const EdgeInsets.all(13),
                          child: AppSvgIcon('search', size: 20, color: mutedText(sheetContext)),
                        ),
                        filled: true,
                        fillColor: pillColor(sheetContext),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: accentColor(sheetContext), width: 1)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: matches.isEmpty
                          ? Center(child: Text(appText('empty_search_results'), style: TextStyle(color: mutedText(sheetContext), fontSize: 13)))
                          : ListView.separated(
                              itemCount: matches.length,
                              separatorBuilder: (_, __) => Divider(height: 1, color: lineColor(sheetContext)),
                              itemBuilder: (_, index) {
                                final item = matches[index];
                                final title = item['title']?.toString() ?? appText('new_conversation');
                                return ListTile(
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                                  title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(sheetContext), fontSize: 14)),
                                  subtitle: Text(_conversationTimeLabel(item), style: TextStyle(color: mutedText(sheetContext), fontSize: 12)),
                                  onTap: () => Navigator.pop(sheetContext, item),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    controller.dispose();
    if (selected != null && mounted) await _openSavedConversation(selected);
  }

  Future<void> _showConversationOptions(Map<String, dynamic> item) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: popupSurfaceColor(context),
      barrierColor: Colors.black.withOpacity(.35),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        final isPinned = item['pinned'] == true;
        final title = item['title']?.toString() ?? appText('new_conversation');
        Widget option(String icon, String label, String value, {bool destructive = false}) {
          final color = destructive ? Theme.of(sheetContext).colorScheme.error : mainText(sheetContext);
          return InkWell(
            onTap: () => Navigator.pop(sheetContext, value),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  AppSvgIcon(icon, size: 19, color: color),
                  const SizedBox(width: 12),
                  Expanded(child: Text(label, style: TextStyle(color: color, fontSize: 14.5, fontWeight: FontWeight.w500))),
                ],
              ),
            ),
          );
        }
        return SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 7),
                child: Container(width: 36, height: 4, decoration: BoxDecoration(color: mutedText(sheetContext).withOpacity(.35), borderRadius: BorderRadius.circular(99))),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(sheetContext), fontSize: 13, fontWeight: FontWeight.w600)),
              ),
              option('open-in-new', appText('open_conversation'), 'open'),
              option('pin', appText(isPinned ? 'unpin_conversation' : 'pin_conversation'), 'pin'),
              option('edit', appText('rename_conversation'), 'rename'),
              option('trash', appText('delete_conversation'), 'delete', destructive: true),
              SizedBox(height: MediaQuery.of(sheetContext).padding.bottom),
            ],
          ),
        );
      },
    );

    if (!mounted || action == null) return;
    switch (action) {
      case 'open':
        await _openSavedConversation(item);
        break;
      case 'pin':
        await _setConversationPinned(item, item['pinned'] != true);
        break;
      case 'rename':
        await _renameSavedConversation(item);
        break;
      case 'delete':
        await _deleteSavedConversation(item);
        break;
    }
  }

  Future<void> _setConversationPinned(Map<String, dynamic> item, bool pinned) async {
    final id = item['id']?.toString();
    if (id == null || id.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final values = prefs.getStringList(_historyKey) ?? <String>[];
    final updated = <String>[];
    for (final value in values) {
      try {
        final decoded = jsonDecode(value);
        if (decoded is Map && decoded['id']?.toString() == id) {
          final mutable = Map<String, dynamic>.from(decoded)..['pinned'] = pinned;
          updated.add(jsonEncode(mutable));
        } else {
          updated.add(value);
        }
      } catch (_) {
        updated.add(value);
      }
    }
    await prefs.setStringList(_historyKey, updated);
    if (_currentConversationId == id) _isCurrentConversationPinned = pinned;
    _historyFuture = _loadConversations();
    if (mounted) setState(() {});
  }

  Future<void> _renameSavedConversation(Map<String, dynamic> item) async {
    final id = item['id']?.toString();
    if (id == null || id.isEmpty) return;
    if (id == _currentConversationId) await _saveConversation();
    final controller = TextEditingController(text: item['title']?.toString() ?? '');
    final newTitle = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: popupSurfaceColor(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + MediaQuery.viewInsetsOf(sheetContext).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: mutedText(sheetContext).withOpacity(.35), borderRadius: BorderRadius.circular(99)))),
              const SizedBox(height: 18),
              Text(appText('rename_conversation'), style: TextStyle(color: mainText(sheetContext), fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                textInputAction: TextInputAction.done,
                onSubmitted: (value) => Navigator.pop(sheetContext, value.trim()),
                style: TextStyle(color: mainText(sheetContext), fontSize: 15),
                decoration: InputDecoration(
                  hintText: appText('conversation_name'),
                  hintStyle: TextStyle(color: mutedText(sheetContext), fontSize: 14),
                  filled: true,
                  fillColor: pillColor(sheetContext),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.pop(sheetContext, controller.text.trim()),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: const StadiumBorder()),
                child: Text(appText('confirm')),
              ),
            ],
          ),
        ),
      ),
    );
    controller.dispose();
    if (newTitle == null || newTitle.trim().isEmpty || !mounted) return;

    final prefs = await SharedPreferences.getInstance();
    final values = prefs.getStringList(_historyKey) ?? <String>[];
    final updated = <String>[];
    for (final value in values) {
      try {
        final decoded = jsonDecode(value);
        if (decoded is Map && decoded['id']?.toString() == id) {
          final mutable = Map<String, dynamic>.from(decoded)..['title'] = newTitle.trim();
          updated.add(jsonEncode(mutable));
        } else {
          updated.add(value);
        }
      } catch (_) {
        updated.add(value);
      }
    }
    await prefs.setStringList(_historyKey, updated);
    if (_currentConversationId == id) _currentConversationTitle = newTitle.trim();
    _historyFuture = _loadConversations();
    if (mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(appText('conversation_renamed'))));
    }
  }

  Future<void> _deleteSavedConversation(Map<String, dynamic> item) async {
    final id = item['id']?.toString();
    if (id == null || id.isEmpty) return;
    final accepted = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: popupSurfaceColor(context),
      barrierColor: Colors.black.withOpacity(.35),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + MediaQuery.of(sheetContext).padding.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: mutedText(sheetContext).withOpacity(.35), borderRadius: BorderRadius.circular(99)))),
              const SizedBox(height: 18),
              Text('${appText('delete_conversation_question')} “${item['title'] ?? ''}”?', textAlign: TextAlign.center, style: TextStyle(color: mainText(sheetContext), fontSize: 14, fontWeight: FontWeight.w500)),
              const SizedBox(height: 7),
              Text(appText('delete_confirmation'), textAlign: TextAlign.center, style: TextStyle(color: mutedText(sheetContext), fontSize: 12.5)),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(sheetContext, false), style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46), shape: const StadiumBorder(), side: BorderSide(color: lineColor(sheetContext))), child: Text(appText('cancel'), style: TextStyle(color: mainText(sheetContext))))),
                  const SizedBox(width: 10),
                  Expanded(child: FilledButton(onPressed: () => Navigator.pop(sheetContext, true), style: FilledButton.styleFrom(backgroundColor: Theme.of(sheetContext).colorScheme.error, foregroundColor: Theme.of(sheetContext).colorScheme.onError, minimumSize: const Size.fromHeight(46), shape: const StadiumBorder()), child: Text(appText('delete_conversation')))),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (accepted != true || !mounted) return;

    if (_currentConversationId == id && _isLoading) {
      _requestId++;
      _streamUpdateTimer?.cancel();
      _streamUpdateTimer = null;
      _streamBuffer.clear();
      await LocalAiModelsService.stopGeneration();
      if (!mounted) return;
    }

    final prefs = await SharedPreferences.getInstance();
    final values = prefs.getStringList(_historyKey) ?? <String>[];
    final updated = <String>[];
    for (final value in values) {
      try {
        final decoded = jsonDecode(value);
        if (decoded is Map && decoded['id']?.toString() != id) updated.add(value);
      } catch (_) {
        updated.add(value);
      }
    }
    await prefs.setStringList(_historyKey, updated);
    if (_currentConversationId == id) {
      _currentConversationId = null;
      _currentConversationTitle = null;
      _isCurrentConversationPinned = false;
      setState(() {
        _messages.clear();
        _isLoading = false;
      });
    }
    _historyFuture = _loadConversations();
    if (mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(appText('conversation_deleted'))));
    }
  }

  Future<void> _showComposerActions() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: popupSurfaceColor(context),
      barrierColor: Colors.black.withOpacity(.35),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(padding: const EdgeInsets.only(top: 10, bottom: 14), child: Container(width: 36, height: 4, decoration: BoxDecoration(color: mutedText(sheetContext).withOpacity(.35), borderRadius: BorderRadius.circular(99)))),
            ListTile(leading: AppSvgIcon('ai-models', size: 22, color: mainText(sheetContext)), title: Text(appText('ai_models'), style: TextStyle(color: mainText(sheetContext))), onTap: () => Navigator.pop(sheetContext, 'models')),
            ListTile(leading: AppSvgIcon('folder-open', size: 22, color: mainText(sheetContext)), title: Text(appText('library'), style: TextStyle(color: mainText(sheetContext))), onTap: () => Navigator.pop(sheetContext, 'library')),
            ListTile(leading: AppSvgIcon('settings', size: 22, color: mainText(sheetContext)), title: Text(appText('personalize'), style: TextStyle(color: mainText(sheetContext))), onTap: () => Navigator.pop(sheetContext, 'settings')),
            SizedBox(height: MediaQuery.of(sheetContext).padding.bottom),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'models':
        _openDrawerPage(const AiModelsScreen());
        break;
      case 'library':
        _openDrawerPage(const DocumentsScreen());
        break;
      case 'settings':
        _openDrawerPage(const SettingsScreen());
        break;
    }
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

  String _localizedGenerationError(Object error) {
    final message = error.toString().toLowerCase();
    if (message.contains(appText('no_model_selected').toLowerCase()) ||
        message.contains('no_model_selected') ||
        message.contains('ainda não selecionaste um modelo') ||
        message.contains('no local model') ||
        message.contains('download a model')) {
      return appText('no_model_selected');
    }
    if (message.contains(appText('generation_stopping').toLowerCase()) ||
        message.contains('já existe uma resposta local') ||
        message.contains('ainda está a parar') ||
        message.contains('already exists') ||
        message.contains('still stopping')) {
      return appText('generation_stopping');
    }
    if (message.contains(appText('generation_cancelled').toLowerCase()) ||
        message.contains('geração cancelada') ||
        message.contains('generation cancelled')) {
      return appText('generation_cancelled');
    }
    if (message.contains('demasiado pesado') ||
        message.contains('memória não') ||
        message.contains('memória suficiente') ||
        message.contains('out of memory') ||
        message.contains('allocation failed') ||
        message.contains('too large for the available memory')) {
      return appText('model_too_heavy');
    }
    if (message.contains('incompleto') ||
        message.contains('inválido') ||
        message.contains('invalid') ||
        message.contains('not a valid gguf')) {
      return appText('model_invalid');
    }
    if (message.contains('apenas no android') || message.contains('only on android')) {
      return appText('ai_android_only');
    }
    return appText('ai_response_error');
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
    _currentConversationTitle ??= clean;
    _scrollToBottom();

    await DiagnosticsService.setActiveArea('ai');
    try {
      await LocalAiModelsService.restoreSelected();
      final localModelId = LocalAiModelsService.activeModelId.value;
      if (localModelId == null) {
        throw StateError(appText('no_model_selected'));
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
        responseLanguageCode: appLanguageController.value.code,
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
      unawaited(BrowseItNotifications.aiResponse(clean, answer));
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
      final message = _localizedGenerationError(error);
      setState(() {
        final partial = _messages.last.text.trim();
        if (partial.isNotEmpty) {
          _messages.last.text = '$partial\n\n[${appText('interrupted_response')}: $message]';
        } else {
          _messages.last.text = message;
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

  Future<void> _showHeaderOptions() async {
    final anchorBox = _headerMenuAnchorKey.currentContext?.findRenderObject() as RenderBox?;
    if (anchorBox == null) return;
    final overlay = Overlay.of(context);
    final overlayBox = overlay.context.findRenderObject() as RenderBox?;
    if (overlayBox == null) return;

    final anchor = anchorBox.localToGlobal(Offset.zero, ancestor: overlayBox);
    const popupWidth = 228.0;
    final popupLeft = (anchor.dx + anchorBox.size.width - popupWidth)
        .clamp(8.0, overlayBox.size.width - popupWidth - 8.0).toDouble();
    final popupTop = anchor.dy + anchorBox.size.height + 6;

    final selected = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: appText('close'),
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        Widget item(String icon, String label, String value, {bool destructive = false}) {
          final color = destructive
              ? Theme.of(dialogContext).colorScheme.error
              : mainText(dialogContext);
          return InkWell(
            onTap: () => Navigator.of(dialogContext).pop(value),
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  AppSvgIcon(icon, size: 19, color: color),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return Stack(
          children: [
            Positioned(
              left: popupLeft,
              top: popupTop,
              width: popupWidth,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  decoration: BoxDecoration(
                    color: popupSurfaceColor(dialogContext),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: lineColor(dialogContext).withOpacity(.55)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(Theme.of(dialogContext).brightness == Brightness.dark ? .45 : .15),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      item('new-chat', appText('new_conversation'), 'new'),
                      item('pin', appText(_isCurrentConversationPinned ? 'unpin_conversation' : 'pin_conversation'), 'pin'),
                      item('search-in-page', appText('search_in_conversation'), 'search'),
                      item('share', appText('share_conversation'), 'share'),
                      item('edit', appText('rename_conversation'), 'rename'),
                      item('trash', appText('delete_conversation'), 'delete', destructive: true),
                      item('close', appText('close'), 'close'),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
      transitionBuilder: (dialogContext, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: .85, end: 1).animate(curved),
            alignment: Alignment.topRight,
            child: child,
          ),
        );
      },
    );

    if (selected != null && mounted) {
      await _handleConversationMenu(selected);
    }
  }

  Widget _buildTopBar(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final iconColor = mainText(context);

    Widget iconButton(String icon, String label, VoidCallback action, {Key? key}) => Semantics(
      button: true,
      label: label,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: key,
          customBorder: const CircleBorder(),
          onTap: action,
          child: SizedBox(
            width: 46,
            height: 46,
            child: Center(child: AppSvgIcon(icon, color: iconColor, size: 24)),
          ),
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
          child: Row(
            children: [
              iconButton('menu', appText('open_conversations'), () {
                setState(() => _historyFuture = _loadConversations());
                _scaffoldKey.currentState?.openDrawer();
              }),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  'BrowseIt AI',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: mainText(context), fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -.2),
                ),
              ),
              iconButton('new-chat', appText('new_conversation'), () => unawaited(_startNewConversation())),
              const SizedBox(width: 2),
              iconButton('more-vertical', appText('more_options'), () => unawaited(_showHeaderOptions()), key: _headerMenuAnchorKey),
            ],
          ),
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
          SnackBar(content: Text('${appText('speech_error_prefix')}: ${error.errorMsg}')),
        );
      },
    );
    if (!mounted) return;
    if (!available) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText('speech_unavailable'))),
      );
      return;
    }

    String? speechLocaleId;
    try {
      final installedLocales = await _speech.locales();
      const preferredLocales = <String, String>{
        'pt': 'pt_PT',
        'en': 'en_US',
        'es': 'es_ES',
        'fr': 'fr_FR',
        'de': 'de_DE',
        'it': 'it_IT',
        'ar': 'ar_SA',
        'zh': 'zh_CN',
        'ja': 'ja_JP',
        'ru': 'ru_RU',
        'hi': 'hi_IN',
        'tr': 'tr_TR',
      };
      final languageCode = appLanguageController.value.code.toLowerCase();
      final preferred = preferredLocales[languageCode]?.toLowerCase();
      for (final locale in installedLocales) {
        if (preferred != null && locale.localeId.toLowerCase() == preferred) {
          speechLocaleId = locale.localeId;
          break;
        }
      }
      if (speechLocaleId == null) {
        for (final locale in installedLocales) {
          final baseCode = locale.localeId.toLowerCase().replaceAll('-', '_').split('_').first;
          if (baseCode == languageCode) {
            speechLocaleId = locale.localeId;
            break;
          }
        }
      }
    } catch (_) {
      // Sem uma lista de idiomas acessível, o serviço usa o idioma predefinido.
    }
    if (!mounted) return;

    _speechAutoSubmit = autoSubmit;
    _speechBaseText = _controller.text.trim();
    await _speech.listen(
      localeId: speechLocaleId,
      onResult: (SpeechRecognitionResult result) {
        if (!mounted) return;
        final spoken = result.recognizedWords.trim();
        if (spoken.isEmpty) return;
        final nextText = _speechAutoSubmit
            ? spoken
            : <String>[_speechBaseText, spoken]
                .where((value) => value.isNotEmpty)
                .join(' ');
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
      },
    );
    if (mounted) setState(() => _isSpeechListening = _speech.isListening);
  }

  Widget _buildComposer(BuildContext context) {
    final canSubmit = _controller.text.trim().isNotEmpty;
    final enabled = canSubmit && !_isLoading;
    final expanded = canSubmit || _composerFocusNode.hasFocus;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    Widget attachButton() => IconButton(
      tooltip: appText('more_options'),
      onPressed: _showComposerActions,
      visualDensity: VisualDensity.compact,
      icon: AppSvgIcon('plus', size: 23, color: mutedText(context)),
    );

    Widget microphoneButton() => IconButton(
      tooltip: _isSpeechListening ? appText('stop_dictation') : appText('voice_dictation'),
      onPressed: () => _toggleSpeech(),
      visualDensity: VisualDensity.compact,
      icon: AppSvgIcon(
        'microphone',
        size: 23,
        color: _isSpeechListening ? accentColor(context) : mutedText(context),
      ),
    );

    Widget sendButton() => Material(
      color: enabled
          ? accentColor(context)
          : (dark ? Colors.white : Colors.black),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: enabled
            ? () => _submit(_controller.text)
            : () => _toggleSpeech(autoSubmit: true),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: enabled
                ? AppMaterialIcon(AppIcons.arrowUp, size: 24, color: Colors.white)
                : AppSvgIcon('voice', size: 23, color: dark ? Colors.black : Colors.white),
          ),
        ),
      ),
    );

    Widget textField({required bool multiline}) => TextField(
      controller: _controller,
      focusNode: _composerFocusNode,
      minLines: 1,
      maxLines: multiline ? 4 : 1,
      keyboardType: multiline ? TextInputType.multiline : TextInputType.text,
      textInputAction: TextInputAction.send,
      textCapitalization: TextCapitalization.sentences,
      onChanged: (_) => setState(() {}),
      onSubmitted: _submit,
      style: TextStyle(color: mainText(context), fontSize: 16, height: 1.35),
      cursorColor: accentColor(context),
      decoration: InputDecoration(
        hintText: appText('message_hint'),
        hintStyle: TextStyle(color: mutedText(context).withOpacity(.95), fontSize: 16),
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        isDense: true,
        contentPadding: EdgeInsets.zero,
      ),
    );

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            pageBg(context).withOpacity(0),
            pageBg(context).withOpacity(.94),
            pageBg(context),
          ],
          stops: const [0, .42, 1],
        ),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 26, 16, 8 + (bottomInset > 0 ? 3 : 0)),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 340),
          curve: Curves.easeOutCubic,
          constraints: BoxConstraints(
            minHeight: expanded ? 112 : 56,
            maxHeight: 220,
          ),
          padding: EdgeInsets.fromLTRB(8, expanded ? 12 : 4, 7, expanded ? 7 : 4),
          decoration: BoxDecoration(
            color: inputBarTone(context),
            borderRadius: BorderRadius.circular(expanded ? 26 : 999),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(dark ? .25 : .08),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
              BoxShadow(
                color: Colors.black.withOpacity(dark ? .12 : .035),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: expanded
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(9, 5, 9, 12),
                        child: textField(multiline: true),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(1, 0, 3, 0),
                        child: Row(
                          children: [
                            attachButton(),
                            const Spacer(),
                            microphoneButton(),
                            const SizedBox(width: 4),
                            sendButton(),
                          ],
                        ),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      attachButton(),
                      const SizedBox(width: 2),
                      Expanded(child: textField(multiline: false)),
                      const SizedBox(width: 2),
                      microphoneButton(),
                      const SizedBox(width: 3),
                      sendButton(),
                    ],
                  ),
          ),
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
