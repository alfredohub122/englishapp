import 'package:flutter/material.dart';
import '../services/news_service.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/m3_switch.dart';
import '../widgets/looply_loader.dart';

class NewsComposeScreen extends StatefulWidget {
  const NewsComposeScreen({super.key});
  @override
  State<NewsComposeScreen> createState() => _NewsComposeScreenState();
}

class _NewsComposeScreenState extends State<NewsComposeScreen> {
  final _title = TextEditingController();
  final _summary = TextEditingController();
  final _content = TextEditingController();
  final _image = TextEditingController();
  bool _publishing = false;
  bool _showImage = false;

  @override
  void dispose() {
    _title.dispose(); _summary.dispose(); _content.dispose(); _image.dispose();
    super.dispose();
  }

  Future<void> _publish() async {
    final title = _title.text.trim();
    final content = _content.text.trim();
    if (title.length < 6 || content.length < 30) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Adiciona um título e pelo menos 30 caracteres no artigo.')));
      return;
    }
    setState(() => _publishing = true);
    try {
      final article = await NewsService.publishLocalArticle(
        title: title,
        summary: _summary.text.trim(),
        content: content,
        imageUrl: _showImage ? _image.text.trim() : null,
      );
      if (!mounted) return;
      Navigator.of(context).pop(article);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Não foi possível guardar o artigo.')));
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: pageBg(context),
    appBar: AppBar(
      backgroundColor: pageBg(context), surfaceTintColor: Colors.transparent, elevation: 0,
      leading: IconButton(onPressed: () => Navigator.of(context).maybePop(), icon: AppSvgIcon('back', color: mainText(context))),
      title: Text('Novo artigo', style: TextStyle(color: mainText(context), fontSize: 20, fontWeight: FontWeight.w700)),
      actions: [TextButton(onPressed: _publishing ? null : _publish, child: Text('Publicar', style: TextStyle(color: accentColor(context), fontWeight: FontWeight.w700))), const SizedBox(width: 8)],
    ),
    body: ListView(padding: const EdgeInsets.fromLTRB(18, 14, 18, 30), children: [
      TextField(controller: _title, maxLength: 120, textCapitalization: TextCapitalization.sentences, style: TextStyle(color: mainText(context), fontSize: 20, fontWeight: FontWeight.w700), decoration: const InputDecoration(labelText: 'Título', hintText: 'Título do artigo', border: InputBorder.none)),
      Divider(color: lineColor(context)),
      TextField(controller: _summary, maxLength: 220, minLines: 2, maxLines: 3, textCapitalization: TextCapitalization.sentences, style: TextStyle(color: mainText(context), fontSize: 14), decoration: const InputDecoration(labelText: 'Descrição curta', hintText: 'Resume a notícia em poucas linhas', border: InputBorder.none)),
      Divider(color: lineColor(context)),
      TextField(controller: _content, minLines: 9, maxLines: null, textCapitalization: TextCapitalization.sentences, style: TextStyle(color: mainText(context), fontSize: 15, height: 1.5), decoration: const InputDecoration(labelText: 'Artigo', hintText: 'Escreve o artigo…', alignLabelWithHint: true, border: InputBorder.none)),
      const SizedBox(height: 8),
      Material(color: settingsCardColor(context), borderRadius: BorderRadius.circular(18), child: Column(children: [
        SwitchListTile.adaptive(value: _showImage, onChanged: (value) => setState(() => _showImage = value), title: Text('Adicionar imagem por URL', style: TextStyle(color: mainText(context), fontSize: 13, fontWeight: FontWeight.w600)), activeColor: accentColor(context)),
        if (_showImage) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 14), child: TextField(controller: _image, keyboardType: TextInputType.url, style: TextStyle(color: mainText(context), fontSize: 13), decoration: const InputDecoration(hintText: 'https://…/imagem.jpg', prefixIcon: Icon(Icons.link_rounded)))),
      ])),
      const SizedBox(height: 14),
      Text('Este artigo será guardado localmente neste dispositivo. Para publicação pública é necessário ligar um serviço de publicação.', style: TextStyle(color: mutedText(context), fontSize: 11.5, height: 1.45)),
      const SizedBox(height: 18),
      SizedBox(height: 50, child: FilledButton(onPressed: _publishing ? null : _publish, child: _publishing ? const BrowseItLoader(size: 20, strokeWidth: 2) : const Text('Guardar artigo'))),
    ]),
  );
}
