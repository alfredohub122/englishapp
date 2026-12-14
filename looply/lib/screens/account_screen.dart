import 'dart:async';
import 'package:flutter/material.dart';
import '../auth_service.dart';
import '../services/news_service.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/looply_loader.dart';
import 'news_article_screen.dart';
import 'news_compose_screen.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});
  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  late Future<List<Object>> _load = _loadData();
  Future<List<Object>> _loadData() async => Future.wait<Object>([
    NewsService.myAccountProfile(),
    NewsService.myAnalytics(),
    NewsService.fetchMyCommunityPosts(),
  ]);
  void _refresh() => setState(() => _load = _loadData());

  @override
  Widget build(BuildContext context) {
    final user = authController.value;
    final text = mainText(context);
    final muted = mutedText(context);
    return Scaffold(
      backgroundColor: pageBg(context),
      appBar: AppBar(
        backgroundColor: pageBg(context),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text('Conta', style: TextStyle(color: text, fontWeight: FontWeight.w700)),
      ),
      body: FutureBuilder<List<Object>>(
        future: _load,
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: BrowseItLoader(size: 28));
          if (snapshot.hasError) return _ErrorState(message: snapshot.error.toString(), onRetry: _refresh);
          final profile = snapshot.data![0] as Map<String, dynamic>;
          final analytics = snapshot.data![1] as Map<String, dynamic>;
          final posts = (snapshot.data![2] as List<NewsArticle>).where((item) => item.isCommunityPost).toList(growable: false);
          final followers = _number(profile['followers'] ?? profile['follower_count']);
          final following = _number(profile['following'] ?? profile['following_count']);
          final postCount = _number(analytics['posts'] ?? posts.length);
          final views = _number(analytics['views']);
          final likes = _number(analytics['likes']);
          return RefreshIndicator(
            onRefresh: () async => _refresh(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
              children: [
                Row(children: [
                  CircleAvatar(radius: 36, backgroundColor: pillColor(context), foregroundImage: user?.photoUrl != null ? NetworkImage(user!.photoUrl!) : null, child: user?.photoUrl == null ? AppSvgIcon('profile-bold', size: 42, preserveDuotone: true) : null),
                  const SizedBox(width: 14),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(user?.displayName?.trim().isNotEmpty == true ? user!.displayName! : 'Minha conta', style: TextStyle(color: text, fontSize: 21, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(user?.email ?? '', style: TextStyle(color: muted, fontSize: 12.5)),
                  ])),
                ]),
                const SizedBox(height: 20),
                Row(children: [
                  Expanded(child: _Metric(value: _compact(followers), label: 'Seguidores')),
                  const SizedBox(width: 9),
                  Expanded(child: _Metric(value: _compact(following), label: 'A seguir')),
                  const SizedBox(width: 9),
                  Expanded(child: _Metric(value: _compact(postCount), label: 'Publicações')),
                ]),
                const SizedBox(height: 18),
                Row(children: [
                  Expanded(child: _Metric(value: _compact(views), label: 'Visualizações')),
                  const SizedBox(width: 9),
                  Expanded(child: _Metric(value: _compact(likes), label: 'Gostos')),
                ]),
                const SizedBox(height: 24),
                Row(children: [
                  Expanded(child: Text('Publicações recentes', style: TextStyle(color: text, fontSize: 18, fontWeight: FontWeight.w800))),
                  TextButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MyPostsScreen())), child: const Text('Ver todas')),
                ]),
                if (posts.isEmpty)
                  Padding(padding: const EdgeInsets.symmetric(vertical: 25), child: Text('Ainda não publicaste nada.', textAlign: TextAlign.center, style: TextStyle(color: muted)))
                else
                  for (final item in posts.take(5))
                    _PostRow(article: item, onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => NewsArticleScreen(article: item)))),
                const SizedBox(height: 16),
                OutlinedButton.icon(onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AnalyticsScreen())), icon: const Icon(Icons.analytics_outlined), label: const Text('Abrir analytics')),
                const SizedBox(height: 8),
                Text('As métricas representam atividade registada no BrowseIt. Ganhos e pagamentos só serão exibidos quando o programa de recompensas e o método de pagamento estiverem configurados.', style: TextStyle(color: muted, fontSize: 11.5, height: 1.4)),
              ],
            ),
          );
        },
      ),
    );
  }
}

class MyPostsScreen extends StatefulWidget {
  const MyPostsScreen({super.key});
  @override
  State<MyPostsScreen> createState() => _MyPostsScreenState();
}

class _MyPostsScreenState extends State<MyPostsScreen> {
  late Future<List<NewsArticle>> _future = NewsService.fetchMyCommunityPosts();
  bool _deleting = false;
  Future<void> _delete(NewsArticle article) async {
    if (_deleting) return;
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Eliminar publicação?'),
      content: const Text('Esta ação remove a publicação da comunidade.'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')), TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Eliminar'))],
    ));
    if (confirmed != true) return;
    setState(() => _deleting = true);
    try {
      await NewsService.deleteCommunityPost(article);
      if (!mounted) return;
      setState(() => _future = NewsService.fetchMyCommunityPosts());
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally { if (mounted) setState(() => _deleting = false); }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: pageBg(context),
    appBar: AppBar(title: const Text('Minhas publicações')),
    body: FutureBuilder<List<NewsArticle>>(
      future: _future,
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: BrowseItLoader(size: 28));
        final posts = snapshot.data!;
        if (posts.isEmpty) return Center(child: Text('Ainda não tens publicações.', style: TextStyle(color: mutedText(context))));
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: posts.length,
          separatorBuilder: (_, __) => const SizedBox(height: 9),
          itemBuilder: (context, i) => Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(22)),
            child: Row(children: [
              Expanded(child: InkWell(onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => NewsArticleScreen(article: posts[i]))), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(posts[i].title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(context), fontWeight: FontWeight.w700)),
                const SizedBox(height: 5), Text('${posts[i].category ?? 'Geral'} · ${posts[i].likeCount} gostos · ${posts[i].viewCount} visualizações', style: TextStyle(color: mutedText(context), fontSize: 11.5)),
              ]))),
              IconButton(onPressed: _deleting ? null : () async { final changed = await Navigator.of(context).push<NewsArticle>(MaterialPageRoute(builder: (_) => NewsComposeScreen(initialArticle: posts[i]))); if (changed != null && mounted) setState(() => _future = NewsService.fetchMyCommunityPosts()); }, icon: const Icon(Icons.edit_outlined)),
              IconButton(onPressed: _deleting ? null : () => _delete(posts[i]), icon: const Icon(Icons.delete_outline, color: Color(0xFFE25D5D))),
            ]),
          ),
        );
      },
    ),
  );
}

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});
  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  late Future<Map<String, dynamic>> _future = NewsService.myAnalytics();
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: pageBg(context),
    appBar: AppBar(title: const Text('Analytics')),
    body: FutureBuilder<Map<String, dynamic>>(
      future: _future,
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: BrowseItLoader(size: 28));
        if (snapshot.hasError) return Center(child: Text('Não foi possível carregar as métricas.', style: TextStyle(color: mutedText(context))));
        final d = snapshot.data!;
        final daily = d['dailyViews'] is List ? (d['dailyViews'] as List).whereType<num>().map((e)=>e.toDouble()).toList() : <double>[];
        return ListView(padding: const EdgeInsets.all(18), children: [
          Text('Últimos 28 dias', style: TextStyle(color: mutedText(context), fontSize: 13)),
          const SizedBox(height: 12),
          GridView.count(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), crossAxisCount: 2, mainAxisSpacing: 9, crossAxisSpacing: 9, childAspectRatio: 1.8, children: [
            _Metric(value: _compact(_number(d['views'])), label: 'Visualizações'),
            _Metric(value: _compact(_number(d['comments'])), label: 'Comentários'),
            _Metric(value: _compact(_number(d['followersGained'])), label: 'Novos seguidores'),
            _Metric(value: _compact(_number(d['likes'])), label: 'Gostos'),
          ]),
          const SizedBox(height: 24),
          Text('Desempenho diário', style: TextStyle(color: mainText(context), fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          Container(height: 170, padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(22)), child: CustomPaint(painter: _AnalyticsChart(daily, accentColor(context)), child: const SizedBox.expand())),
          const SizedBox(height: 20),
          Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(18)), child: Text('Receitas: ainda não disponíveis. O BrowseIt só deve apresentar valores e pagamentos quando o programa de recompensas, as regras de elegibilidade e um fornecedor de pagamentos estiverem ativos.', style: TextStyle(color: mutedText(context), fontSize: 12, height: 1.45))),
        ]);
      },
    ),
  );
}

class _Metric extends StatelessWidget {
  const _Metric({required this.value, required this.label});
  final String value, label;
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.all(13), decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(18)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(context), fontSize: 20, fontWeight: FontWeight.w800)), const SizedBox(height: 4), Text(label, style: TextStyle(color: mutedText(context), fontSize: 11.5))]));
}

class _PostRow extends StatelessWidget {
  const _PostRow({required this.article, required this.onTap});
  final NewsArticle article; final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ListTile(contentPadding: EdgeInsets.zero, title: Text(article.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(context), fontWeight: FontWeight.w600)), subtitle: Text('${article.likeCount} gostos · ${article.commentCount} comentários', style: TextStyle(color: mutedText(context), fontSize: 11)), trailing: Icon(Icons.chevron_right, color: mutedText(context)), onTap: onTap);
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});
  final String message; final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text('Não foi possível carregar a conta.', style: TextStyle(color: mainText(context))), TextButton(onPressed: onRetry, child: const Text('Tentar novamente'))]));
}

class _AnalyticsChart extends CustomPainter {
  _AnalyticsChart(this.values, this.color);
  final List<double> values; final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()..color=Colors.grey.withOpacity(.22)..strokeWidth=1;
    for(var i=0;i<4;i++){final y=size.height*i/3;canvas.drawLine(Offset(0,y),Offset(size.width,y),grid);}
    if(values.length<2)return;
    final maxValue=values.reduce((a,b)=>a>b?a:b).clamp(1,double.infinity);
    final path=Path();
    for(var i=0;i<values.length;i++){final p=Offset(size.width*i/(values.length-1),size.height-(values[i]/maxValue)*(size.height-8)-4);if(i==0)path.moveTo(p.dx,p.dy);else path.lineTo(p.dx,p.dy);}
    canvas.drawPath(path,Paint()..color=color..strokeWidth=3..style=PaintingStyle.stroke..strokeCap=StrokeCap.round..strokeJoin=StrokeJoin.round);
  }
  @override bool shouldRepaint(covariant _AnalyticsChart old)=>old.values!=values||old.color!=color;
}

int _number(dynamic value) => value is num ? value.toInt() : int.tryParse(value?.toString() ?? '') ?? 0;
String _compact(int value) { if(value>=1000000)return '${(value/1000000).toStringAsFixed(1)}M'; if(value>=1000)return '${(value/1000).toStringAsFixed(1)}K'; return '$value'; }


class AuthorProfileScreen extends StatefulWidget {
  const AuthorProfileScreen({super.key, required this.userId, required this.displayName, this.email});
  final String userId;
  final String displayName;
  final String? email;
  @override
  State<AuthorProfileScreen> createState() => _AuthorProfileScreenState();
}

class _AuthorProfileScreenState extends State<AuthorProfileScreen> {
  late Future<Map<String, dynamic>> _future = NewsService.publicAuthorProfile(widget.userId);
  bool? _following;
  bool _busy = false;

  Future<void> _toggleFollow() async {
    if (_busy) return;
    if (authController.value == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Inicia sessão para seguir este autor.')));
      return;
    }
    setState(() => _busy = true);
    try {
      final following = await NewsService.followAuthor(widget.userId);
      if (mounted) setState(() => _following = following);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString().replaceFirst('Bad state: ', ''))));
    } finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: pageBg(context),
    appBar: AppBar(title: Text(widget.displayName, maxLines: 1, overflow: TextOverflow.ellipsis)),
    body: FutureBuilder<Map<String, dynamic>>(
      future: _future,
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: BrowseItLoader(size: 28));
        if (snapshot.hasError) return Center(child: Text('Não foi possível carregar este perfil.', style: TextStyle(color: mutedText(context))));
        final profile = snapshot.data!['profile'] is Map ? Map<String, dynamic>.from(snapshot.data!['profile'] as Map) : <String, dynamic>{};
        final rawPosts = snapshot.data!['posts'] is List ? snapshot.data!['posts'] as List : const <dynamic>[];
        final posts = rawPosts.whereType<Map>().map((raw) => NewsService.communityArticleFromRaw(Map<String, dynamic>.from(raw))).toList(growable: false);
        final following = _following ?? (profile['isFollowing'] == true);
        return ListView(padding: const EdgeInsets.fromLTRB(18, 12, 18, 26), children: [
          Row(children: [
            CircleAvatar(radius: 36, backgroundColor: pillColor(context), child: AppSvgIcon('profile-bold', size: 42, preserveDuotone: true)),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(profile['displayName']?.toString() ?? widget.displayName, style: TextStyle(color: mainText(context), fontSize: 20, fontWeight: FontWeight.w800)),
              if (widget.email != null) Text(widget.email!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mutedText(context), fontSize: 12)),
            ])),
          ]),
          const SizedBox(height: 15),
          Row(children: [
            Expanded(child: _Metric(value: _compact(_number(profile['followers'])), label: 'Seguidores')),
            const SizedBox(width: 9),
            Expanded(child: _Metric(value: _compact(_number(profile['posts'] ?? posts.length)), label: 'Publicações')),
          ]),
          if (profile['isMine'] != true) ...[
            const SizedBox(height: 12),
            FilledButton(onPressed: _busy ? null : _toggleFollow, child: Text(following ? 'A seguir' : 'Seguir')),
          ],
          const SizedBox(height: 22),
          Text('Publicações', style: TextStyle(color: mainText(context), fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          if (posts.isEmpty) Text('Este autor ainda não publicou.', style: TextStyle(color: mutedText(context)))
          else for (final article in posts) _PostRow(article: article, onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => NewsArticleScreen(article: article)))),
        ]);
      },
    ),
  );
}
