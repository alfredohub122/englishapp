import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../shared/widgets/app_snackbar.dart';
import '../data/news_service.dart';
import '../../browser/data/browser_library.dart';
import '../../../core/sync/cloud_sync_service.dart';
import '../../browser/navigation/browser_navigation.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_bar_surface.dart';
import '../../../core/localization/app_localization.dart';
import '../../../shared/widgets/app_icon.dart';
import '../../../shared/widgets/app_loader.dart';
import '../../../shared/widgets/quality_network_image.dart';
import '../../../shared/widgets/app_popup.dart';

import 'package:flutter/material.dart' as flutter_material show
    HeroFlightDirection,
    MaterialRectArcTween,
    SnackBar;

String _stableHash(String value) {
  var hash = 0x811c9dc5;
  for (final code in value.codeUnits) {
    hash = ((hash ^ code) * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

/// Leitor editorial do BrowseIt. A estrutura segue a versão HTML:
/// título, rich text, imagem, metadados, reações, comentários e compositor fixo.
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
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _commentsKey = GlobalKey();
  final List<_LocalArticleComment> _comments = <_LocalArticleComment>[];

  bool _commentFocused = false;
  bool _summaryExpanded = false;
  bool _loadingComments = true;
  bool _savingComment = false;
  bool _liked = false;
  int _likes = 0;
  int _views = 0;
  String? _fetchedBody;
  bool _loadingBody = false;

  String get _encodedId => base64Url.encode(utf8.encode(widget.article.id));
  String get _safeId => _encodedId.replaceAll('=', '');
  String get _cloudNamespace => 'news_${_stableHash(widget.article.id)}';

  String get _storageKey => 'browseit_news_comments_$_encodedId';
  String get _reactionKey => 'browseit_news_like_$_safeId';
  String get _legacyReactionKey => 'browseit_news_reaction_$_encodedId';

  @override
  void initState() {
    super.initState();
    _commentController = TextEditingController();
    _commentFocusNode.addListener(_handleCommentFocus);

    _loadLocalState();
    if (widget.openComments) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToComments());
    }
    if (widget.article.content.trim().length < 240) _loadPublisherBody();
  }

  void _handleCommentFocus() {
    if (!mounted) return;
    setState(() => _commentFocused = _commentFocusNode.hasFocus);
  }

  @override
  void dispose() {
    _commentController.dispose();
    _commentFocusNode
      ..removeListener(_handleCommentFocus)
      ..dispose();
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
      _likes = preferences.getInt('browseit_news_like_count_$_safeId') ??
          preferences.getInt('$_legacyReactionKey-count') ?? (_liked ? 1 : 0);
    } catch (_) {
      // Uma falha nas preferências nunca impede a leitura da notícia.
    }

    if (widget.article.isCommunityPost) {
      try {
        final remoteComments = await NewsService.communityComments(widget.article);
        _comments
          ..clear()
          ..addAll(remoteComments.map(_LocalArticleComment.fromCommunityMap));
      } catch (_) {}
      try {
        _liked = await NewsService.communityLikeState(widget.article);
      } catch (_) {}
      _likes = widget.article.likeCount;
      try {
        _views = await NewsService.articleViews(widget.article);
      } catch (_) {}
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
      // A sincronização é opcional; os comentários locais continuam disponíveis.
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

    // Primeiro tenta recuperar a versão completa guardada localmente.
    final offline = await NewsService.findOpenedArticle(widget.article.url);
    if (!mounted) return;
    final offlineBody = offline?.content.trim() ?? '';
    if (offlineBody.length >= 240 || _looksLikeHtml(offlineBody)) {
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
      if (mounted) {
        showBrowseItSnackbar(
          context,
          flutter_material.SnackBar(content: Text(error.toString().replaceFirst('Bad state: ', ''))),
        );
      }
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
        if (mounted) {
          showBrowseItSnackbar(
            context,
            flutter_material.SnackBar(content: Text(error.toString().replaceFirst('Bad state: ', ''))),
          );
        }
      }
      return;
    }

    final next = !_liked;
    final nextCount = (_likes + (next ? 1 : -1)).clamp(0, 1 << 30).toInt();
    setState(() {
      _liked = next;
      _likes = nextCount;
    });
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

  void _toggleBookmark() {
    final saved = bookmarksController.entries.where((entry) => entry.url == widget.article.url).toList(growable: false);
    if (saved.isNotEmpty) {
      bookmarksController.remove(saved.first.id);
    } else {
      bookmarksController.add(widget.article.title, widget.article.url);
    }
    if (mounted) setState(() {});
  }

  Future<void> _copyLink() async {
    await Clipboard.setData(ClipboardData(text: widget.article.url));
    if (!mounted) return;
    showBrowseItSnackbar(context, flutter_material.SnackBar(content: Text(appText('copied_link', context))));
  }

  // Mantido exatamente o popup existente, conforme pedido.
  Widget _moreMenu() => LooplyPopupMenuButton<String>(
        tooltip: appText('more_options', context),
        svgIcon: 'more-vertical',
        menuWidth: 218,
        actions: <LooplyPopupAction<String>>[
          LooplyPopupAction(value: 'copy', label: appText('copy_link', context), svgIcon: 'copy'),
          LooplyPopupAction(value: 'original', label: appText('open_original_post', context), svgIcon: 'open-in-new'),
        ],
        onSelected: (value) {
          switch (value) {
            case 'copy':
              unawaited(_copyLink());
              break;
            case 'original':
              if (!widget.article.url.startsWith('browseit://local-news/')) {
                openOrbitTab(context, widget.article.url, title: widget.article.publisher);
              } else {
                showBrowseItSnackbar(context, flutter_material.SnackBar(content: Text(appText('local_post_created', context))));
              }
              break;
          }
        },
      );

  String get _mainImageUrl => widget.article.imageUrl?.trim() ?? '';
  String get _imageHeroTag => 'browseit-news-image-${_stableHash(_mainImageUrl.isEmpty ? widget.article.id : _mainImageUrl)}';

  void _openFullImage({String? url, String? heroTag}) {
    final imageUrl = (url ?? _mainImageUrl).trim();
    if (imageUrl.isEmpty) return;
    final tag = heroTag ?? _imageHeroTag;
    Navigator.of(context).push<void>(PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.black,
      transitionDuration: const Duration(milliseconds: 430),
      reverseTransitionDuration: const Duration(milliseconds: 360),
      pageBuilder: (_, __, ___) => _NewsImageViewer(url: imageUrl, heroTag: tag),
      transitionsBuilder: (_, animation, __, child) {
        final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        return FadeTransition(opacity: curved, child: child);
      },
    ));
  }

  Widget _mainImage() {
    final url = _mainImageUrl;
    final fallback = ColoredBox(
      color: settingsCardColor(context),
      child: Center(child: AppSvgIcon('image-error', color: mutedText(context), size: 34)),
    );
    return AspectRatio(
      aspectRatio: 1.5,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _openFullImage(),
        child: Hero(
          tag: _imageHeroTag,
          createRectTween: (begin, end) => flutter_material.MaterialRectArcTween(begin: begin, end: end),
          flightShuttleBuilder: _newsImageFlight,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: QualityNetworkImage(
              url: url,
              width: double.infinity,
              height: double.infinity,
              fit: BoxFit.cover,
              minWidth: 1,
              minHeight: 1,
              preserveOriginalAspectRatio: false,
              fallback: fallback,
            ),
          ),
        ),
      ),
    );
  }

  void _openRichLink(String rawUrl) {
    final uri = _resolveWebUri(rawUrl, widget.article.url);
    if (uri == null) return;
    openOrbitTab(context, uri.toString(), title: uri.host);
  }

  Widget _detailAction({required String icon, required String label, required VoidCallback onTap, bool active = false, Color? color}) {
    final foreground = color ?? (active ? const Color(0xFFE85D93) : mutedText(context));
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          AppSvgIcon(icon, size: 26, color: foreground),
          if (label.isNotEmpty) ...[
            const SizedBox(width: 7),
            Text(label, style: TextStyle(color: foreground, fontSize: 13)),
          ],
        ]),
      ),
    );
  }

  Widget _commentsSection(BuildContext context, Color text, Color muted, Color surface) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        key: _commentsKey,
        child: Row(children: [
          Expanded(child: Text(appText('comments', context), style: TextStyle(color: text, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -.4))),
          Text('${_comments.length}', style: TextStyle(color: muted, fontSize: 14, fontWeight: FontWeight.w500)),
        ]),
      ),
      const SizedBox(height: 8),
      if (_loadingComments)
        const Padding(padding: EdgeInsets.symmetric(vertical: 28), child: Center(child: BrowseItLoader(size: 22, strokeWidth: 2)))
      else if (_comments.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 30, bottom: 24),
          child: Text(
            appText('no_comments_yet', context),
            style: TextStyle(color: muted, fontSize: 14, height: 1.55),
          ),
        )
      else
        for (final comment in _comments)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: surface, shape: BoxShape.circle),
                child: Center(child: AppSvgIcon('profile', color: muted, size: 19)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (comment.authorName.isNotEmpty)
                    Text(comment.authorName, style: TextStyle(color: text, fontSize: 13, fontWeight: FontWeight.w700)),
                  Text(_publishedLabel(comment.createdAt), style: TextStyle(color: muted, fontSize: 11.5)),
                  const SizedBox(height: 5),
                  Text(comment.text, style: TextStyle(color: text, fontSize: 14.5, height: 1.45)),
                ]),
              ),
            ]),
          ),
    ]);
  }

  Future<void> _scrollToComments() async {
    final target = _commentsKey.currentContext;
    if (target == null) return;
    await Scrollable.ensureVisible(
      target,
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
      alignment: .12,
    );
  }

  String _publishedLabel(DateTime? value) {
    if (value == null) return appText('date_not_provided', context);
    final diff = DateTime.now().difference(value.toLocal());
    if (diff.isNegative) return appText('published_recently', context);
    if (diff.inMinutes < 1) return appText('just_now', context);
    if (diff.inMinutes < 60) return appText('minutes_ago', context).replaceAll('{count}', diff.inMinutes.toString());
    if (diff.inHours < 24) return appText('hours_ago', context).replaceAll('{count}', diff.inHours.toString());
    if (diff.inDays < 7) return appText('days_ago', context).replaceAll('{count}', diff.inDays.toString());
    final date = value.toLocal();
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  String get _articleBodySource {
    final content = widget.article.content.trim();
    if (content.isNotEmpty && (content.length >= 240 || _looksLikeHtml(content) || _looksLikeMarkdown(content))) return content;
    final fetched = _fetchedBody?.trim() ?? '';
    if (fetched.isNotEmpty && (fetched.length >= 120 || _looksLikeHtml(fetched) || _looksLikeMarkdown(fetched))) return fetched;
    return widget.article.summary.trim().isNotEmpty ? widget.article.summary.trim() : content;
  }

  @override
  Widget build(BuildContext context) {
    final article = widget.article;
    final text = mainText(context);
    final muted = mutedText(context);
    final bg = pageBg(context);
    final surface = settingsCardColor(context);
    final pill = pillColor(context);
    final divider = lineColor(context);
    final accent = accentColor(context);
    final descriptionSource = _articleBodySource;
    final hasDescription = descriptionSource.trim().isNotEmpty;
    final hasLongDescription = descriptionSource.length > 260 || _looksLikeHtml(descriptionSource);
    final isBookmarked = bookmarksController.contains(article.url);
    final dateLabel = _publishedLabel(article.publishedAt);
    final hasMainImage = _mainImageUrl.isNotEmpty;
    final viewLabel = appText(_views == 1 ? 'view' : 'views', context);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final systemOverlay = (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
      statusBarColor: pageBg(context),
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemOverlay,
      child: Scaffold(
        extendBodyBehindAppBar: false,
      backgroundColor: bg,
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        flexibleSpace: const FrostedAppBarBackground(),
        forceMaterialTransparency: true,
        toolbarHeight: 62,
        automaticallyImplyLeading: false,
        primary: true,
        backgroundColor: Colors.transparent,
        foregroundColor: text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: 22,
        leadingWidth: 64,
        leading: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.of(context).maybePop(),
          child: Center(child: AppSvgIcon('back', color: text, size: 24)),
        ),
        title: Text(appText('post', context), style: TextStyle(color: text, fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -.45)),
        actions: [_moreMenu(), const SizedBox(width: 7)],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: .7, color: divider.withOpacity(.55)),
        ),
      ),
      body: FrostedAppBarBody(
            toolbarHeight: 62,
            bottomHeight: 1,
            child: LayoutBuilder(
        builder: (_, constraints) {
          final contentWidth = constraints.maxWidth.clamp(0.0, 720.0).toDouble();
          return Stack(
            fit: StackFit.expand,
            children: [
              Center(
                child: SizedBox(
                  width: contentWidth,
                  child: ListView(
                    controller: _scrollController,
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(18, 22, 18, 126),
                    children: [

          Builder(builder: (_) {
            final publisherName = article.publisher.trim().isEmpty ? 'BrowseIt News' : article.publisher.trim();
            final avatarUrl = article.authorAvatarUrl?.trim() ?? '';
            return Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: pill,
                  foregroundImage: avatarUrl.startsWith('http') ? NetworkImage(avatarUrl) : null,
                  child: avatarUrl.startsWith('http') ? null : Text(
                    publisherName.isNotEmpty ? publisherName.substring(0, 1).toUpperCase() : 'B',
                    style: TextStyle(color: text, fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    publisherName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: text, fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            );
          }),
          const SizedBox(height: 17),
          Text(
            article.title.trim().isEmpty ? appText('untitled_news', context) : article.title,
            style: TextStyle(color: text, fontSize: 22, height: 1.31, fontWeight: FontWeight.w700, letterSpacing: -.55),
          ),
          if (_loadingBody && article.content.trim().length < 240 && !article.url.startsWith('browseit://local-news/')) ...[
            const SizedBox(height: 12),
            Row(children: [
              const BrowseItLoader(size: 15, strokeWidth: 1.8),
              const SizedBox(width: 8),
              Text(appText('loading_description', context), style: TextStyle(color: muted, fontSize: 12)),
            ]),
          ],
          if (hasDescription) ...[
            const SizedBox(height: 16),
            AnimatedSize(
              duration: const Duration(milliseconds: 360),
              curve: Curves.easeInOutCubic,
              alignment: Alignment.topCenter,
              child: Stack(
                children: [
                  ClipRect(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: _summaryExpanded ? double.infinity : 150),
                      child: _RichArticleBody(
                        key: ValueKey('${article.id}:${descriptionSource.hashCode}'),
                        source: descriptionSource,
                        baseUrl: article.url,
                        textColor: text.withOpacity(.94),
                        mutedColor: muted,
                        accentColor: accent,
                        surfaceColor: surface,
                        pillColor: pill,
                        lineColor: divider,
                        onOpenLink: _openRichLink,
                        onOpenImage: (url, tag) => _openFullImage(url: url, heroTag: tag),
                      ),
                    ),
                  ),
                  if (!_summaryExpanded && hasLongDescription)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 42,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [bg.withOpacity(0), bg],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (hasLongDescription)
              Align(
                alignment: Alignment.centerLeft,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _summaryExpanded = !_summaryExpanded),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 7, bottom: 1, right: 14),
                    child: Text(
                      _summaryExpanded ? appText('read_less', context) : appText('read_more', context),
                      style: TextStyle(color: accent, fontSize: 16, fontWeight: FontWeight.w700, height: 1.3),
                    ),
                  ),
                ),
              ),
          ],
          if (hasMainImage) ...[
            const SizedBox(height: 21),
            _mainImage(),
          ],
          const SizedBox(height: 14),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 3,
            children: [
              Text(dateLabel, style: TextStyle(color: muted, fontSize: 13)),
              Text('·', style: TextStyle(color: muted, fontSize: 13)),
              Text('$_views $viewLabel', style: TextStyle(color: muted, fontSize: 13)),
            ],
          ),
          Divider(height: 28, thickness: .8, color: divider.withOpacity(.75)),
          SizedBox(
            height: 68,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
              _detailAction(icon: 'comment', label: '${_comments.length}', onTap: _scrollToComments),
              _detailAction(icon: _liked ? 'heart-filled' : 'heart', label: '$_likes', onTap: _toggleLike, active: _liked),
              _detailAction(
                icon: isBookmarked ? 'bookmark-filled' : 'bookmark',
                label: '',
                onTap: _toggleBookmark,
                active: isBookmarked,
                color: isBookmarked ? accent : muted,
              ),
              ],
            ),
          ),
          Divider(height: 28, thickness: .8, color: divider.withOpacity(.75)),
          const SizedBox(height: 3),
          _commentsSection(context, text, muted, surface),
        
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _CommentComposer(
                  controller: _commentController,
                  focusNode: _commentFocusNode,
                  focused: _commentFocused,
                  saving: _savingComment,
                  onChanged: () => setState(() {}),
                  onSubmit: _postComment,
                ),
              ),
            ],
          );
        },
      )
          ),
      ),
    );
  }
}

/// Compositor fixo e independente do fade: o fundo desaparece progressivamente
/// no sentido vertical, mas o campo permanece sólido e nítido em qualquer tema.
class _CommentComposer extends StatelessWidget {
  const _CommentComposer({
    required this.controller,
    required this.focusNode,
    required this.focused,
    required this.saving,
    required this.onChanged,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool focused;
  final bool saving;
  final VoidCallback onChanged;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final muted = mutedText(context);
    final text = mainText(context);
    final bg = pageBg(context);
    final inputSurface = inputBarTone(context);
    final borderColor = lineColor(context);
    final accent = accentColor(context);
    final layoutWidth = MediaQuery.sizeOf(context).width.clamp(0.0, 720.0).toDouble();
    final width = layoutWidth * (focused ? .96 : .92);
    final barHeight = focused ? 54.0 : 52.0;
    final bottomPadding = 12.0;

    return SizedBox(
      width: double.infinity,
      height: 104,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Apenas o espaço atrás do composer recebe o fade. Não há blur nem
          // O input e a superfície abaixo dele permanecem sólidos e opacos.
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0, .24, .62, 1],
                  colors: [
                    bg.withOpacity(0),
                    bg.withOpacity(.38),
                    bg.withOpacity(.84),
                    bg,
                  ],
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomPadding),
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  width: width,
                  height: barHeight,
                  padding: const EdgeInsets.only(left: 17, right: 5),
                  decoration: BoxDecoration(
                    color: inputSurface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: borderColor.withOpacity(focused ? .9 : .58),
                      width: focused ? 1.0 : .75,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: controller,
                          focusNode: focusNode,
                          minLines: 1,
                          maxLines: 1,
                          textAlignVertical: TextAlignVertical.center,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => onSubmit(),
                          onChanged: (_) => onChanged(),
                          style: TextStyle(
                            color: text,
                            fontSize: 15,
                            height: 1.2,
                          ),
                          cursorColor: accent,
                          decoration: InputDecoration(
                            hintText: appText('write_comment', context),
                            hintStyle: TextStyle(
                              color: muted.withOpacity(.9),
                              fontSize: 14.5,
                              height: 1.2,
                            ),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            focusedErrorBorder: InputBorder.none,
                            filled: false,
                            isCollapsed: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Material(
                        color: controller.text.trim().isEmpty ? pillColor(context) : accent,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: controller.text.trim().isEmpty || saving ? null : onSubmit,
                          child: SizedBox(
                            width: 42,
                            height: 42,
                            child: Center(
                              child: saving
                                  ? SizedBox(
                                      width: 17,
                                      height: 17,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 1.8,
                                        color: muted,
                                      ),
                                    )
                                  : AppSvgIcon(
                                      'send',
                                      size: 21,
                                      color: controller.text.trim().isEmpty ? muted : Colors.white,
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Leitor de rich text para HTML de feeds internacionais/RSS e Markdown simples.
/// Não exige pacote adicional: suporta blocos, inline styles, listas, links,
/// citações, imagens/legendas, tabelas e texto Unicode/RTL.
class _RichArticleBody extends StatefulWidget {
  const _RichArticleBody({
    super.key,
    required this.source,
    required this.baseUrl,
    required this.textColor,
    required this.mutedColor,
    required this.accentColor,
    required this.surfaceColor,
    required this.pillColor,
    required this.lineColor,
    required this.onOpenLink,
    required this.onOpenImage,
  });

  final String source;
  final String baseUrl;
  final Color textColor;
  final Color mutedColor;
  final Color accentColor;
  final Color surfaceColor;
  final Color pillColor;
  final Color lineColor;
  final ValueChanged<String> onOpenLink;
  final void Function(String url, String heroTag) onOpenImage;

  @override
  State<_RichArticleBody> createState() => _RichArticleBodyState();
}

class _RichArticleBodyState extends State<_RichArticleBody> {
  final Map<String, TapGestureRecognizer> _linkRecognizers = <String, TapGestureRecognizer>{};

  @override
  void didUpdateWidget(covariant _RichArticleBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source || oldWidget.baseUrl != widget.baseUrl) {
      _disposeRecognizers();
    }
  }

  void _disposeRecognizers() {
    for (final recognizer in _linkRecognizers.values) {
      recognizer.dispose();
    }
    _linkRecognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  TextStyle get _baseStyle => TextStyle(
        color: widget.textColor,
        fontSize: 17.0,
        height: 1.43,
        fontWeight: FontWeight.w400,
        letterSpacing: .01,
      );

  @override
  Widget build(BuildContext context) {
    final source = !_looksLikeHtml(widget.source) && _looksLikeMarkdown(widget.source)
        ? _markdownToHtml(widget.source)
        : widget.source;
    final nodes = _HtmlFragmentParser.parse(source);
    final blocks = _buildBlocks(nodes);
    if (blocks.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: blocks);
  }

  List<Widget> _buildBlocks(List<_HtmlNode> nodes) {
    final result = <Widget>[];
    for (final node in nodes) {
      if (node.tag == '#text') {
        final raw = node.text ?? '';
        if (raw.trim().isEmpty) continue;
        final parts = raw.trim().split(RegExp(r'\n\s*\n+'));
        for (final part in parts) {
          final value = part.replaceAll(RegExp(r'[\t\r\n]+'), ' ').trim();
          if (value.isNotEmpty) result.add(_paragraph(<_HtmlNode>[_HtmlNode.textNode(value)]));
        }
        continue;
      }

      switch (node.tag) {
        case 'p':
          if (_containsBlockChildren(node.children)) {
            result.addAll(_buildBlocks(node.children));
          } else {
            result.add(_paragraph(node.children, node: node));
          }
          break;
        case 'h1':
        case 'h2':
        case 'h3':
        case 'h4':
        case 'h5':
        case 'h6':
          final size = switch (node.tag) {
            'h1' => 23.0,
            'h2' => 20.5,
            'h3' => 18.5,
            'h4' => 17.5,
            _ => 16.8,
          };
          result.add(Padding(
            padding: EdgeInsets.only(top: node.tag == 'h1' ? 8 : 17, bottom: 8),
            child: RichText(
              textDirection: _direction(node, node.children),
              text: TextSpan(children: _inlineSpans(node.children, _baseStyle.copyWith(fontSize: size, fontWeight: FontWeight.w800, height: 1.28, letterSpacing: -.25))),
            ),
          ));
          break;
        case 'div':
        case 'section':
        case 'article':
        case 'main':
        case 'html':
        case 'body':
        case 'head':
        case 'header':
        case 'footer':
        case 'content:encoded':
        case 'description':
          if (_containsBlockChildren(node.children)) {
            result.addAll(_buildBlocks(node.children));
          } else if (_inlineText(node.children).trim().isNotEmpty) {
            result.add(_paragraph(node.children, node: node));
          }
          break;
        case 'ul':
        case 'ol':
          result.add(_buildList(node));
          break;
        case 'blockquote':
          result.add(Container(
            margin: const EdgeInsets.symmetric(vertical: 12),
            padding: const EdgeInsets.fromLTRB(14, 11, 13, 11),
            decoration: BoxDecoration(
              color: widget.surfaceColor,
              border: Border(left: BorderSide(color: widget.accentColor, width: 3)),
              borderRadius: const BorderRadius.horizontal(right: Radius.circular(8)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _buildBlocks(node.children)),
          ));
          break;
        case 'figure':
          result.add(_buildFigure(node));
          break;
        case 'img':
          final image = _buildImageNode(node);
          if (image != null) result.add(image);
          break;
        case 'hr':
          result.add(Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Divider(height: 1, thickness: .8, color: widget.lineColor),
          ));
          break;
        case 'table':
          result.add(_buildTable(node));
          break;
        case 'pre':
          result.add(Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(vertical: 10),
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(color: widget.surfaceColor, borderRadius: BorderRadius.circular(9)),
            child: SelectableText(_plainText(node), style: _baseStyle.copyWith(fontFamily: 'monospace', fontSize: 13, height: 1.5)),
          ));
          break;
        case 'br':
          result.add(const SizedBox(height: 8));
          break;
        case 'script':
        case 'style':
        case 'noscript':
        case 'iframe':
        case 'object':
        case 'embed':
        case 'svg':
          break;
        default:
          if (_containsBlockChildren(node.children)) {
            result.addAll(_buildBlocks(node.children));
          } else if (_inlineText(node.children).trim().isNotEmpty) {
            result.add(_paragraph(<_HtmlNode>[node]));
          }
      }
    }
    return result;
  }

  Widget _paragraph(List<_HtmlNode> children, {_HtmlNode? node}) {
    final style = node == null ? _baseStyle : _applyInlineCss(_baseStyle, node.attributes['style']);
    final align = _textAlign(node?.attributes['style']);
    final direction = _direction(node, children);
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: RichText(
        textDirection: direction,
        textAlign: align,
        text: TextSpan(style: style, children: _inlineSpans(children, style)),
      ),
    );
  }

  Widget _buildList(_HtmlNode list) {
    final items = list.children.where((child) => child.tag == 'li').toList(growable: false);
    if (items.isEmpty) return const SizedBox.shrink();
    final ordered = list.tag == 'ol';
    final start = int.tryParse(list.attributes['start'] ?? '') ?? 1;
    return Padding(
      padding: const EdgeInsets.only(top: 3, bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < items.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: ordered ? 25 : 17,
                child: Text(
                  ordered ? '${start + i}.' : '•',
                  style: _baseStyle.copyWith(fontWeight: FontWeight.w600, color: widget.textColor),
                ),
              ),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (items[i].children.where((child) => child.tag != 'ul' && child.tag != 'ol').isNotEmpty)
                    RichText(
                      textDirection: _direction(items[i], items[i].children),
                      text: TextSpan(style: _baseStyle, children: _inlineSpans(
                        items[i].children.where((child) => child.tag != 'ul' && child.tag != 'ol').toList(growable: false),
                        _baseStyle,
                      )),
                    ),
                  for (final nested in items[i].children.where((child) => child.tag == 'ul' || child.tag == 'ol'))
                    _buildList(nested),
                ]),
              ),
            ]),
          ),
      ]),
    );
  }

  Widget _buildFigure(_HtmlNode figure) {
    final result = <Widget>[];
    for (final child in figure.children) {
      if (child.tag == 'img') {
        final image = _buildImageNode(child);
        if (image != null) result.add(image);
      } else if (child.tag == 'figcaption') {
        result.add(Padding(
          padding: const EdgeInsets.only(top: 7, bottom: 3),
          child: RichText(
            text: TextSpan(
              style: _baseStyle.copyWith(color: widget.mutedColor, fontSize: 13, height: 1.4),
              children: _inlineSpans(child.children, _baseStyle.copyWith(color: widget.mutedColor, fontSize: 13, height: 1.4)),
            ),
          ),
        ));
      } else {
        result.addAll(_buildBlocks(<_HtmlNode>[child]));
      }
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: result),
    );
  }

  Widget? _buildImageNode(_HtmlNode node) {
    final url = _resolveWebUri(
      node.attributes['src'] ?? node.attributes['data-src'] ?? node.attributes['data-original'] ?? node.attributes['srcset']?.split(',').first.trim().split(' ').first,
      widget.baseUrl,
    );
    if (url == null) return null;
    final heroTag = 'browseit-news-rich-image-${_stableHash(url.toString())}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.onOpenImage(url.toString(), heroTag),
          child: Hero(
            tag: heroTag,
            createRectTween: (begin, end) => flutter_material.MaterialRectArcTween(begin: begin, end: end),
            flightShuttleBuilder: _newsImageFlight,
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: QualityNetworkImage(
                url: url.toString(),
                width: double.infinity,
                fit: BoxFit.cover,
                minWidth: 1,
                minHeight: 1,
                fallback: ColoredBox(
                  color: widget.surfaceColor,
                  child: Center(child: AppSvgIcon('image-error', color: widget.mutedColor, size: 28)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTable(_HtmlNode table) {
    final rows = _findDescendants(table, 'tr');
    if (rows.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var rowIndex = 0; rowIndex < rows.length; rowIndex++)
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final cell in rows[rowIndex].children.where((child) => child.tag == 'td' || child.tag == 'th'))
                Container(
                  width: 144,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: cell.tag == 'th' || rowIndex == 0 ? widget.pillColor : widget.surfaceColor,
                    border: Border.all(color: widget.lineColor, width: .6),
                  ),
                  child: RichText(
                    text: TextSpan(
                      style: _baseStyle.copyWith(fontSize: 13.5, fontWeight: cell.tag == 'th' ? FontWeight.w700 : FontWeight.w400),
                      children: _inlineSpans(cell.children, _baseStyle.copyWith(fontSize: 13)),
                    ),
                  ),
                ),
            ]),
        ]),
      ),
    );
  }

  List<InlineSpan> _inlineSpans(List<_HtmlNode> nodes, TextStyle inherited) {
    final spans = <InlineSpan>[];
    for (final node in nodes) {
      if (node.tag == '#text') {
        final value = node.text ?? '';
        if (value.isNotEmpty) spans.add(TextSpan(text: value));
        continue;
      }
      if (node.tag == 'br') {
        spans.add(const TextSpan(text: '\n'));
        continue;
      }
      if (node.tag == 'img') {
        final url = _resolveWebUri(node.attributes['src'] ?? node.attributes['data-src'], widget.baseUrl);
        if (url != null) {
          spans.add(WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
              child: SizedBox(
                width: 112,
                height: 76,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(7),
                  child: QualityNetworkImage(
                    url: url.toString(),
                    width: 112,
                    height: 76,
                    fit: BoxFit.cover,
                    minWidth: 1,
                    minHeight: 1,
                    fallback: ColoredBox(color: widget.surfaceColor),
                  ),
                ),
              ),
            ),
          ));
        }
        continue;
      }

      var style = _applyInlineCss(inherited, node.attributes['style']);
      switch (node.tag) {
        case 'strong':
        case 'b':
          style = style.copyWith(fontWeight: FontWeight.w800);
          break;
        case 'em':
        case 'i':
        case 'cite':
          style = style.copyWith(fontStyle: FontStyle.italic);
          break;
        case 'u':
          style = style.copyWith(decoration: TextDecoration.underline);
          break;
        case 's':
        case 'del':
        case 'strike':
          style = style.copyWith(decoration: TextDecoration.lineThrough);
          break;
        case 'small':
          style = style.copyWith(fontSize: (style.fontSize ?? 16.5) * .86);
          break;
        case 'big':
          style = style.copyWith(fontSize: (style.fontSize ?? 16.5) * 1.12);
          break;
        case 'code':
        case 'kbd':
          style = style.copyWith(fontFamily: 'monospace', fontSize: (style.fontSize ?? 16.5) * .9, backgroundColor: widget.pillColor);
          break;
        case 'mark':
          style = style.copyWith(backgroundColor: widget.accentColor.withOpacity(.22), color: widget.textColor);
          break;
        case 'sub':
        case 'sup':
          style = style.copyWith(fontSize: (style.fontSize ?? 16.5) * .76);
          break;
        case 'a':
          style = style.copyWith(color: widget.accentColor, decoration: TextDecoration.none, fontWeight: FontWeight.w500);
          final href = _resolveWebUri(node.attributes['href'], widget.baseUrl);
          if (href != null) {
            final recognizer = _linkRecognizers.putIfAbsent(href.toString(), () {
              return TapGestureRecognizer()..onTap = () => widget.onOpenLink(href.toString());
            });
            spans.add(TextSpan(children: _inlineSpans(node.children, style), style: style, recognizer: recognizer));
            continue;
          }
          break;
        case 'font':
          final color = _parseCssColor(node.attributes['color']);
          if (color != null) style = style.copyWith(color: color);
          break;
      }
      spans.add(TextSpan(style: style, children: _inlineSpans(node.children, style)));
    }
    return spans;
  }

  bool _containsBlockChildren(List<_HtmlNode> nodes) => nodes.any((node) => const <String>{
        'p', 'div', 'section', 'article', 'html', 'body', 'head', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'ul', 'ol', 'blockquote', 'figure', 'img', 'hr', 'table', 'pre',
      }.contains(node.tag));

  String _inlineText(List<_HtmlNode> nodes) => nodes.map(_plainText).join();

  String _plainText(_HtmlNode node) {
    if (node.tag == '#text') return node.text ?? '';
    if (node.tag == 'br') return '\n';
    return node.children.map(_plainText).join();
  }

  TextDirection _direction(_HtmlNode? node, [List<_HtmlNode>? content]) {
    final dir = (node?.attributes['dir'] ?? _cssDeclarations(node?.attributes['style'])['direction'])?.toLowerCase();
    if (dir == 'rtl') return TextDirection.rtl;
    if (dir == 'ltr') return TextDirection.ltr;
    final sample = content?.map(_plainText).join() ?? (node == null ? '' : _plainText(node));
    final rtlCharacters = RegExp(r'[\u0590-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFF]').allMatches(sample).length;
    final letterCharacters = RegExp(r'[A-Za-z\u00C0-\u024F\u0370-\u052F\u0590-\u08FF]').allMatches(sample).length;
    return rtlCharacters > 0 && rtlCharacters >= (letterCharacters * .18) ? TextDirection.rtl : TextDirection.ltr;
  }

  TextAlign _textAlign(String? css) {
    final align = _cssDeclarations(css)['text-align']?.toLowerCase();
    return switch (align) {
      'center' => TextAlign.center,
      'right' => TextAlign.right,
      'justify' => TextAlign.justify,
      _ => TextAlign.start,
    };
  }

  TextStyle _applyInlineCss(TextStyle base, String? css) {
    final styles = _cssDeclarations(css);
    var result = base;
    final color = _parseCssColor(styles['color']);
    final background = _parseCssColor(styles['background-color']);
    if (color != null) result = result.copyWith(color: color);
    if (background != null) result = result.copyWith(backgroundColor: background);
    final weight = styles['font-weight']?.toLowerCase();
    if (weight == 'bold' || weight == 'bolder' || (int.tryParse(weight ?? '') ?? 0) >= 600) {
      result = result.copyWith(fontWeight: FontWeight.w700);
    }
    if (styles['font-style']?.toLowerCase() == 'italic') result = result.copyWith(fontStyle: FontStyle.italic);
    final decoration = styles['text-decoration']?.toLowerCase() ?? '';
    if (decoration.contains('underline')) result = result.copyWith(decoration: TextDecoration.underline);
    if (decoration.contains('line-through')) result = result.copyWith(decoration: TextDecoration.lineThrough);
    final size = styles['font-size'];
    if (size != null) {
      final match = RegExp(r'([0-9.]+)\s*(px|pt|em|rem|%)?').firstMatch(size);
      if (match != null) {
        final value = double.tryParse(match.group(1) ?? '');
        if (value != null && value > 0) {
          final unit = match.group(2);
          final px = switch (unit) {
            'pt' => value * 1.333,
            'em' || 'rem' => value * (base.fontSize ?? 16.5),
            '%' => value * (base.fontSize ?? 16.5) / 100,
            _ => value,
          };
          result = result.copyWith(fontSize: px.clamp(9.0, 38.0).toDouble());
        }
      }
    }
    return result;
  }

  Map<String, String> _cssDeclarations(String? source) {
    final result = <String, String>{};
    if (source == null) return result;
    for (final declaration in source.split(';')) {
      final index = declaration.indexOf(':');
      if (index <= 0) continue;
      result[declaration.substring(0, index).trim().toLowerCase()] = declaration.substring(index + 1).trim();
    }
    return result;
  }

  Color? _parseCssColor(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final raw = value.trim().toLowerCase();
    const names = <String, int>{
      'black': 0xFF000000, 'white': 0xFFFFFFFF, 'red': 0xFFF44336,
      'blue': 0xFF2196F3, 'green': 0xFF4CAF50, 'yellow': 0xFFFFEB3B,
      'gray': 0xFF9E9E9E, 'grey': 0xFF9E9E9E, 'orange': 0xFFFF9800,
      'purple': 0xFF9C27B0, 'transparent': 0x00000000,
    };
    if (names.containsKey(raw)) return Color(names[raw]!);
    if (raw.startsWith('#')) {
      var hex = raw.substring(1);
      if (hex.length == 3) hex = hex.split('').map((c) => '$c$c').join();
      if (hex.length == 6) hex = 'FF$hex';
      if (hex.length == 8) {
        final value = int.tryParse(hex, radix: 16);
        if (value != null) return Color(value);
      }
    }
    final rgb = RegExp(r'rgba?\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)').firstMatch(raw);
    if (rgb != null) {
      final r = int.tryParse(rgb.group(1) ?? '') ?? 0;
      final g = int.tryParse(rgb.group(2) ?? '') ?? 0;
      final b = int.tryParse(rgb.group(3) ?? '') ?? 0;
      return Color.fromARGB(255, r.clamp(0, 255).toInt(), g.clamp(0, 255).toInt(), b.clamp(0, 255).toInt());
    }
    return null;
  }

  List<_HtmlNode> _findDescendants(_HtmlNode node, String tag) {
    final result = <_HtmlNode>[];
    void visit(_HtmlNode current) {
      for (final child in current.children) {
        if (child.tag == tag) result.add(child);
        visit(child);
      }
    }
    visit(node);
    return result;
  }
}

/// Hero shuttle com arco de movimento e arredondamento que desaparece ao abrir.
Widget _newsImageFlight(
  BuildContext flightContext,
  Animation<double> animation,
  flutter_material.HeroFlightDirection direction,
  BuildContext fromHeroContext,
  BuildContext toHeroContext,
) {
  final fromHero = fromHeroContext.widget as Hero;
  final toHero = toHeroContext.widget as Hero;
  final isPush = direction == flutter_material.HeroFlightDirection.push;
  final radius = Tween<double>(begin: isPush ? 18 : 0, end: isPush ? 0 : 18).animate(
    CurvedAnimation(parent: animation, curve: Curves.easeInOutCubicEmphasized),
  );
  final shuttle = isPush ? toHero.child : fromHero.child;
  return AnimatedBuilder(
    animation: radius,
    child: shuttle,
    builder: (context, child) => ClipRRect(
      borderRadius: BorderRadius.circular(radius.value),
      child: child,
    ),
  );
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
  bool _closing = false;

  void _finishDrag(DragEndDetails details) {
    if (_dragY > 110 || (details.primaryVelocity ?? 0) > 900) {
      if (!_closing) {
        _closing = true;
        Navigator.of(context).pop();
      }
    } else {
      setState(() => _dragY = 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onVerticalDragUpdate: (details) => setState(() => _dragY = (_dragY + details.delta.dy).clamp(0, 500).toDouble()),
        onVerticalDragEnd: _finishDrag,
        child: Stack(children: [
          Positioned.fill(
            child: Opacity(
              opacity: (1 - (_dragY / 420)).clamp(.15, 1).toDouble(),
              child: const ColoredBox(color: Colors.black),
            ),
          ),
          Positioned.fill(
            child: Transform.translate(
              offset: Offset(0, _dragY),
              child: Center(
                child: Hero(
                  tag: widget.heroTag,
                  createRectTween: (begin, end) => flutter_material.MaterialRectArcTween(begin: begin, end: end),
                  flightShuttleBuilder: _newsImageFlight,
                  child: QualityNetworkImage(
                    url: widget.url,
                    width: double.infinity,
                    height: double.infinity,
                    fit: BoxFit.contain,
                    minWidth: 1,
                    minHeight: 1,
                    fallback: const AppSvgIcon('broken-image', color: Colors.white54, size: 46),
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
              child: const Padding(padding: EdgeInsets.all(10), child: AppSvgIcon('close', color: Colors.white, size: 24)),
            ),
          ),
        ]),
      ),
    );
  }
}

class _HtmlNode {
  _HtmlNode(this.tag, {this.attributes = const <String, String>{}, this.text});
  factory _HtmlNode.textNode(String value) => _HtmlNode('#text', text: value);

  final String tag;
  final Map<String, String> attributes;
  final List<_HtmlNode> children = <_HtmlNode>[];
  final String? text;
}

class _HtmlFragmentParser {
  static const Set<String> _voidTags = <String>{'br', 'hr', 'img', 'source', 'wbr', 'meta', 'link', 'input'};
  static const Set<String> _blockedTags = <String>{'script', 'style', 'iframe', 'object', 'embed', 'svg', 'math', 'form'};

  static List<_HtmlNode> parse(String input) {
    var source = input.trim();
    if (source.isEmpty) return const <_HtmlNode>[];
    source = source
        .replaceAll(RegExp(r'<!\[CDATA\[', caseSensitive: false), '')
        .replaceAll(RegExp(r'\]\]>', caseSensitive: false), '')
        .replaceAll(RegExp(r'<!--([\s\S]*?)-->'), ' ');

    // Feeds por vezes entregam o HTML escapado dentro de CDATA/XML.
    if (!RegExp(r'<\s*[a-z][a-z0-9:_-]*\b', caseSensitive: false).hasMatch(source) && source.contains('&lt;')) {
      source = _decodeEntities(source);
    }

    // Remove conteúdo executável e elementos que não devem ser incorporados.
    for (final tag in _blockedTags) {
      source = source.replaceAll(RegExp('<$tag\\b[^>]*>[\\s\\S]*?</$tag\\s*>', caseSensitive: false), ' ');
      source = source.replaceAll(RegExp('<$tag\\b[^>]*/?>', caseSensitive: false), ' ');
    }

    final root = _HtmlNode('root');
    final stack = <_HtmlNode>[root];
    final tokens = RegExp(r'<[^>]+>|[^<]+').allMatches(source);

    for (final match in tokens) {
      final token = match.group(0) ?? '';
      if (token.isEmpty) continue;
      if (!token.startsWith('<')) {
        stack.last.children.add(_HtmlNode.textNode(_decodeEntities(token)));
        continue;
      }
      if (token.startsWith('<!') || token.startsWith('<?')) continue;

      final closing = RegExp(r'^</').hasMatch(token);
      final nameMatch = RegExp(r'^</?\s*([a-zA-Z][a-zA-Z0-9:_-]*)').firstMatch(token);
      if (nameMatch == null) continue;
      final tag = (nameMatch.group(1) ?? '').toLowerCase();
      if (tag.isEmpty) continue;

      if (closing) {
        for (var i = stack.length - 1; i > 0; i--) {
          if (stack[i].tag == tag) {
            stack.removeRange(i, stack.length);
            break;
          }
        }
        continue;
      }

      final attrs = <String, String>{};
      final attrSource = token.substring(nameMatch.end, token.length - 1);
      final attrRegex = RegExp(r'''([^\s=/>]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))''');
      for (final attr in attrRegex.allMatches(attrSource)) {
        final key = (attr.group(1) ?? '').toLowerCase();
        if (key.startsWith('on') || key == 'srcdoc') continue;
        final value = attr.group(2) ?? attr.group(3) ?? attr.group(4) ?? '';
        if (const <String>{'href', 'src', 'srcset', 'data-src', 'data-original', 'alt', 'title', 'style', 'dir', 'start', 'width', 'height', 'color'}.contains(key)) {
          attrs[key] = _decodeEntities(value);
        }
      }

      final node = _HtmlNode(tag, attributes: attrs);
      stack.last.children.add(node);
      final selfClosing = token.endsWith('/>') || _voidTags.contains(tag);
      if (!selfClosing) stack.add(node);
    }
    return root.children;
  }
}

String _decodeEntities(String value) {
  const named = <String, String>{
    'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", '#39': "'",
    'nbsp': '\u00A0', 'ndash': '–', 'mdash': '—', 'hellip': '…', 'lsquo': '‘',
    'rsquo': '’', 'ldquo': '“', 'rdquo': '”', 'bull': '•', 'copy': '©', 'reg': '®',
    'trade': '™', 'euro': '€', 'pound': '£', 'yen': '¥', 'times': '×', 'divide': '÷',
    'deg': '°', 'plusmn': '±', 'laquo': '«', 'raquo': '»', 'acute': '´', 'middot': '·',
    'aacute': 'á', 'Aacute': 'Á', 'acirc': 'â', 'Acirc': 'Â', 'agrave': 'à', 'Agrave': 'À',
    'atilde': 'ã', 'Atilde': 'Ã', 'auml': 'ä', 'Auml': 'Ä', 'aring': 'å', 'Aring': 'Å',
    'ccedil': 'ç', 'Ccedil': 'Ç', 'eacute': 'é', 'Eacute': 'É', 'ecirc': 'ê', 'Ecirc': 'Ê',
    'egrave': 'è', 'Egrave': 'È', 'euml': 'ë', 'Euml': 'Ë', 'iacute': 'í', 'Iacute': 'Í',
    'icirc': 'î', 'Icirc': 'Î', 'igrave': 'ì', 'Igrave': 'Ì', 'iuml': 'ï', 'Iuml': 'Ï',
    'ntilde': 'ñ', 'Ntilde': 'Ñ', 'oacute': 'ó', 'Oacute': 'Ó', 'ocirc': 'ô', 'Ocirc': 'Ô',
    'ograve': 'ò', 'Ograve': 'Ò', 'otilde': 'õ', 'Otilde': 'Õ', 'ouml': 'ö', 'Ouml': 'Ö',
    'uacute': 'ú', 'Uacute': 'Ú', 'ucirc': 'û', 'Ucirc': 'Û', 'ugrave': 'ù', 'Ugrave': 'Ù',
    'uuml': 'ü', 'Uuml': 'Ü', 'szlig': 'ß', 'aelig': 'æ', 'AElig': 'Æ', 'oelig': 'œ', 'OElig': 'Œ',
  };
  return value.replaceAllMapped(RegExp(r'&(#x[0-9a-fA-F]+|#\d+|[a-zA-Z]+);'), (match) {
    final entity = match.group(1) ?? '';
    if (entity.startsWith('#x')) {
      final code = int.tryParse(entity.substring(2), radix: 16);
      if (code != null && code >= 0 && code <= 0x10FFFF) return String.fromCharCode(code);
    } else if (entity.startsWith('#')) {
      final code = int.tryParse(entity.substring(1));
      if (code != null && code >= 0 && code <= 0x10FFFF) return String.fromCharCode(code);
    } else {
      final replacement = named[entity] ?? named[entity.toLowerCase()];
      if (replacement != null) return replacement;
    }
    return match.group(0) ?? '';
  });
}

bool _looksLikeHtml(String source) => RegExp(
      r'<\s*(p|div|span|font|h[1-6]|strong|b|em|i|u|s|del|code|pre|ul|ol|li|blockquote|figure|figcaption|img|picture|source|a|table|thead|tbody|tr|td|th|br|hr|section|article)\b',
      caseSensitive: false,
    ).hasMatch(source);

bool _looksLikeMarkdown(String source) => RegExp(r'(^|\n)\s*(#{1,6}\s|[-*+]\s|\d+\.\s|>\s)|\*\*[^*]+\*\*|\[[^\]]+\]\([^)]+\)', multiLine: true).hasMatch(source);

String _markdownToHtml(String source) {
  String escape(String value) => value.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
  String inline(String value) {
    var text = escape(value);
    text = text.replaceAllMapped(RegExp(r'!\[([^\]]*)\]\((https?://[^\s)]+)\)'), (m) => '<img alt="${m[1]}" src="${m[2]}" />');
    text = text.replaceAllMapped(RegExp(r'\[([^\]]+)\]\((https?://[^\s)]+)\)'), (m) => '<a href="${m[2]}">${m[1]}</a>');
    text = text.replaceAllMapped(RegExp(r'\*\*(.+?)\*\*|__(.+?)__'), (m) => '<strong>${m[1] ?? m[2]}</strong>');
    text = text.replaceAllMapped(RegExp(r'\*([^*]+)\*|_([^_]+)_'), (m) => '<em>${m[1] ?? m[2]}</em>');
    text = text.replaceAllMapped(RegExp(r'`([^`]+)`'), (m) => '<code>${m[1]}</code>');
    return text;
  }

  final lines = source.replaceAll('\r', '').split('\n');
  final output = StringBuffer();
  final paragraph = <String>[];
  final list = <String>[];
  String? listTag;

  void flushParagraph() {
    if (paragraph.isEmpty) return;
    output.write('<p>${inline(paragraph.join(' '))}</p>');
    paragraph.clear();
  }

  void flushList() {
    if (list.isEmpty || listTag == null) return;
    output.write('<$listTag>${list.map((item) => '<li>${inline(item)}</li>').join()}</$listTag>');
    list.clear();
    listTag = null;
  }

  for (final raw in lines) {
    final line = raw.trim();
    if (line.isEmpty) {
      flushParagraph();
      flushList();
      continue;
    }
    final heading = RegExp(r'^(#{1,6})\s+(.*)$').firstMatch(line);
    if (heading != null) {
      flushParagraph();
      flushList();
      final level = heading.group(1)!.length;
      output.write('<h$level>${inline(heading.group(2) ?? '')}</h$level>');
      continue;
    }
    if (RegExp(r'^(-{3,}|\*{3,}|_{3,})$').hasMatch(line)) {
      flushParagraph();
      flushList();
      output.write('<hr/>');
      continue;
    }
    if (line.startsWith('>')) {
      flushParagraph();
      flushList();
      output.write('<blockquote><p>${inline(line.replaceFirst(RegExp(r'^>\s?'), ''))}</p></blockquote>');
      continue;
    }
    final unordered = RegExp(r'^[-*+]\s+(.*)$').firstMatch(line);
    final ordered = RegExp(r'^\d+[.)]\s+(.*)$').firstMatch(line);
    if (unordered != null || ordered != null) {
      flushParagraph();
      final tag = ordered != null ? 'ol' : 'ul';
      if (listTag != null && listTag != tag) flushList();
      listTag = tag;
      list.add(unordered?.group(1) ?? ordered?.group(1) ?? '');
      continue;
    }
    flushList();
    paragraph.add(line);
  }
  flushParagraph();
  flushList();
  return output.toString();
}

Uri? _resolveWebUri(String? raw, String baseUrl) {
  if (raw == null || raw.trim().isEmpty) return null;
  try {
    final value = raw.trim();
    Uri uri = Uri.parse(value);
    if (value.startsWith('//')) uri = Uri.parse('https:$value');
    if (!uri.hasScheme) {
      final base = Uri.tryParse(baseUrl);
      if (base != null) uri = base.resolveUri(uri);
    }
    if (uri.scheme != 'https' && uri.scheme != 'http') return null;
    if (uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
    return uri;
  } catch (_) {
    return null;
  }
}

class _LocalArticleComment {
  const _LocalArticleComment({required this.text, required this.createdAt, this.authorName = ''});
  final String text;
  final DateTime createdAt;
  final String authorName;

  Map<String, dynamic> toMap() => <String, dynamic>{
        'text': text,
        'createdAt': createdAt.toIso8601String(),
        'authorName': authorName,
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
