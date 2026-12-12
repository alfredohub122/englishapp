import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../services/news_service.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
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
  final ImagePicker _picker = ImagePicker();
  String? _imagePath;
  bool _publishing = false;
  bool _pickingImage = false;

  @override
  void dispose() {
    _title.dispose();
    _summary.dispose();
    _content.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    if (_pickingImage) return;
    setState(() => _pickingImage = true);
    try {
      final selected = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 92,
        maxWidth: 2400,
        maxHeight: 2400,
      );
      if (selected == null || !mounted) return;

      final support = await getApplicationSupportDirectory();
      final directory = Directory('${support.path}/browseit_news_images');
      if (!await directory.exists()) await directory.create(recursive: true);
      final extension = _safeExtension(selected.name);
      final destination = File('${directory.path}/news_${DateTime.now().microsecondsSinceEpoch}.$extension');
      await File(selected.path).copy(destination.path);
      if (!mounted) return;
      setState(() => _imagePath = destination.path);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Não foi possível selecionar a imagem: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _pickingImage = false);
    }
  }

  String _safeExtension(String name) {
    final extension = name.contains('.') ? name.split('.').last.toLowerCase() : 'jpg';
    return RegExp(r'^[a-z0-9]{2,5}$').hasMatch(extension) ? extension : 'jpg';
  }

  Future<void> _publish() async {
    final title = _title.text.trim();
    final content = _content.text.trim();
    if (title.length < 6 || content.length < 30) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Adiciona um título e pelo menos 30 caracteres no artigo.')),
      );
      return;
    }
    setState(() => _publishing = true);
    try {
      final article = await NewsService.publishLocalArticle(
        title: title,
        summary: _summary.text.trim(),
        content: content,
        imageUrl: _imagePath == null ? null : Uri.file(_imagePath!).toString(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(article);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível guardar o artigo.')),
        );
      }
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  Widget _fieldLabel(String label) => Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Text(label, style: TextStyle(color: mutedText(context), fontSize: 12, fontWeight: FontWeight.w600)),
      );

  InputDecoration _decoration(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: mutedText(context).withOpacity(.78), fontSize: 14),
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        isDense: true,
        contentPadding: EdgeInsets.zero,
        counterText: '',
      );

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = mainText(context);
    final muted = mutedText(context);
    final publishBackground = dark ? Colors.white : const Color(0xFF202124);
    final publishForeground = dark ? const Color(0xFF171717) : Colors.white;

    return Scaffold(
      backgroundColor: pageBg(context),
      appBar: AppBar(
        backgroundColor: pageBg(context),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.of(context).maybePop(),
          child: Center(child: AppSvgIcon('back', color: text, size: 24)),
        ),
        title: Text('Novo artigo', style: TextStyle(color: text, fontSize: 20, fontWeight: FontWeight.w700)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 13, top: 8, bottom: 8),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _publishing ? null : _publish,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(horizontal: 19),
                decoration: BoxDecoration(
                  color: publishBackground.withOpacity(_publishing ? .65 : 1),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: _publishing
                    ? SizedBox(width: 19, height: 19, child: BrowseItLoader(size: 19, strokeWidth: 2, color: publishForeground))
                    : Text('Publicar', style: TextStyle(color: publishForeground, fontSize: 13, fontWeight: FontWeight.w700)),
              ),
            ),
          ),
        ],
      ),
      body: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: ColoredBox(
          color: softColor(context),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 30),
            children: [
              _fieldLabel('Título'),
              TextField(
                controller: _title,
                maxLength: 120,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(color: text, fontSize: 21, fontWeight: FontWeight.w700, height: 1.25),
                decoration: _decoration('Escreve o título da publicação'),
              ),
              Divider(color: lineColor(context).withOpacity(.65), height: 25),
              _fieldLabel('Descrição'),
              TextField(
                controller: _summary,
                maxLength: 220,
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(color: text, fontSize: 15, height: 1.45),
                decoration: _decoration('Resume a notícia em poucas linhas'),
              ),
              Divider(color: lineColor(context).withOpacity(.65), height: 25),
              _fieldLabel('Publicação'),
              TextField(
                controller: _content,
                minLines: 9,
                maxLines: null,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(color: text, fontSize: 15.5, height: 1.55),
                decoration: _decoration('Escreve a publicação…'),
              ),
              const SizedBox(height: 20),
              if (_imagePath != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: Image.file(
                    File(_imagePath!),
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              Row(children: [
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _pickingImage ? null : _pickImage,
                    child: Container(
                      height: 48,
                      decoration: BoxDecoration(color: pillColor(context), borderRadius: BorderRadius.circular(13)),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        if (_pickingImage)
                          const BrowseItLoader(size: 19, strokeWidth: 2)
                        else
                          AppSvgIcon('image', size: 21, color: text),
                        const SizedBox(width: 9),
                        Text(_imagePath == null ? 'Adicionar imagem' : 'Alterar imagem', style: TextStyle(color: text, fontSize: 13, fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  ),
                ),
                if (_imagePath != null) ...[
                  const SizedBox(width: 9),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _imagePath = null),
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(color: pillColor(context), borderRadius: BorderRadius.circular(13)),
                      alignment: Alignment.center,
                      child: AppSvgIcon('trash', size: 21, color: muted),
                    ),
                  ),
                ],
              ]),
              const SizedBox(height: 16),
              Text(
                'Esta publicação será guardada localmente neste dispositivo. Para publicação pública é necessário ligar um serviço de publicação.',
                style: TextStyle(color: muted, fontSize: 11.5, height: 1.45),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
