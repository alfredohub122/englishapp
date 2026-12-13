import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../services/news_service.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/looply_loader.dart';
import '../widgets/looply_dialog.dart';
import '../widgets/browseit_snackbar.dart';

class NewsComposeScreen extends StatefulWidget {
  const NewsComposeScreen({super.key});

  @override
  State<NewsComposeScreen> createState() => _NewsComposeScreenState();
}

class _NewsComposeScreenState extends State<NewsComposeScreen> {
  final TextEditingController _content = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  String? _imagePath;
  bool _publishing = false;
  bool _pickingImage = false;
  String _visibility = 'Pública';

  @override
  void dispose() {
    _content.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    if (_pickingImage) return;
    setState(() => _pickingImage = true);
    try {
      final selected = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 78,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (selected == null || !mounted) return;
      final support = await getApplicationSupportDirectory();
      final directory = Directory('${support.path}/browseit_news_images');
      if (!await directory.exists()) await directory.create(recursive: true);
      final extension = _safeExtension(selected.name);
      final destination = File(
        '${directory.path}/news_${DateTime.now().microsecondsSinceEpoch}.$extension',
      );
      await File(selected.path).copy(destination.path);
      if (!mounted) return;
      setState(() => _imagePath = destination.path);
    } catch (error) {
      if (mounted) {
        showBrowseItSnackbar(
          context,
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

  String _normalizedContent() => _content.text.replaceAll(RegExp(r'\s+'), ' ').trim();

  String _makeTitle(String content) {
    final firstLine = content.split(RegExp(r'[\n.!?]')).first.trim();
    final source = firstLine.length >= 6 ? firstLine : content;
    return source.length <= 120 ? source : '${source.substring(0, 117).trimRight()}…';
  }

  String _makeSummary(String content) {
    if (content.length <= 220) return content;
    return '${content.substring(0, 217).trimRight()}…';
  }

  bool get _canPublish => _normalizedContent().length >= 30 && !_publishing;

  Future<void> _publish() async {
    final content = _content.text.trim();
    final normalized = _normalizedContent();
    if (normalized.length < 30) {
      showBrowseItSnackbar(
        context,
        const SnackBar(content: Text('Escreve pelo menos 30 caracteres para publicar.')),
      );
      return;
    }
    setState(() => _publishing = true);
    try {
      final article = await NewsService.publishCommunityPost(
        title: _makeTitle(content),
        summary: _makeSummary(normalized),
        content: content,
        visibility: _visibility == 'Privada' ? 'private' : 'public',
        imagePath: _imagePath,
      );
      if (!mounted) return;
      Navigator.of(context).pop(article);
    } catch (error) {
      if (mounted) {
        showBrowseItSnackbar(
          context,
          SnackBar(content: Text(error.toString().replaceFirst('Bad state: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  Future<void> _showVisibilityOptions() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => BrowseItModalSheet(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text('Visibilidade', style: TextStyle(color: mainText(sheetContext), fontSize: 17, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 10),
            _visibilityOption(sheetContext, 'global', 'Pública', 'Visível no feed público da comunidade BrowseIt.', 'Pública'),
            _visibilityOption(sheetContext, 'lock', 'Privada', 'Visível apenas para ti na tua lista de publicações.', 'Privada'),
          ]),
        ),
      ),
    );
    if (selected != null && mounted) setState(() => _visibility = selected);
  }

  Widget _visibilityOption(BuildContext context, String icon, String title, String subtitle, String value) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.of(context).pop(value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(children: [
          AppSvgIcon(icon, size: 22, color: mainText(context)),
          const SizedBox(width: 13),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(color: mainText(context), fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 3),
            Text(subtitle, style: TextStyle(color: mutedText(context), fontSize: 11.5)),
          ])),
          if (_visibility == value) AppSvgIcon('check', size: 19, color: accentColor(context)),
        ]),
      ),
    );
  }

  Future<void> _showFormattingOptions() async {
    final option = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (sheetContext) => BrowseItModalSheet(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 15, 18, 20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Align(alignment: Alignment.centerLeft, child: Text('Formatar publicação', style: TextStyle(color: mainText(sheetContext), fontSize: 17, fontWeight: FontWeight.w700))),
            const SizedBox(height: 10),
            _formatOption(sheetContext, 'format-text', 'Título', 'heading'),
            _formatOption(sheetContext, 'list', 'Lista com marcadores', 'bullet'),
            _formatOption(sheetContext, 'link', 'Adicionar ligação', 'link'),
          ]),
        ),
      ),
    );
    if (!mounted || option == null) return;
    final selection = _content.selection;
    final text = _content.text;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    final selected = start < end ? text.substring(start, end) : '';
    final insertion = switch (option) {
      'heading' => '\n${selected.isEmpty ? 'Título' : selected.toUpperCase()}\n',
      'bullet' => '\n• ${selected.isEmpty ? 'Item da lista' : selected}\n',
      'link' => selected.isEmpty ? 'https://' : '[$selected](https://)',
      _ => '',
    };
    _content.value = TextEditingValue(
      text: text.replaceRange(start, end, insertion),
      selection: TextSelection.collapsed(offset: start + insertion.length),
    );
  }

  Widget _formatOption(BuildContext context, String icon, String label, String value) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(context).pop(value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(children: [AppSvgIcon(icon, size: 21, color: mainText(context)), const SizedBox(width: 13), Text(label, style: TextStyle(color: mainText(context), fontSize: 14, fontWeight: FontWeight.w500))]),
        ),
      );

  Widget _editorTool(String icon, String label, VoidCallback onTap, {bool loading = false}) {
    final color = mainText(context);
    return Tooltip(
      message: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: loading ? null : onTap,
        child: SizedBox(
          width: 52,
          height: 48,
          child: Center(
            child: loading
                ? BrowseItLoader(size: 19, strokeWidth: 2, color: color)
                : AppSvgIcon(icon, size: 25, color: color),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = mainText(context);
    final muted = mutedText(context);
    final postButtonColor = dark ? const Color(0xFF66676A) : const Color(0xFFDADCE0);
    final canPublish = _canPublish;

    return Scaffold(
      backgroundColor: pageBg(context),
      appBar: AppBar(
        backgroundColor: pageBg(context),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leadingWidth: 54,
        leading: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.of(context).maybePop(),
          child: Center(child: AppSvgIcon('close', color: text, size: 25)),
        ),
        titleSpacing: 4,
        title: Text('Criar post', style: TextStyle(color: text, fontSize: 20, fontWeight: FontWeight.w700)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14, top: 7, bottom: 7),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: canPublish ? _publish : null,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                constraints: const BoxConstraints(minWidth: 78),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: postButtonColor, borderRadius: BorderRadius.circular(28)),
                child: _publishing
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                    : Text('Postar', style: TextStyle(color: canPublish ? Colors.black : Colors.black.withOpacity(.75), fontSize: 15, fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        ],
      ),
      body: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: ColoredBox(
          color: pageBg(context),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 19, 18, 10),
              child: Row(children: [
                ClipOval(
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Image.asset('images/avatar.png', fit: BoxFit.cover, errorBuilder: (_, __, ___) => ColoredBox(color: accentColor(context), child: Center(child: AppSvgIcon('profile-bold', size: 25, color: Colors.white, preserveDuotone: true)))),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('BrowseIt', style: TextStyle(color: text, fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 5),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _showVisibilityOptions,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                      decoration: BoxDecoration(color: dark ? const Color(0xFF202124) : const Color(0xFFF0F1F3), borderRadius: BorderRadius.circular(20)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        AppSvgIcon(_visibility == 'Pública' ? 'global' : 'lock', size: 18, color: text),
                        const SizedBox(width: 6),
                        Text(_visibility, style: TextStyle(color: text, fontSize: 13, fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  ),
                ])),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _showVisibilityOptions,
                  child: Container(width: 42, height: 42, alignment: Alignment.center, decoration: BoxDecoration(color: dark ? const Color(0xFF202124) : const Color(0xFFF0F1F3), shape: BoxShape.circle), child: AppSvgIcon('more-vertical', size: 21, color: text)),
                ),
              ]),
            ),
            Expanded(
              child: ListView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(18, 30, 18, 22),
                children: [
                  TextField(
                    controller: _content,
                    minLines: 10,
                    maxLines: null,
                    autofocus: false,
                    keyboardType: TextInputType.multiline,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (_) => setState(() {}),
                    style: TextStyle(color: text, fontSize: 17, height: 1.48, fontWeight: FontWeight.w400),
                    cursorColor: accentColor(context),
                    decoration: InputDecoration(
                      hintText: 'Compartilhe uma foto dos bastidores',
                      hintStyle: TextStyle(color: muted, fontSize: 17, height: 1.48),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                      counterText: '',
                    ),
                  ),
                  if (_imagePath != null) ...[
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(15),
                      child: Image.file(File(_imagePath!), width: double.infinity, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(onPressed: () => setState(() => _imagePath = null), icon: AppSvgIcon('close', size: 17, color: muted), label: Text('Remover imagem', style: TextStyle(color: muted))),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Text('A publicação será guardada localmente neste dispositivo.', style: TextStyle(color: muted.withOpacity(.8), fontSize: 11.5, height: 1.4)),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(border: Border(top: BorderSide(color: lineColor(context).withOpacity(.25)))),
                padding: const EdgeInsets.fromLTRB(18, 5, 18, 4),
                child: Row(children: [
                  _editorTool('list', 'Formatar texto', _showFormattingOptions),
                  _editorTool('photo', 'Adicionar imagem', _pickImage, loading: _pickingImage),
                  _editorTool('check-box', 'Adicionar enquete', () {
                    final current = _content.text;
                    final addition = current.endsWith('\n') ? 'Enquete:\n• Opção 1\n• Opção 2\n' : '\n\nEnquete:\n• Opção 1\n• Opção 2\n';
                    _content.value = TextEditingValue(text: current + addition, selection: TextSelection.collapsed(offset: (current + addition).length));
                    setState(() {});
                  }),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
