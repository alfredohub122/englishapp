import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/browseit_snackbar.dart';
import '../services/news_service.dart';
import '../browser_library.dart';
import '../cloud_sync.dart';
import '../shell/browser_navigation.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/looply_loader.dart';
import '../widgets/looply_dialog.dart';
import '../widgets/quality_network_image.dart';
import '../widgets/looply_popup.dart';

import 'package:flutter/material.dart' as flutter_material show SnackBar;
/// Leitor de notícias do BrowseIt. O desenho é intencionalmente editorial:
/// título e origem no topo, fotografia larga, texto corrido e ações fixas em baixo.
class NewsArticleScreen extends StatefulWidget {
  const NewsArticleScreen({super.key, required this.article, this.openComments = false});

  final NewsArticle article;
  final bool openComments;

  @override
  State<NewsArticleScreen> createState() => _NewsArticleScreenState();
}

class _NewsArticleScreenState extends State<NewsArticleScreen> {
  late final TextEditingController _commentController;
  final FocusNode _commentFocusNode = FocusNode();
  bool _commentFocused = false;
  bool _summaryExpanded = false;
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _commentsKey = GlobalKey();
  final List<_LocalArticleComment> _comments = <_LocalArticleComment>[];
  bool _loadingComments = true;
  bool _savingComment = false;
  bool _liked = false;
  int _likes = 0;
  int _views = 0;
  String? _fetchedBody;
  bool _loadingBody = false;
  static const MethodChannel _nativeShare = MethodChannel('looply/native_ui');

  String get _encodedId => base64Url.encode(utf8.encode(widget.article.id));
  String get _safeId => _encodedId.replaceAll('=', '');
  String get _cloudNamespace => 'news_${_stableHash(widget.article.id)}';

  static String _stableHash(String value) {
    var hash = 0x811c9dc5;
    for (final code in value.codeUnits) {
      hash = ((hash ^ code) * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }
  String get _storageKey => 'browseit_news_comments_$_encodedId';
  String get _reactionKey => 'browseit_news_like_$_safeId';
  String get _legacyReactionKey => 'browseit_news_reaction_$_encodedId';

  @override
  void initState() {
    super.initState();
    _commentController = TextEditingController();
    _commentFocusNode.addListener(() {
      if (mounted) setState(() => _commentFocused = _commentFocusNode.hasFocus);
    });
    _loadLocalState();
    if (widget.openComments) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToComments());
    }
    if (widget.article.content.trim().length < 240) _loadPublisherBody();
  }

  @override
  void dispose() {
    _commentController.dispose();
    _commentFocusNode.dispose();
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
      _liked = preferences.getBool(_reactionKey) ?? preferences.getBool('$_legacyReactionKey-liked') ?? false;
      _likes = preferences.getInt('browseit_news_like_count_$_safeId') ?? preferences.getInt('$_legacyReactionKey-count') ?? (_liked ? 1 : 0);
    } catch (_) {
      // A falha nas preferências nunca deve impedir a leitura da notícia.
    }
    if (widget.article.isCommunityPost) {
      try {
        final remoteComments = await NewsService.communityComments(widget.article);
        _comments
          ..clear()
          ..addAll(remoteComments.map(_LocalArticleComment.fromCommunityMap));
      } catch (_) {}
      try { _liked = await NewsService.communityLikeState(widget.article); } catch (_) {}
      _likes = widget.article.likeCount;
      _views = await NewsService.articleViews(widget.article);
      if (mounted) setState(() => _loadingComments = false);
      return;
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
        await preferences.setBool(_reactionKey, _liked);
        await preferences.setInt('browseit_news_like_count_$_safeId', _likes);
      }
    } catch (_) {
      // A sincronização é opcional; os comentários locais continuam acessíveis.
    }
    try {
      _views = await NewsService.articleViews(widget.article);
    } catch (_) {}
    if (mounted) setState(() => _loadingComments = false);
  }

  Future<void> _loadPublisherBody() async {
    if (widget.article.isCommunityPost || widget.article.url.startsWith('browseit://local-news/')) return;
    if (_loadingBody || _fetchedBody != null) return;
    _loadingBody = true;
    if (mounted) setState(() {});

    // The first choice is the article body previously saved on this device.
    // History/bookmarks can therefore reopen the complete story offline.
    final offline = await NewsService.findOpenedArticle(widget.article.url);
    if (!mounted) return;
    final offlineBody = offline?.content.trim() ?? '';
    if (offlineBody.length >= 240) {
      setState(() {
        _fetchedBody = offlineBody;
        _loadingBody = false;
      });
      return;
    }

    final body = await NewsService.fetchArticleBody(widget.article.url);
    if (!mounted) return;
    setState(() {
      _fetchedBody = body;
      _loadingBody = false;
    });
    if (body != null && body.trim().length >= 240) {
      unawaited(NewsService.saveOpenedArticleBody(widget.article, body));
    }
  }

  Future<void> _postComment() async {
    final value = _commentController.text.trim();
    if (value.isEmpty || _savingComment) return;
    FocusScope.of(context).unfocus();
    setState(() => _savingComment = true);
    try {
      if (widget.article.isCommunityPost) {
        await NewsService.addCommunityComment(widget.article, value);
        final remote = await NewsService.communityComments(widget.article);
        _comments
          ..clear()
          ..addAll(remote.map(_LocalArticleComment.fromCommunityMap));
      } else {
        _comments.insert(0, _LocalArticleComment(text: value, createdAt: DateTime.now()));
        final preferences = await SharedPreferences.getInstance();
        await preferences.setString(_storageKey, jsonEncode(_comments.map((entry) => entry.toMap()).toList(growable: false)));
        await BrowseItCloudSync.writeUserData(_cloudNamespace, <String, dynamic>{
          'comments': _comments.map((entry) => entry.toMap()).toList(growable: false),
          'liked': _liked,
          'likes': _likes,
        });
      }
      _commentController.clear();
    } catch (error) {
      if (mounted) showBrowseItSnackbar(context, flutter_material.SnackBar(content: Text(error.toString().replaceFirst('Bad state: ', ''))));
    } finally {
      if (mounted) setState(() => _savingComment = false);
    }
  }

  Future<void> _toggleLike() async {
    if (widget.article.isCommunityPost) {
      try {
        final liked = await NewsService.toggleCommunityLike(widget.article);
        if (!mounted) return;
        setState(() {
          _liked = liked;
          _likes = (_likes + (liked ? 1 : -1)).clamp(0, 1 << 30).toInt();
        });
      } catch (error) {
        if (mounted) showBrowseItSnackbar(context, flutter_material.SnackBar(content: Text(error.toString().replaceFirst('Bad state: ', ''))));
      }
      return;
    }
    final next = !_liked;
    final nextCount = (_likes + (next ? 1 : -1)).clamp(0, 1 << 30).toInt();
    setState(() { _liked = next; _likes = nextCount; });
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool(_reactionKey, next);
      await preferences.setInt('browseit_news_like_count_$_safeId', nextCount);
      await BrowseItCloudSync.writeUserData(_cloudNamespace, <String, dynamic>{
        'comments': _comments.map((entry) => entry.toMap()).toList(growable: false),
        'liked': next,
        'likes': nextCount,
      });
    } catch (_) {}
  }

  Future<void> _repostArticle() async {
    try {
      if (widget.article.isCommunityPost) {
        await NewsService.repostCommunityArticle(widget.article);
        if (!mounted) return;
        showBrowseItSnackbar(context, const flutter_material.SnackBar(content: Text('Republicação publicada no feed da comunidade.')));
      } else {
        await NewsService.repostLocally(widget.article);
        if (!mounted) return;
        showBrowseItSnackbar(context, const flutter_material.SnackBar(content: Text('Republicação guardada no teu feed local.')));
      }
    } catch (error) {
      if (!mounted) return;
      showBrowseItSnackbar(context, flutter_material.SnackBar(content: Text(error.toString().replaceFirst('Bad state: ', ''))));
    }
  }

  void _toggleBookmark() {
    final saved = bookmarksController.entries.where((entry) => entry.url == widget.article.url).toList(growable: false);
    if (saved.isNotEmpty) {
      bookmarksController.remove(saved.first.id);
    } else {
      bookmarksController.add(widget.article.title, widget.article.url);
    }
    if (mounted) setState(() {});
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
    showBrowseItSnackbar(context, const flutter_material.SnackBar(content: Text('Ligação copiada.')));
  }

  Widget _moreMenu() => LooplyPopupMenuButton<String>(
        tooltip: 'Mais opções',
        svgIcon: 'more-vertical',
        menuWidth: 218,
        actions: const <LooplyPopupAction<String>>[
          LooplyPopupAction(value: 'share', label: 'Partilhar', svgIcon: 'share'),
          LooplyPopupAction(value: 'copy', label: 'Copiar ligação', svgIcon: 'copy'),
          LooplyPopupAction(value: 'original', label: 'Abrir publicação original', svgIcon: 'open-in-new'),
        ],
        onSelected: (value) {
          switch (value) {
            case 'share':
              unawaited(_shareLink());
              break;
            case 'copy':
              unawaited(_copyLink());
              break;
            case 'original':
              if (!widget.article.url.startsWith('browseit://local-news/')) {
                openOrbitTab(context, widget.article.url, title: widget.article.publisher);
              } else {
                showBrowseItSnackbar(context, const flutter_material.SnackBar(content: Text('Esta publicação foi criada localmente.')));
              }
              break;
          }
        },
      );

  String get _imageHeroTag => 'browseit-news-image-${_stableHash(widget.article.imageUrl ?? widget.article.id)}';

  void _openFullImage() {
    final url = widget.article.imageUrl;
    if (url == null || url.trim().isEmpty) return;
    Navigator.of(context).push<void>(PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.black,
      transitionDuration: const Duration(milliseconds: 360),
      reverseTransitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (_, __, ___) => _NewsImageViewer(url: url, heroTag: _imageHeroTag),
      transitionsBuilder: (_, animation, __, child) => FadeTransition(opacity: CurvedAnimation(parent: animation, curve: Curves.easeInOutCubicEmphasized), child: child),
    ));
  }

  Widget _imageWidget() {
    final url = widget.article.imageUrl!;
    final fallback = ColoredBox(
      color: settingsCardColor(context),
      child: Center(child: AppSvgIcon('image-error', color: mutedText(context), size: 34)),
    );
    return Hero(
      tag: _imageHeroTag,
      child: QualityNetworkImage(
        url: url,
        width: double.infinity,
        fit: BoxFit.cover,
        minWidth: 1,
        minHeight: 1,
        fallback: fallback,
      ),
    );
  }

  Widget _publisherAvatar(BuildContext context) {
    final uri = Uri.tryParse(widget.article.url);
    final host = widget.article.isCommunityPost || widget.article.url.startsWith('browseit://') ? null : uri?.host;
    final favicon = host == null || host.isEmpty
        ? null
        : 'https://www.google.com/s2/favicons?domain=${Uri.encodeComponent(host)}&sz=128';
    final initial = widget.article.publisher.trim().isEmpty
        ? 'B'
        : widget.article.publisher.trim().substring(0, 1).toUpperCase();
    final fallback = ColoredBox(
      color: pillColor(context),
      child: Center(child: Text(initial, style: TextStyle(color: mainText(context), fontSize: 14, fontWeight: FontWeight.w700))),
    );
    return ClipOval(
      child: SizedBox(
        width: 38,
        height: 38,
        child: favicon == null
            ? fallback
            : QualityNetworkImage(
                url: favicon,
                width: 38,
                height: 38,
                fit: BoxFit.cover,
                minWidth: 1,
                minHeight: 1,
                fallback: fallback,
              ),
      ),
    );
  }

  Widget _detailAction({required String icon, required String label, required VoidCallback onTap, bool active = false, Color? color}) {
    final foreground = color ?? (active ? const Color(0xFFE85D93) : mutedText(context));
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          AppSvgIcon(icon, size: 22, color: foreground),
          if (label.isNotEmpty) ...[
            const SizedBox(width: 5),
            Text(label, style: TextStyle(color: foreground, fontSize: 12)),
          ],
        ]),
      ),
    );
  }

  Widget _commentsSection(BuildContext context, Color text, Color muted, Color surface) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(key: _commentsKey, child: Row(children: [Expanded(child: Text('Comentários', style: TextStyle(color: text, fontSize: 19, fontWeight: FontWeight.w800))), Text('${_comments.length}', style: TextStyle(color: muted, fontSize: 13, fontWeight: FontWeight.w600))])),
      const SizedBox(height: 8),
      if (_loadingComments)
        const Padding(padding: EdgeInsets.symmetric(vertical: 22), child: Center(child: BrowseItLoader(size: 22, strokeWidth: 2)))
      else if (_comments.isEmpty)
        Padding(padding: const EdgeInsets.symmetric(vertical: 18), child: Text('Ainda não existem comentários. Sê o primeiro a comentar.', style: TextStyle(color: muted, fontSize: 13, height: 1.45)))
      else
        for (final comment in _comments)
          Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 34, height: 34, decoration: BoxDecoration(color: surface, shape: BoxShape.circle), child: Center(child: AppSvgIcon('profile', color: muted, size: 19))),
            const SizedBox(width: 11),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [if (comment.authorName.isNotEmpty) Text(comment.authorName, style: TextStyle(color: text, fontSize: 12, fontWeight: FontWeight.w700)), Text(_publishedLabel(comment.createdAt), style: TextStyle(color: muted, fontSize: 11)), const SizedBox(height: 4), Text(comment.text, style: TextStyle(color: text, fontSize: 14, height: 1.45))])),
          ])),
    ]);
  }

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
    final articleBody = article.isCommunityPost
        ? article.content
        : article.content.trim().length >= 240
            ? article.content
        : ((_fetchedBody ?? article.content).trim().length >= 240
            ? (_fetchedBody ?? article.content)
            : article.summary);
    final description = _paragraphs(articleBody).join('\n\n').trim();
    final descriptionText = description.isNotEmpty ? description : article.summary.trim();
    final hasLongDescription = descriptionText.length > 260;
    final isBookmarked = bookmarksController.contains(article.url);
    final dateLabel = _publishedLabel(article.publishedAt);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        statusBarColor: bg,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        systemNavigationBarColor: bg,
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
          leading: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.of(context).maybePop(),
            child: Center(child: AppSvgIcon('back', color: text, size: 24)),
          ),
          title: Text('Post', style: TextStyle(color: text, fontSize: 19, fontWeight: FontWeight.w800)),
          actions: [_moreMenu(), const SizedBox(width: 7)],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Divider(height: 1, thickness: .7, color: lineColor(context).withOpacity(.35)),
          ),
        ),
        body: ListView(
          controller: _scrollController,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(17, 20, 17, 26),
          children: [
            Row(children: [
              _publisherAvatar(context),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(article.publisher.isEmpty ? 'BrowseIt News' : article.publisher, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: text, fontSize: 14, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(article.url.startsWith('browseit://local-news/') ? '@browseit' : '@${Uri.tryParse(article.url)?.host ?? article.publisher}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: muted, fontSize: 12.5)),
              ])),
              if (!article.isCommunityPost && !article.url.startsWith('browseit://local-news/'))
                GestureDetector(
                  onTap: () => openOrbitTab(context, article.url, title: article.publisher),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                    decoration: BoxDecoration(color: pillColor(context), borderRadius: BorderRadius.circular(20)),
                    child: Text('Abrir', style: TextStyle(color: text, fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                ),
            ]),
            const SizedBox(height: 19),
            Text(article.title, style: TextStyle(color: text, fontSize: 21, height: 1.27, fontWeight: FontWeight.w700, letterSpacing: -.25)),
            if (_loadingBody && article.content.trim().length < 240 && !article.url.startsWith('browseit://local-news/')) ...[
              const SizedBox(height: 10),
              Row(children: [
                const BrowseItLoader(size: 15, strokeWidth: 1.8),
                const SizedBox(width: 8),
                Text('A carregar a descrição…', style: TextStyle(color: muted, fontSize: 11.5)),
              ]),
            ],
            if (descriptionText.isNotEmpty) ...[
              const SizedBox(height: 13),
              AnimatedSize(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeInOutCubic,
                child: Text(
                  descriptionText,
                  maxLines: _summaryExpanded ? null : 6,
                  overflow: _summaryExpanded ? TextOverflow.visible : TextOverflow.ellipsis,
                  style: TextStyle(color: text.withOpacity(.94), fontSize: 15.5, height: 1.48),
                ),
              ),
              if (hasLongDescription)
                Align(
                  alignment: Alignment.centerLeft,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _summaryExpanded = !_summaryExpanded),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 2, right: 12),
                      child: Text(_summaryExpanded ? 'Ver menos' : 'Ver mais', style: TextStyle(color: accentColor(context), fontSize: 13.5, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
            ],
            if (article.imageUrl != null && article.imageUrl!.trim().isNotEmpty) ...[
              const SizedBox(height: 15),
              GestureDetector(
                onTap: _openFullImage,
                child: ClipRRect(borderRadius: BorderRadius.circular(18), child: _imageWidget()),
              ),
            ],
            const SizedBox(height: 13),
            Text(
              '$dateLabel  ·  ${_views} visualizações',
              style: TextStyle(color: muted, fontSize: 12.5),
            ),
            Divider(height: 20, color: lineColor(context).withOpacity(.55)),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _detailAction(icon: 'comment', label: '${_comments.length}', onTap: _scrollToComments),
                _detailAction(icon: 'repost', label: '', onTap: _repostArticle),
                _detailAction(icon: _liked ? 'heart-filled' : 'heart', label: '$_likes', onTap: _toggleLike, active: _liked),
                _detailAction(icon: isBookmarked ? 'bookmark-filled' : 'bookmark', label: '', onTap: _toggleBookmark, active: isBookmarked, color: isBookmarked ? accentColor(context) : muted),
                _detailAction(icon: 'share', label: '', onTap: _shareLink),
              ],
            ),
            Divider(height: 20, color: lineColor(context).withOpacity(.55)),
            const SizedBox(height: 3),
            _commentsSection(context, text, muted, surface),
          ],
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 9, 12, 8),
            decoration: BoxDecoration(color: bg, border: Border(top: BorderSide(color: lineColor(context).withOpacity(.35), width: .7))),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeInOutCubic,
              constraints: BoxConstraints(minHeight: 46, maxHeight: _commentFocused ? 118 : 54),
              padding: const EdgeInsets.fromLTRB(15, 6, 6, 6),
              decoration: BoxDecoration(color: pillColor(context), borderRadius: BorderRadius.circular(24)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                Expanded(child: TextField(
                  controller: _commentController,
                  focusNode: _commentFocusNode,
                  minLines: 1,
                  maxLines: _commentFocused ? 3 : 1,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _postComment(),
                  onChanged: (_) => setState(() {}),
                  style: TextStyle(color: text, fontSize: 14),
                  decoration: InputDecoration(hintText: 'Escrever um comentário…', hintStyle: TextStyle(color: muted, fontSize: 13), border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, isDense: true, contentPadding: EdgeInsets.zero),
                )),
                const SizedBox(width: 7),
                GestureDetector(
                  onTap: _commentController.text.trim().isEmpty || _savingComment ? null : _postComment,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(color: _commentController.text.trim().isEmpty ? muted.withOpacity(.15) : accentColor(context), shape: BoxShape.circle),
                    child: Center(child: AppSvgIcon('send', size: 18, color: _commentController.text.trim().isEmpty ? muted : Colors.white)),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}


class _NewsImageViewer extends StatefulWidget {
  const _NewsImageViewer({required this.url, required this.heroTag});
  final String url;
  final String heroTag;
  @override
  State<_NewsImageViewer> createState() => _NewsImageViewerState();
}

class _NewsImageViewerState extends State<_NewsImageViewer> {
  double _dragY = 0;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    body: GestureDetector(
      onVerticalDragUpdate: (details) => setState(() => _dragY = (_dragY + details.delta.dy).clamp(0, 500).toDouble()),
      onVerticalDragEnd: (details) {
        if (_dragY > 110 || (details.primaryVelocity ?? 0) > 900) {
          Navigator.of(context).pop();
        } else {
          setState(() => _dragY = 0);
        }
      },
      child: Stack(children: [
        Positioned.fill(child: Opacity(opacity: (1 - (_dragY / 420)).clamp(.15, 1).toDouble(), child: const ColoredBox(color: Colors.black))),
        Transform.translate(
          offset: Offset(0, _dragY),
          child: Center(
            child: Hero(
              tag: widget.heroTag,
              child: QualityNetworkImage(
                url: widget.url,
                width: double.infinity,
                height: double.infinity,
                fit: BoxFit.contain,
                minWidth: 1,
                minHeight: 1,
                fallback: const AppSvgIcon(
                  'broken-image',
                  color: Colors.white54,
                  size: 46,
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: MediaQuery.paddingOf(context).top + 10,
          right: 12,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.of(context).pop(),
            child: const Padding(
              padding: EdgeInsets.all(10),
              child: AppSvgIcon('close', color: Colors.white, size: 24),
            ),
          ),
        ),
      ]),
    ),
  );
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
  const _LocalArticleComment({required this.text, required this.createdAt, this.authorName = ''});
  final String text;
  final DateTime createdAt;
  final String authorName;

  Map<String, dynamic> toMap() => <String, dynamic>{
    'text': text, 'createdAt': createdAt.toIso8601String(), 'authorName': authorName,
  };

  factory _LocalArticleComment.fromMap(Map<String, dynamic> map) => _LocalArticleComment(
        text: map['text']?.toString() ?? '',
        createdAt: DateTime.tryParse(map['createdAt']?.toString() ?? '') ?? DateTime.now(),
        authorName: map['authorName']?.toString() ?? '',
      );

  factory _LocalArticleComment.fromCommunityMap(Map<String, dynamic> map) {
    final rawDate = map['created_at'];
    final date = rawDate is num
        ? DateTime.fromMillisecondsSinceEpoch(rawDate.toInt() * 1000, isUtc: true).toLocal()
        : DateTime.tryParse(rawDate?.toString() ?? '')?.toLocal() ?? DateTime.now();
    return _LocalArticleComment(
      text: map['body']?.toString() ?? '',
      authorName: map['author_name']?.toString() ?? 'Utilizador',
      createdAt: date,
    );
  }
}
