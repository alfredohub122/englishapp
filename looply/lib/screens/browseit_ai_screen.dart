import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_ui/material_ui.dart';


import '../localization.dart';
import '../models.dart';
import '../theme.dart';
import '../services/local_ai_models_service.dart';
import '../widgets/material_symbols.dart';
import '../widgets/rich_ai_text.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/looply_loader.dart';
import '../widgets/looply_dialog.dart';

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
  }

  Future<void> _saveConversation() async {
    final entries = _messages.where((m) => !m.isStreaming && m.text.trim().isNotEmpty).toList(growable: false);
    if (entries.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_historyKey) ?? <String>[];
      final snapshot = <String, Object>{
        'id': DateTime.now().microsecondsSinceEpoch.toString(),
        'title': (entries.firstWhere((m) => m.role == _AiChatRole.user, orElse: () => entries.first).text).trim(),
        'updatedAt': DateTime.now().toIso8601String(),
        'messages': entries.map((m) => <String, String>{'role': m.role == _AiChatRole.user ? 'user' : 'assistant', 'text': m.text}).toList(growable: false),
      };
      list.insert(0, jsonEncode(snapshot));
      await prefs.setStringList(_historyKey, list.take(60).toList(growable: false));
    } catch (_) {}
  }

  Future<void> _showChatHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_historyKey) ?? <String>[];
      final items = <Map<String, dynamic>>[];
      for (final value in raw) {
        try {
          final decoded = jsonDecode(value);
          if (decoded is Map<String, dynamic>) items.add(decoded);
        } catch (_) {}
      }
      if (!mounted) return;
      final selected = await showModalBottomSheet<Map<String, dynamic>>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        useSafeArea: true,
        enableDrag: true,
        showDragHandle: false,
        backgroundColor: Colors.transparent,
        barrierColor: Colors.black.withOpacity(.38),
        sheetAnimationStyle: const AnimationStyle(duration: Duration(milliseconds: 320), reverseDuration: Duration(milliseconds: 230)),
        builder: (sheetContext) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: .58,
          minChildSize: .32,
          maxChildSize: .94,
          builder: (context, scrollController) => BrowseItModalSurface(
            safeArea: false,
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 34,
                  height: 4,
                  decoration: BoxDecoration(
                    color: mutedText(context).withOpacity(.45),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Histórico de conversas',
                          style: TextStyle(
                            color: mainText(context),
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        '${items.length}',
                        style: TextStyle(color: mutedText(context), fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: items.isEmpty
                      ? Center(
                          child: Text(
                            'Ainda não existem conversas guardadas.',
                            style: TextStyle(color: mutedText(context), fontSize: 13),
                          ),
                        )
                      : ListView.separated(
                          controller: scrollController,
                          itemCount: items.length,
                          separatorBuilder: (_, __) => Divider(
                            height: 1,
                            color: lineColor(context).withOpacity(.25),
                          ),
                          itemBuilder: (context, index) {
                            final item = items[index];
                            final title = item['title']
                                    ?.toString()
                                    .replaceAll(RegExp(r'\s+'), ' ')
                                    .trim() ??
                                'Conversa';
                            final date = DateTime.tryParse(
                              item['updatedAt']?.toString() ?? '',
                            );
                            final subtitle = date == null
                                ? 'Conversa guardada'
                                : '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
                            return ListTile(
                              minLeadingWidth: 32,
                              leading: AppSvgIcon(
                                'history',
                                size: 24,
                                color: mutedText(context),
                              ),
                              title: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: mainText(context),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                subtitle,
                                style: TextStyle(color: mutedText(context), fontSize: 11),
                              ),
                              onTap: () => Navigator.of(sheetContext).pop(item),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      );
      if (!mounted || selected == null) return;
      final rawMessages = selected['messages'];
      if (rawMessages is! List) return;
      await LocalAiModelsService.stopGeneration();
      if (!mounted) return;
      if (LocalAiModelsService.isGenerating) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('A IA ainda está a terminar a resposta anterior. Tenta novamente dentro de alguns segundos.')),
        );
        return;
      }
      _requestId++;
      _streamUpdateTimer?.cancel();
      _streamUpdateTimer = null;
      _streamBuffer.clear();
      setState(() {
        _messages
          ..clear()
          ..addAll(rawMessages.whereType<Map>().map((m) => _AiChatMessage(role: m['role'] == 'assistant' ? _AiChatRole.assistant : _AiChatRole.user, text: m['text']?.toString() ?? '')));
        _isLoading = false;
        });
      _scrollToBottom();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Não foi possível abrir o histórico: $error')));
    }
  }

  void _queueStreamToken(String token, int request) {
    if (!mounted || request != _requestId || token.isEmpty) return;
    _streamBuffer.write(token);
    _streamUpdateTimer ??= Timer(const Duration(milliseconds: 110), () {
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
    } catch (error) {
      if (!mounted || request != _requestId) return;
      _flushStreamTokens(request);
      final rawMessage = error.toString().replaceFirst(RegExp(r'^(Bad state|Exception):\s*'), '').trim();
      final diagnostic = rawMessage.toLowerCase();
      final message = diagnostic.contains('getmemoryinfo') ||
              diagnostic.contains('device_memory') ||
              diagnostic.contains('availablebytes') ||
              diagnostic.contains('totalbytes') ||
              diagnostic.contains('out of memory') ||
              diagnostic.contains('allocation failed') ||
              diagnostic.contains('memória ram') ||
              diagnostic.contains('free ram')
          ? 'Não foi possível iniciar o modelo local com os recursos disponíveis. Seleciona um modelo mais leve em Modelos de IA e tenta novamente.'
          : rawMessage;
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
      button: true, label: label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: action,
          child: SizedBox(
            width: 42,
            height: 42,
            child: Center(child: AppSvgIcon(icon, color: iconColor, size: 24)),
          ),
        ),
      ),
    );
    return Container(
      padding: EdgeInsets.only(top: topInset),
      decoration: BoxDecoration(color: pageBg(context)),
      child: SizedBox(height: 62, child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 13),
        child: Row(children: [
          iconButton('new-chat', 'Nova conversa', () => unawaited(_startNewConversation())),
          const SizedBox(width: 8),
          Expanded(child: Text('BrowseIt AI', style: TextStyle(color: mainText(context), fontSize: 18, fontWeight: FontWeight.w700))),
          iconButton('history', 'Histórico de conversas', () => unawaited(_showChatHistory())),
          const SizedBox(width: 3),
          iconButton('close', 'Fechar', () => Navigator.of(context).maybePop()),
        ]),
      )),
    );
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
            const SizedBox(width: 5),
            Material(
              color: enabled ? accentColor(context) : pillColor(context),
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: enabled ? () => _submit(_controller.text) : null,
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(
                    child: AppMaterialIcon(
                      AppIcons.arrowUp,
                      size: 25,
                      color: enabled ? Colors.white : mutedText(context),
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
      backgroundColor: pageBg(context),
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
