import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../services/news_service.dart';
import '../cloud_sync.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/looply_loader.dart';
import '../widgets/looply_dialog.dart';
import '../widgets/browseit_snackbar.dart';

class NewsComposeScreen extends StatefulWidget {
  const NewsComposeScreen({super.key, this.initialArticle});
  final NewsArticle? initialArticle;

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
  String _postType = 'post';
  String _contentFormat = 'plain';
  String _category = 'Geral';
  final TextEditingController _tagsController = TextEditingController();
  final List<TextEditingController> _pollControllers = <TextEditingController>[
    TextEditingController(), TextEditingController(), TextEditingController(),
    TextEditingController(), TextEditingController(),
  ];
  int _pollOptionCount = 2;
  int _correctOption = 0;
  bool _pollEnabled = false;
  bool _quizMode = false;
  List<String> _audienceIds = <String>[];
  bool _audienceChanged = false;

  @override
  void initState() {
    super.initState();
    final article = widget.initialArticle;
    if (article == null) return;
    final raw = article.content
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</p>\s*<p[^>]*>', caseSensitive: false), '\n\n')
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&amp;', '&').replaceAll('&lt;', '<').replaceAll('&gt;', '>').replaceAll('&quot;', '"').replaceAll('&#39;', '\'');
    _content.text = raw.trim();
    _postType = article.postType;
    _contentFormat = article.contentFormat;
    _category = article.category ?? 'Geral';
    _tagsController.text = article.tags.map((tag) => tag.startsWith('#') ? tag : '#$tag').join(' ');
    _visibility = article.communityVisibility == 'public' ? 'Pública' : 'Só eu';
    final poll = article.poll;
    if (poll != null) {
      _pollEnabled = true;
      _quizMode = poll['mode'] == 'quiz';
      final options = poll['options'];
      if (options is List) {
        _pollOptionCount = options.length.clamp(2, 5).toInt();
        for (var i = 0; i < _pollOptionCount; i++) {
          _pollControllers[i].text = options[i].toString();
        }
      }
      _correctOption = (poll['correctIndex'] as num?)?.toInt() ?? 0;
    }
  }

  @override
  void dispose() {
    _content.dispose();
    _tagsController.dispose();
    for (final controller in _pollControllers) { controller.dispose(); }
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
      final existing = widget.initialArticle;
      final article = existing == null ? await NewsService.publishCommunityPost(
        title: _makeTitle(content),
        summary: _makeSummary(normalized),
        content: content,
        visibility: _visibility == 'Pública' ? 'public' : 'private',
        postType: _postType,
        contentFormat: _pollEnabled ? 'poll' : (_imagePath != null ? 'photo' : _contentFormat),
        category: _category,
        tags: _extractTags(),
        poll: _pollEnabled ? <String, dynamic>{
          'mode': _quizMode ? 'quiz' : 'vote',
          'question': _makeTitle(content),
          'options': _pollControllers.take(_pollOptionCount).map((c) => c.text.trim()).toList(),
          'correctIndex': _quizMode ? _correctOption : null,
        } : null,
        audience: _visibility == 'Pessoas selecionadas' ? _audienceIds : const <String>[],
        imagePath: _imagePath,
      ) : await NewsService.updateCommunityPost(
        article: existing, title: _makeTitle(content), summary: _makeSummary(normalized),
        content: content, visibility: _visibility == 'Pública' ? 'public' : 'private',
        postType: _postType, contentFormat: _pollEnabled ? 'poll' : (_imagePath != null ? 'photo' : _contentFormat),
        category: _category, tags: _extractTags(),
        poll: _pollEnabled ? <String, dynamic>{'mode': _quizMode ? 'quiz' : 'vote', 'question': _makeTitle(content), 'options': _pollControllers.take(_pollOptionCount).map((c) => c.text.trim()).toList(), 'correctIndex': _quizMode ? _correctOption : null} : null,
        audience: _audienceChanged ? _audienceIds : null, imagePath: _imagePath,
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

  List<String> _extractTags() {
    final source = '${_content.text} ${_tagsController.text}';
    final matches = RegExp(r'(?<![A-Za-z0-9_])#([A-Za-z0-9_]{2,40})').allMatches(source);
    return matches.map((m) => '#${m.group(1)}').toSet().take(12).toList(growable: false);
  }

  Future<void> _showPostOptions() async {
    const choices = <String, String>{
      'type:post': 'Publicação', 'type:article': 'Artigo', 'type:question': 'Pergunta',
      'type:poll': 'Enquete', 'type:photo': 'Fotografia', 'type:link': 'Ligação',
      'category:Geral': 'Geral', 'category:Tecnologia': 'Tecnologia', 'category:Negócios': 'Negócios',
      'category:Ciência': 'Ciência', 'category:Educação': 'Educação', 'category:Entretenimento': 'Entretenimento',
      'category:Desporto': 'Desporto', 'category:Política': 'Política', 'category:Sociedade': 'Sociedade',
      'category:Saúde': 'Saúde', 'category:Fotografia': 'Fotografia', 'category:Opinião': 'Opinião',
    };
    final selected = await showModalBottomSheet<String>(
      context: context, backgroundColor: Colors.transparent, isScrollControlled: true, useSafeArea: true,
      builder: (sheetContext) => BrowseItModalSheet(child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Align(alignment: Alignment.centerLeft, child: Text('Tipo e categoria', style: TextStyle(color: mainText(sheetContext), fontSize: 17, fontWeight: FontWeight.w700))),
          const SizedBox(height: 8),
          Flexible(child: ListView(shrinkWrap: true, children: [
            for (final entry in choices.entries)
              ListTile(
                dense: true,
                leading: AppSvgIcon(entry.key.startsWith('type:') ? 'document-text' : 'tag', size: 20, color: mainText(sheetContext)),
                title: Text(entry.value, style: TextStyle(color: mainText(sheetContext), fontWeight: FontWeight.w600)),
                subtitle: Text(entry.key.startsWith('type:') ? 'Tipo de publicação' : 'Categoria', style: TextStyle(color: mutedText(sheetContext), fontSize: 11)),
                onTap: () => Navigator.pop(sheetContext, entry.key),
              ),
          ])),
        ]),
      )),
    );
    if (!mounted || selected == null) return;
    setState(() {
      if (selected.startsWith('category:')) {
        _category = selected.substring(9);
      } else {
        final value = selected.substring(5);
        _postType = value;
        _contentFormat = switch (value) {
          'question' => 'question', 'poll' => 'poll', 'photo' => 'photo', 'link' => 'link', 'article' => 'markdown', _ => 'plain',
        };
        if (value == 'poll') _pollEnabled = true;
      }
    });
    if (_contentFormat == 'poll') await _showPollEditor();
  }

  Future<void> _showPollEditor() async {
    await showModalBottomSheet<void>(
      context: context, backgroundColor: Colors.transparent, isScrollControlled: true, useSafeArea: true,
      builder: (sheetContext) => StatefulBuilder(builder: (sheetContext, sheetSetState) => BrowseItModalSheet(
        child: Padding(
          padding: EdgeInsets.fromLTRB(18, 16, 18, MediaQuery.viewInsetsOf(sheetContext).bottom + 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Enquete', style: TextStyle(color: mainText(sheetContext), fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: Text('Votação normal', style: TextStyle(color: mainText(sheetContext), fontSize: 13))),
              Switch(value: _quizMode, onChanged: (v) => sheetSetState(() => _quizMode = v)),
              Text('Quiz', style: TextStyle(color: mainText(sheetContext), fontSize: 13, fontWeight: FontWeight.w600)),
            ]),
            for (var i = 0; i < _pollOptionCount; i++)
              Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(children: [
                Expanded(child: TextField(controller: _pollControllers[i], decoration: InputDecoration(hintText: 'Opção ${i+1}', filled: true, fillColor: pillColor(sheetContext), border: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none), contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13)))),
                if (_quizMode) Radio<int>(value: i, groupValue: _correctOption, onChanged: (v) => sheetSetState(() => _correctOption = v ?? 0)),
              ])),
            Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: _pollOptionCount >= 5 ? null : () => sheetSetState(() => _pollOptionCount++), icon: const Icon(Icons.add), label: const Text('Adicionar opção (máx. 5)'))),
            SizedBox(width: double.infinity, child: FilledButton(onPressed: () {
              final valid = _pollControllers.take(_pollOptionCount).where((c) => c.text.trim().isNotEmpty).length;
              if (valid < 2) { showBrowseItSnackbar(context, const SnackBar(content: Text('Adiciona pelo menos duas opções.'))); return; }
              setState(() => _pollEnabled = true);
              Navigator.pop(sheetContext);
            }, child: const Text('Guardar enquete'))),
          ]),
        ),
      )),
    );
  }

  Future<void> _pickAudience() async {
    final query = TextEditingController();
    var results = <Map<String, dynamic>>[];
    final selected = <String>{..._audienceIds};
    await showModalBottomSheet<void>(
      context: context, backgroundColor: Colors.transparent, isScrollControlled: true, useSafeArea: true,
      builder: (sheetContext) => StatefulBuilder(builder: (sheetContext, sheetSetState) => BrowseItModalSheet(
        child: Padding(padding: EdgeInsets.fromLTRB(16, 14, 16, MediaQuery.viewInsetsOf(sheetContext).bottom + 18), child: Column(mainAxisSize: MainAxisSize.min, children: [
          Align(alignment: Alignment.centerLeft, child: Text('Escolher pessoas', style: TextStyle(color: mainText(sheetContext), fontSize: 18, fontWeight: FontWeight.w800))),
          const SizedBox(height: 10),
          TextField(controller: query, onSubmitted: (value) async { final found = await BrowseItCloudSync.searchCommunity(value, type: 'users'); sheetSetState(() => results = found); }, decoration: InputDecoration(hintText: 'Pesquisar conta', prefixIcon: const Icon(Icons.search), border: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none), filled: true, fillColor: pillColor(sheetContext))),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () async { final found = await BrowseItCloudSync.searchCommunity(query.text, type: 'users'); sheetSetState(() => results = found); }, child: const Text('Pesquisar'))),
          ConstrainedBox(constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * .42), child: ListView(shrinkWrap: true, children: [
            for (final person in results)
              CheckboxListTile(value: selected.contains(person['id']?.toString()), onChanged: (v) => sheetSetState(() { final id = person['id']?.toString(); if (id == null) return; if (v == true) selected.add(id); else selected.remove(id); }), title: Text(person['display_name']?.toString() ?? person['name']?.toString() ?? 'Conta BrowseIt'), subtitle: Text(person['role']?.toString() ?? 'Conta BrowseIt', maxLines: 1, overflow: TextOverflow.ellipsis)),
          ])),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: () { setState(() { _audienceIds = selected.toList(); _audienceChanged = true; }); Navigator.pop(sheetContext); }, child: Text('Selecionar ${selected.length}'))),
        ])),
      )),
    );
    query.dispose();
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
            _visibilityOption(sheetContext, 'global', 'Pública', 'Visível no feed público.', 'Pública'),
            _visibilityOption(sheetContext, 'lock', 'Só eu', 'Visível apenas para a tua conta.', 'Só eu'),
            _visibilityOption(sheetContext, 'users', 'Pessoas selecionadas', 'Escolhe seguidores ou outra conta BrowseIt.', 'Pessoas selecionadas'),
          ]),
        ),
      ),
    );
    if (selected != null && mounted) {
      if (selected != 'Pessoas selecionadas') {
        _audienceChanged = true;
        _audienceIds.clear();
      }
      if (selected == 'Pessoas selecionadas') {
        await _pickAudience();
        if (_audienceIds.isEmpty) return;
      }
      setState(() => _visibility = selected);
    }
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
    final postButtonColor = dark ? Colors.white : const Color(0xFF252525);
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
        title: Text(widget.initialArticle == null ? 'Criar publicação' : 'Editar publicação', style: TextStyle(color: text, fontSize: 20, fontWeight: FontWeight.w700)),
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
                    : Text(widget.initialArticle == null ? 'Postar' : 'Guardar', style: TextStyle(color: canPublish ? (dark ? Colors.black : Colors.white) : (dark ? Colors.black.withOpacity(.55) : Colors.white.withOpacity(.65)), fontSize: 15, fontWeight: FontWeight.w600)),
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
                  onTap: _showPostOptions,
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
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    ActionChip(label: Text(_postType == 'article' ? 'Artigo' : _contentFormat == 'question' ? 'Pergunta' : _pollEnabled ? 'Enquete' : 'Publicação'), onPressed: _showPostOptions),
                    ActionChip(label: Text(_category), onPressed: _showPostOptions),
                    ActionChip(label: Text(_visibility), onPressed: _showVisibilityOptions),
                    ActionChip(label: Text(_pollEnabled ? 'Editar enquete' : 'Adicionar enquete'), onPressed: _showPollEditor),
                  ]),
                  const SizedBox(height: 10),
                  TextField(controller: _tagsController, decoration: InputDecoration(hintText: 'Hashtags: #tecnologia #BrowseIt', prefixIcon: const Icon(Icons.tag), filled: true, fillColor: pillColor(context), border: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none), contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12)), style: TextStyle(color: text, fontSize: 13)),
                  if (_pollEnabled) ...[
                    const SizedBox(height: 14),
                    Container(padding: const EdgeInsets.all(13), decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(18)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [Expanded(child: Text(_quizMode ? 'Quiz — resposta correta marcada' : 'Enquete de votação', style: TextStyle(color: text, fontWeight: FontWeight.w700))), IconButton(onPressed: () => setState(() => _pollEnabled = false), icon: const Icon(Icons.close, size: 18))]),
                      for (var i = 0; i < _pollOptionCount; i++) Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text('${i+1}. ${_pollControllers[i].text.isEmpty ? 'Opção ${i+1}' : _pollControllers[i].text}', style: TextStyle(color: muted, fontSize: 13))),
                    ])),
                  ],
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
                  Text('A publicação será sincronizada com a comunidade BrowseIt.', style: TextStyle(color: muted.withOpacity(.8), fontSize: 11.5, height: 1.4)),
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
                  _editorTool('check-box', 'Adicionar enquete', _showPollEditor),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
