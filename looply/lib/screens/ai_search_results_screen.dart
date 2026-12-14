import 'package:flutter/material.dart';

import '../cloud_sync.dart';
import '../shell/browser_navigation.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/looply_loader.dart';

class AiSearchResultsScreen extends StatefulWidget {
  const AiSearchResultsScreen({super.key, required this.query});
  final String query;
  @override
  State<AiSearchResultsScreen> createState() => _AiSearchResultsScreenState();
}

class _AiSearchResultsScreenState extends State<AiSearchResultsScreen> {
  late Future<Map<String, dynamic>> _future = BrowseItCloudSync.searchAi(widget.query);
  int _tab = 0;
  void _retry() => setState(() => _future = BrowseItCloudSync.searchAi(widget.query));

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: pageBg(context),
    body: SafeArea(child: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(12, 8, 16, 12), child: Row(children: [
        GestureDetector(onTap: () => Navigator.of(context).maybePop(), child: SizedBox(width: 42, height: 42, child: Center(child: AppSvgIcon('back', size: 24, color: mainText(context))))),
        const SizedBox(width: 8),
        Expanded(child: Text('BrowseIt IA', style: TextStyle(color: mainText(context), fontSize: 20, fontWeight: FontWeight.w800))),
      ])),
      Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: Container(padding: const EdgeInsets.all(4), decoration: BoxDecoration(color: pillColor(context), borderRadius: BorderRadius.circular(99)), child: Row(children: [
        _tabButton('Resposta', 0), _tabButton('Imagens', 1), _tabButton('Fontes', 2),
      ]))),
      Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12), decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(16)), child: Text(widget.query, style: TextStyle(color: mainText(context), fontSize: 13, fontWeight: FontWeight.w600)))),
      Expanded(child: FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) return const Center(child: BrowseItLoader(size: 30));
          if (snapshot.hasError) return _error(snapshot.error.toString());
          final data = snapshot.data ?? const <String, dynamic>{};
          final sources = (data['sources'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
          final images = (data['images'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
          if (_tab == 1) return _images(images);
          if (_tab == 2) return _sources(sources);
          return _answer(data['answer']?.toString() ?? 'Não foi possível gerar uma resposta com os resultados encontrados.', sources);
        },
      )),
    ])),
  );

  Widget _tabButton(String label, int index) => Expanded(child: GestureDetector(onTap: () => setState(() => _tab = index), child: AnimatedContainer(duration: const Duration(milliseconds: 180), height: 38, alignment: Alignment.center, decoration: BoxDecoration(color: _tab == index ? settingsCardColor(context) : Colors.transparent, borderRadius: BorderRadius.circular(99)), child: Text(label, style: TextStyle(color: _tab == index ? mainText(context) : mutedText(context), fontSize: 11.5, fontWeight: _tab == index ? FontWeight.w800 : FontWeight.w600)))));

  Widget _answer(String answer, List<Map<String, dynamic>> sources) => ListView(padding: const EdgeInsets.fromLTRB(18, 6, 18, 28), children: [
    Text('Resposta', style: TextStyle(color: mainText(context), fontSize: 17, fontWeight: FontWeight.w800)),
    const SizedBox(height: 12),
    Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(18)), child: SelectableText(answer, style: TextStyle(color: mainText(context), fontSize: 13, height: 1.65))),
    const SizedBox(height: 16),
    Text('Fontes consultadas', style: TextStyle(color: mainText(context), fontSize: 14, fontWeight: FontWeight.w800)),
    const SizedBox(height: 8),
    for (final source in sources.take(5)) _sourceTile(source),
  ]);

  Widget _images(List<Map<String, dynamic>> images) {
    if (images.isEmpty) return _empty('Não foram encontradas imagens para esta pesquisa.');
    return GridView.builder(padding: const EdgeInsets.all(14), itemCount: images.length, gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 1.12), itemBuilder: (context, index) {
      final item = images[index];
      final imageUrl = item['imageUrl']?.toString() ?? item['image_url']?.toString() ?? '';
      final target = item['link']?.toString() ?? item['source']?.toString() ?? imageUrl;
      return GestureDetector(onTap: target.isEmpty ? null : () => openOrbitTab(context, target, title: item['title']?.toString() ?? 'Imagem'), child: ClipRRect(borderRadius: BorderRadius.circular(15), child: Stack(fit: StackFit.expand, children: [
        imageUrl.isNotEmpty ? Image.network(imageUrl, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: settingsCardColor(context), child: Center(child: AppSvgIcon('gallery', color: mutedText(context), size: 28)))) : Container(color: settingsCardColor(context)),
        Align(alignment: Alignment.bottomCenter, child: Container(width: double.infinity, padding: const EdgeInsets.all(8), color: Colors.black.withOpacity(.55), child: Text(item['title']?.toString() ?? item['source']?.toString() ?? 'Imagem', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w600)))),
      ])));
    });
  }

  Widget _sources(List<Map<String, dynamic>> sources) {
    if (sources.isEmpty) return _empty('Não foram encontradas fontes.');
    return ListView.separated(padding: const EdgeInsets.all(15), itemCount: sources.length, separatorBuilder: (_, __) => const SizedBox(height: 9), itemBuilder: (context, index) => _sourceTile(sources[index]));
  }

  Widget _sourceTile(Map<String, dynamic> source) {
    final url = source['link']?.toString() ?? source['url']?.toString() ?? '';
    final title = source['title']?.toString() ?? url;
    return GestureDetector(onTap: url.isEmpty ? null : () => openOrbitTab(context, url, title: title), child: Container(padding: const EdgeInsets.all(13), decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(15)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(context), fontSize: 12.5, fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      Text(source['snippet']?.toString() ?? source['description']?.toString() ?? url, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: mutedText(context), fontSize: 11.5, height: 1.4)),
      if (url.isNotEmpty) ...[const SizedBox(height: 7), Text(Uri.tryParse(url)?.host ?? url, style: TextStyle(color: accentColor(context), fontSize: 10.5, fontWeight: FontWeight.w700))],
    ])));
  }

  Widget _error(String message) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [Text('A pesquisa com IA não ficou disponível.', textAlign: TextAlign.center, style: TextStyle(color: mainText(context), fontWeight: FontWeight.w800)), const SizedBox(height: 7), Text(message.replaceFirst('Bad state: ', ''), textAlign: TextAlign.center, style: TextStyle(color: mutedText(context), fontSize: 11.5)), const SizedBox(height: 14), GestureDetector(onTap: _retry, child: Text('Tentar novamente', style: TextStyle(color: accentColor(context), fontWeight: FontWeight.w800)))])));
  Widget _empty(String text) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: mutedText(context), fontSize: 12.5))));
}
