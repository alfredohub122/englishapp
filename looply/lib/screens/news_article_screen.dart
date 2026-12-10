import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/news_service.dart';
import '../cloud_sync.dart';
import '../shell/browser_navigation.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/looply_loader.dart';

/// Leitor de notícias do BrowseIt. O desenho é intencionalmente editorial:
/// título e origem no topo, fotografia larga, texto corrido e ações fixas em baixo.
class NewsArticleScreen extends StatefulWidget {
  const NewsArticleScreen({super.key, required this.article});

  final NewsArticle article;

  @override
  State<NewsArticleScreen> createState() => _NewsArticleScreenState();
}

class _NewsArticleScreenState extends State<NewsArticleScreen> {
  late final TextEditingController _commentController;
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _commentsKey = GlobalKey();
  final List<_LocalArticleComment> _comments = <_LocalArticleComment>[];
  bool _loadingComments = true;
  bool _savingComment = false;
  bool _liked = false;
  int _likes = 0;
  String? _fetchedBody;
  bool _loadingBody = false;
  static const MethodChannel _nativeShare = MethodChannel('looply/native_ui');

  String get _safeId => base64Url.encode(utf8.encode(widget.article.id));
  String get _cloudNamespace => 'news_${_stableHash(widget.article.id)}';

  static String _stableHash(String value) {
    var hash = 0x811c9dc5;
    for (final code in value.codeUnits) {
      hash = ((hash ^ code) * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }
  String get _storageKey => 'browseit_news_comments_$_safeId';
  String get _reactionKey => 'browseit_news_reaction_$_safeId';

  @override
  void initState() {
    super.initState();
    _commentController = TextEditingController();
    _loadLocalState();
    if (widget.article.content.trim().length < 240) _loadPublisherBody();
  }

  @override
  void dispose() {
    _commentController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadLocalState() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final raw = preferences.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          _comments
            ..clear()
            ..addAll(decoded.whereType<Map>().map((entry) => _LocalArticleComment.fromMap(Map<String, dynamic>.from(entry))));
        }
      }
      _liked = preferences.getBool('$_reactionKey-liked') ?? false;
      _likes = preferences.getInt('$_reactionKey-count') ?? 0;
    } catch (_) {
      // A falha nas preferências nunca deve impedir a leitura da notícia.
    }
    try {
      final remote = await BrowseItCloudSync.readUserData(_cloudNamespace);
      if (remote != null && mounted) {
        final remoteComments = remote['comments'];
        if (remoteComments is List) {
          _comments
            ..clear()
            ..addAll(remoteComments.whereType<Map>().map((entry) => _LocalArticleComment.fromMap(Map<String, dynamic>.from(entry))));
        }
        _liked = remote['liked'] == true;
        _likes = (remote['likes'] as num?)?.toInt() ?? (_liked ? 1 : 0);
        final preferences = await SharedPreferences.getInstance();
        await preferences.setString(_storageKey, jsonEncode(_comments.map((entry) => entry.toMap()).toList(growable: false)));
        await preferences.setBool('$_reactionKey-liked', _liked);
        await preferences.setInt('$_reactionKey-count', _likes);
      }
    } catch (_) {
      // A sincronização é opcional; os comentários locais continuam acessíveis.
    }
    if (mounted) setState(() => _loadingComments = false);
  }

  Future<void> _loadPublisherBody() async {
    if (_loadingBody || _fetchedBody != null) return;
    _loadingBody = true;
    if (mounted) setState(() {});
    final body = await NewsService.fetchArticleBody(widget.article.url);
    if (!mounted) return;
    setState(() {
      _fetchedBody = body;
      _loadingBody = false;
    });
  }

  Future<void> _postComment() async {
    final value = _commentController.text.trim();
    if (value.isEmpty || _savingComment) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _savingComment = true;
      _comments.insert(0, _LocalArticleComment(text: value, createdAt: DateTime.now()));
      _commentController.clear();
    });
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_storageKey, jsonEncode(_comments.map((entry) => entry.toMap()).toList(growable: false)));
      await BrowseItCloudSync.writeUserData(_cloudNamespace, <String, dynamic>{
        'comments': _comments.map((entry) => entry.toMap()).toList(growable: false),
        'liked': _liked,
        'likes': _likes,
      });
    } catch (_) {}
    if (mounted) setState(() => _savingComment = false);
  }

  Future<void> _toggleLike() async {
    final next = !_liked;
    final nextCount = (_likes + (next ? 1 : -1)).clamp(0, 1 << 30);
    setState(() {
      _liked = next;
      _likes = nextCount;
    });
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool('$_reactionKey-liked', next);
      await preferences.setInt('$_reactionKey-count', nextCount);
      await BrowseItCloudSync.writeUserData(_cloudNamespace, <String, dynamic>{
        'comments': _comments.map((entry) => entry.toMap()).toList(growable: false),
        'liked': next,
        'likes': nextCount,
      });
    } catch (_) {}
  }

  Future<void> _shareLink() async {
    try {
      await _nativeShare.invokeMethod<void>('shareText', <String, String>{
        'text': '${widget.article.title}\n${widget.article.url}',
        'subject': widget.article.title,
      });
    } on PlatformException {
      await _copyLink();
    } on MissingPluginException {
      await _copyLink();
    }
  }

  Future<void> _copyLink() async {
    await Clipboard.setData(ClipboardData(text: widget.article.url));
    if (!mounted) return;
    ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(const SnackBar(content: Text('Ligação copiada.')));
  }

  Future<void> _showMore() async {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      showDragHandle: false,
      isScrollControlled: true,
      builder: (sheetContext) => Material(
        color: popupSurfaceColor(sheetContext),
        shape: RoundedRectangleBorder(
          side: BorderSide(color: lineColor(sheetContext).withOpacity(.65)),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(13)),
        ),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: mutedText(sheetContext).withOpacity(.45), borderRadius: BorderRadius.circular(4)))),
              const SizedBox(height: 12),
              _sheetAction(sheetContext, 'Copiar ligação', 'copy', _copyLink),
              _sheetAction(sheetContext, 'Abrir publicação original', 'open-in-new', () => openOrbitTab(context, widget.article.url, title: widget.article.publisher)),
              _sheetAction(sheetContext, 'Partilhar ligação', 'share', _shareLink),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _sheetAction(BuildContext context, String label, String icon, VoidCallback action) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        leading: AppSvgIcon(icon, size: 22, color: mainText(context)),
        title: Text(label, style: TextStyle(color: mainText(context), fontSize: 14, fontWeight: FontWeight.w600)),
        onTap: () {
          Navigator.of(context).pop();
          action();
        },
      );

  Future<void> _scrollToComments() async {
    final target = _commentsKey.currentContext;
    if (target == null) return;
    await Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic, alignment: .12);
  }

  String _publishedLabel(DateTime? value) {
    if (value == null) return 'Data não indicada';
    final diff = DateTime.now().difference(value.toLocal());
    if (diff.isNegative) return 'Publicado recentemente';
    if (diff.inMinutes < 1) return 'Agora mesmo';
    if (diff.inMinutes < 60) return 'Há ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'Há ${diff.inHours} ${diff.inHours == 1 ? 'hora' : 'horas'}';
    if (diff.inDays < 7) return 'Há ${diff.inDays} ${diff.inDays == 1 ? 'dia' : 'dias'}';
    final date = value.toLocal();
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  List<String> _paragraphs(String raw) {
    final source = raw
        .replaceAll(RegExp(r'<!\[CDATA\['), '')
        .replaceAll(RegExp(r'\]\]>'), ' ')
        .replaceAll(RegExp(r'<script\b[^>]*>[\s\S]*?</script>', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'<style\b[^>]*>[\s\S]*?</style>', caseSensitive: false), ' ');
    String decode(String value) => value
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&nbsp;', ' ')
        .replaceAllMapped(RegExp(r'&#(\d+);'), (match) => String.fromCharCode(int.tryParse(match.group(1) ?? '') ?? 32));
    final cleaned = decode(source.replaceAll(RegExp(r'<[^>]+>'), ' ')).replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.isEmpty) return const <String>[];
    // Usa o corpo RSS completo quando o editor o fornece; caso contrário,
    // mostra o resumo recebido, sem inventar parágrafos ou frases.
    final blocks = decode(source
            .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
            .replaceAll(RegExp(r'</(p|div|h[1-6]|li)\s*>', caseSensitive: false), '\n\n')
            .replaceAll(RegExp(r'<[^>]+>'), ' '))
        .split(RegExp(r'\n\s*\n'))
        .map((value) => value.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((value) => value.isNotEmpty)
        .toList(growable: false);
    return blocks.isEmpty ? <String>[cleaned] : blocks;
  }

  @override
  Widget build(BuildContext context) {
    final article = widget.article;
    final text = mainText(context);
    final muted = mutedText(context);
    final bg = pageBg(context);
    final surface = settingsCardColor(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final articleBody = article.content.trim().length >= 240 ? article.content : (_fetchedBody ?? article.content).trim().isNotEmpty ? (_fetchedBody ?? article.content) : article.summary;
    final paragraphs = _paragraphs(articleBody);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        statusBarColor: bg,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Scaffold(
        backgroundColor: bg,
        resizeToAvoidBottomInset: true,
        appBar: AppBar(
          toolbarHeight: 58,
          automaticallyImplyLeading: false,
          backgroundColor: bg,
          foregroundColor: text,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            tooltip: 'Voltar',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: AppSvgIcon('back', color: text, size: 24),
          ),
          title: const SizedBox.shrink(),
          actions: [
            IconButton(tooltip: 'Mais opções', onPressed: _showMore, icon: AppSvgIcon('more', color: text, size: 23)),
            const SizedBox(width: 6),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Divider(height: 1, thickness: .7, color: lineColor(context).withOpacity(.35)),
          ),
        ),
        body: ListView(
          controller: _scrollController,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(20, 26, 20, 28),
          children: [
            Text(article.title, style: TextStyle(color: text, fontSize: 29, height: 1.2, fontWeight: FontWeight.w800, letterSpacing: -.55)),
            const SizedBox(height: 18),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 14,
              runSpacing: 8,
              children: [
                Text(article.publisher.isEmpty ? 'BrowseIt News' : article.publisher, style: TextStyle(color: muted, fontSize: 13, fontWeight: FontWeight.w500)),
                Text(_publishedLabel(article.publishedAt), style: TextStyle(color: muted, fontSize: 13)),
                GestureDetector(
                  onTap: () => openOrbitTab(context, article.url, title: article.publisher),
                  child: Text('Ler o original', style: TextStyle(color: text, fontSize: 13, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            const SizedBox(height: 28),
            if (article.imageUrl != null && article.imageUrl!.trim().isNotEmpty)
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Image.network(
                  article.imageUrl!,
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.medium,
                  frameBuilder: (context, child, frame, wasSynchronouslyLoaded) => frame != null || wasSynchronouslyLoaded
                      ? child
                      : ColoredBox(color: surface, child: const Center(child: BrowseItArticleImageLoader())),
                  errorBuilder: (_, __, ___) => ColoredBox(color: surface, child: Center(child: AppSvgIcon('image-error', color: muted, size: 34))),
                ),
              )
            else
              AspectRatio(aspectRatio: 16 / 9, child: ColoredBox(color: surface, child: Center(child: AppSvgIcon('article', color: muted, size: 34)))),
            const SizedBox(height: 22),
            if (_loadingBody && article.content.trim().length < 240)
              Padding(padding: const EdgeInsets.only(bottom: 14), child: Row(children: [const BrowseItLoader(size: 15, strokeWidth: 1.8), const SizedBox(width: 9), Text('A carregar o artigo da publicação…', style: TextStyle(color: muted, fontSize: 11.5))])),
            if (paragraphs.isEmpty)
              Text('Este feed não disponibilizou um resumo para esta publicação. Abre o original para ler o artigo completo.', style: TextStyle(color: muted, fontSize: 16, height: 1.65))
            else
              for (final paragraph in paragraphs)
                Padding(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: Text(paragraph, textAlign: TextAlign.start, style: TextStyle(color: text.withOpacity(.96), fontSize: 17, height: 1.58, letterSpacing: -.12)),
                ),
            const SizedBox(height: 12),
            Material(
              color: surface,
              borderRadius: BorderRadius.circular(13),
              child: InkWell(
                borderRadius: BorderRadius.circular(13),
                onTap: () => openOrbitTab(context, article.url, title: article.publisher),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
                  child: Row(children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Publicação original', style: TextStyle(color: text, fontWeight: FontWeight.w700, fontSize: 14)), const SizedBox(height: 4), Text(article.url, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: muted, fontSize: 11))])),
                    const SizedBox(width: 10),
                    AppSvgIcon('open-in-new', color: muted, size: 20),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 32),
            Container(key: _commentsKey, child: Row(children: [Expanded(child: Text('Comentários', style: TextStyle(color: text, fontSize: 19, fontWeight: FontWeight.w800))), Text('${_comments.length}', style: TextStyle(color: muted, fontSize: 13, fontWeight: FontWeight.w600))])),
            const SizedBox(height: 8),
            if (_loadingComments)
              const Padding(padding: EdgeInsets.symmetric(vertical: 22), child: Center(child: BrowseItLoader(size: 22, strokeWidth: 2)))
            else if (_comments.isEmpty)
              Padding(padding: const EdgeInsets.symmetric(vertical: 22), child: Text('Ainda não existem comentários. Sê o primeiro a comentar.', style: TextStyle(color: muted, fontSize: 13, height: 1.45)))
            else
              for (final comment in _comments)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(width: 34, height: 34, decoration: BoxDecoration(color: surface, shape: BoxShape.circle), child: Center(child: AppSvgIcon('profile', color: muted, size: 19))),
                    const SizedBox(width: 11),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(_publishedLabel(comment.createdAt), style: TextStyle(color: muted, fontSize: 11)), const SizedBox(height: 4), Text(comment.text, style: TextStyle(color: text, fontSize: 14, height: 1.45))])),
                  ]),
                ),
            const SizedBox(height: 20),
          ],
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 9),
            decoration: BoxDecoration(color: bg, border: Border(top: BorderSide(color: lineColor(context).withOpacity(.35), width: .7))),
            child: Row(children: [
              Expanded(
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44, maxHeight: 104),
                  padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 7),
                  decoration: BoxDecoration(color: pillColor(context), borderRadius: BorderRadius.circular(28)),
                  child: Row(children: [
                    Expanded(child: TextField(controller: _commentController, minLines: 1, maxLines: 3, textCapitalization: TextCapitalization.sentences, textInputAction: TextInputAction.send, onSubmitted: (_) => _postComment(), onChanged: (_) => setState(() {}), style: TextStyle(color: text, fontSize: 14), decoration: InputDecoration(hintText: 'Escrever um comentário...', hintStyle: TextStyle(color: muted, fontSize: 13), border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, isDense: true, contentPadding: EdgeInsets.zero))),
                    if (_commentController.text.trim().isNotEmpty)
                      GestureDetector(onTap: _savingComment ? null : _postComment, child: Padding(padding: const EdgeInsets.only(left: 8), child: AppSvgIcon('send', color: accentColor(context), size: 19))),
                  ]),
                ),
              ),
              const SizedBox(width: 10),
              _BottomAction(icon: 'comment', label: '${_comments.length}', onTap: _scrollToComments),
              const SizedBox(width: 8),
              _BottomAction(icon: _liked ? 'heart-filled' : 'heart', label: '$_likes', active: _liked, onTap: _toggleLike),
              const SizedBox(width: 8),
              _BottomAction(icon: 'share', label: '', onTap: _shareLink),
            ]),
          ),
        ),
      ),
    );
  }
}

class BrowseItArticleImageLoader extends StatelessWidget {
  const BrowseItArticleImageLoader({super.key});
  @override
  Widget build(BuildContext context) => const BrowseItLoader(size: 26, strokeWidth: 2.1);
}

class _BottomAction extends StatelessWidget {
  const _BottomAction({required this.icon, required this.label, required this.onTap, this.active = false});
  final String icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AppSvgIcon(icon, color: active ? accentColor(context) : mainText(context).withOpacity(.85), size: 24),
            if (label.isNotEmpty) ...[const SizedBox(height: 2), Text(label, style: TextStyle(color: mutedText(context), fontSize: 10, height: 1.1))],
          ]),
        ),
      );
}

class _LocalArticleComment {
  const _LocalArticleComment({required this.text, required this.createdAt});
  final String text;
  final DateTime createdAt;
  Map<String, dynamic> toMap() => <String, dynamic>{'text': text, 'createdAt': createdAt.toIso8601String()};
  factory _LocalArticleComment.fromMap(Map<String, dynamic> map) => _LocalArticleComment(
        text: map['text']?.toString() ?? '',
        createdAt: DateTime.tryParse(map['createdAt']?.toString() ?? '') ?? DateTime.now(),
      );
}