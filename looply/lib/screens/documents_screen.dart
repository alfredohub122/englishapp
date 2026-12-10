import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/media_library_service.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/looply_loader.dart';
import '../widgets/library_search_field.dart';

class DocumentsScreen extends StatefulWidget {
  const DocumentsScreen({super.key});
  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  final List<DocumentLibraryEntry> _documents = <DocumentLibraryEntry>[];
  final List<PlatformFile> _selectedFiles = <PlatformFile>[];
  bool _loading = true;
  bool _busy = false;
  bool _nativeLibraryAvailable = true;
  String? _error;
  String _query = '';
  final ScrollController _scrollController = ScrollController();
  int _documentOffset = 0;
  bool _hasMoreDocuments = true;
  bool _loadingMore = false;
  bool _searchVisible = false;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _searchController.addListener(_onSearchChanged);
    _loadDocuments(refresh: true);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    if (!mounted) return;
    setState(() => _query = _searchController.text);
  }

  void _onScroll() {
    if (!_scrollController.hasClients || !_hasMoreDocuments || _loading || _loadingMore) return;
    if (_scrollController.position.extentAfter < 420) _loadDocuments();
  }

  Future<void> _loadDocuments({bool refresh = false}) async {
    if (_loadingMore || (_loading && !refresh)) return;
    if (refresh) {
      _documentOffset = 0;
      _hasMoreDocuments = true;
      if (mounted) setState(() { _loading = true; _error = null; });
    } else {
      if (!_hasMoreDocuments) return;
      if (mounted) setState(() => _loadingMore = true);
    }
    try {
      final result = await MediaLibraryService.queryDocuments(offset: _documentOffset, limit: 80);
      if (!mounted) return;
      setState(() {
        if (refresh) _documents.clear();
        final existing = _documents.map((entry) => entry.uri).toSet();
        _documents.addAll(result.where((entry) => existing.add(entry.uri)));
        _documentOffset += result.length;
        _hasMoreDocuments = result.length == 80;
        _nativeLibraryAvailable = true;
        _loading = false;
        _loadingMore = false;
      });
    } on MissingPluginException {
      if (!mounted) return;
      setState(() { _nativeLibraryAvailable = false; _loading = false; _loadingMore = false; });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() { _error = error.message ?? 'Não foi possível consultar os documentos.'; _loading = false; _loadingMore = false; });
    } catch (error) {
      if (!mounted) return;
      setState(() { _error = 'Erro ao consultar documentos: $error'; _loading = false; _loadingMore = false; });
    }
  }

  Future<void> _pickDocuments() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowMultiple: true,
        withData: false,
        allowedExtensions: const ['pdf', 'txt', 'rtf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'csv', 'md', 'odt', 'ods', 'odp'],
      );
      if (result == null || !mounted) return;
      for (final file in result.files.reversed) {
        _selectedFiles.removeWhere((item) => item.path == file.path && item.name == file.name);
        _selectedFiles.insert(0, file);
      }
      setState(() {});
    } on PlatformException catch (error) {
      _message(error.message ?? 'Não foi possível abrir o seletor de documentos.');
    } catch (error) {
      _message('Erro ao selecionar documentos: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openDocument(DocumentLibraryEntry entry) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await MediaLibraryService.openDocument(entry);
    } on PlatformException catch (error) {
      _message(error.message ?? 'Não foi possível abrir este documento.');
    } catch (error) {
      _message('Erro ao abrir documento: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _mimeFor(PlatformFile file) {
    final ext = file.extension?.toLowerCase() ?? '';
    return switch (ext) {
      'pdf' => 'application/pdf',
      'txt' || 'md' => 'text/plain',
      'csv' => 'text/csv',
      'rtf' => 'application/rtf',
      'doc' => 'application/msword',
      'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'xls' => 'application/vnd.ms-excel',
      'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'ppt' => 'application/vnd.ms-powerpoint',
      'pptx' => 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      'odt' => 'application/vnd.oasis.opendocument.text',
      'ods' => 'application/vnd.oasis.opendocument.spreadsheet',
      'odp' => 'application/vnd.oasis.opendocument.presentation',
      _ => 'application/octet-stream',
    };
  }

  Future<void> _openSelected(PlatformFile file) async {
    final path = file.path;
    if (_busy || path == null || path.isEmpty) {
      _message('O Android não devolveu um caminho local para este ficheiro.');
      return;
    }
    setState(() => _busy = true);
    try {
      await MediaLibraryService.openPath(path, name: file.name, mimeType: _mimeFor(file));
    } on PlatformException catch (error) {
      _message(error.message ?? 'Não foi possível abrir este documento.');
    } catch (error) {
      _message('Erro ao abrir documento: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String value) {
    if (mounted) ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(value)));
  }

  String _sizeLabel(int bytes) {
    if (bytes <= 0) return 'Tamanho indisponível';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String _documentIcon(String mime) {
    if (mime.contains('pdf')) return 'file-pdf';
    if (mime.contains('sheet') || mime.contains('excel') || mime.contains('csv')) return 'file-text';
    if (mime.contains('presentation') || mime.contains('powerpoint')) return 'file-text';
    return 'document-text';
  }

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    final normalized = _query.trim().toLowerCase();
    final docs = _documents.where((entry) => normalized.isEmpty || entry.name.toLowerCase().contains(normalized)).toList(growable: false);
    final picked = _selectedFiles.where((entry) => normalized.isEmpty || entry.name.toLowerCase().contains(normalized)).toList(growable: false);
    return Scaffold(
      backgroundColor: pageBg(context),
      body: SafeArea(child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(17, 14, 14, 13),
          child: Row(children: [
            IconButton(onPressed: () => Navigator.of(context).maybePop(), icon: AppSvgIcon('back', color: text, size: 23)),
            const SizedBox(width: 3),
            Expanded(child: _searchVisible
                ? LibrarySearchField(controller: _searchController, hintText: 'Pesquisar documentos', height: 40, onBack: () { _searchController.clear(); setState(() => _searchVisible = false); FocusScope.of(context).unfocus(); })
                : Text('Documentos', style: TextStyle(color: text, fontSize: 25, fontWeight: FontWeight.w800))),
            if (!_searchVisible) IconButton(tooltip: 'Pesquisar', onPressed: () => setState(() => _searchVisible = true), icon: AppSvgIcon('search', color: text, size: 22)),
            IconButton(tooltip: 'Atualizar', onPressed: () => _loadDocuments(refresh: true), icon: AppSvgIcon('refresh', color: muted, size: 22)),
            IconButton(tooltip: 'Selecionar documentos', onPressed: _pickDocuments, icon: AppSvgIcon('folder', color: text, size: 22)),
          ]),
        ),
        if (!_nativeLibraryAvailable)
          Padding(padding: const EdgeInsets.fromLTRB(18, 0, 18, 12), child: Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(12), border: Border.all(color: lineColor(context).withOpacity(.35))), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [AppSvgIcon('info', color: muted, size: 19), const SizedBox(width: 9), Expanded(child: Text('Na primeira utilização, escolhe a pasta do armazenamento interno. O BrowseIt lista os documentos dessa pasta e das subpastas autorizadas.', style: TextStyle(color: muted, fontSize: 11.5, height: 1.4)))]))),
        Expanded(child: RefreshIndicator.adaptive(onRefresh: () => _loadDocuments(refresh: true), child: ListView(controller: _scrollController, padding: const EdgeInsets.fromLTRB(18, 4, 18, 26), children: [
          if (_loading) const Padding(padding: EdgeInsets.symmetric(vertical: 42), child: Center(child: BrowseItLoader(size: 27))),
          if (_error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 18), child: Text(_error!, style: TextStyle(color: muted, fontSize: 12))),
          if (_nativeLibraryAvailable && !_loading && docs.isEmpty && normalized.isEmpty)
            Padding(padding: const EdgeInsets.symmetric(vertical: 26), child: Column(children: [AppSvgIcon('folder-open', color: muted, size: 34), const SizedBox(height: 10), Text('Nenhum documento encontrado', style: TextStyle(color: text, fontSize: 15, fontWeight: FontWeight.w700)), const SizedBox(height: 5), Text('Os documentos disponíveis no telemóvel aparecerão aqui.', textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 12))])),
          if (docs.isNotEmpty) ...[
            Text('No telemóvel', style: TextStyle(color: text, fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            for (final entry in docs) _DocumentTile(name: entry.name, subtitle: _sizeLabel(entry.size), icon: _documentIcon(entry.mimeType), onTap: _busy ? null : () => _openDocument(entry)),
          ],
          if (picked.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text('Selecionados recentemente', style: TextStyle(color: text, fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            for (final file in picked) _DocumentTile(name: file.name, subtitle: _sizeLabel(file.size), icon: _documentIcon(_mimeFor(file)), onTap: _busy ? null : () => _openSelected(file)),
          ],
          if (!_loading && docs.isEmpty && picked.isEmpty && normalized.isNotEmpty)
            Padding(padding: const EdgeInsets.symmetric(vertical: 25), child: Center(child: Text('Nenhum resultado para “$_query”.', style: TextStyle(color: muted, fontSize: 13)))),
          if (_loadingMore) const Padding(padding: EdgeInsets.only(top: 12), child: Center(child: BrowseItLoader(size: 21))),
          if (!_hasMoreDocuments && docs.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 14), child: Center(child: Text('Fim da lista', style: TextStyle(color: muted, fontSize: 11)))),
          if (_busy) const Padding(padding: EdgeInsets.only(top: 12), child: Center(child: BrowseItLoader(size: 21))),
        ]))),
      ])),
    );
  }
}

class _DocumentTile extends StatelessWidget {
  const _DocumentTile({required this.name, required this.subtitle, required this.icon, required this.onTap});
  final String name;
  final String subtitle;
  final String icon;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: settingsCardColor(context),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12), child: Row(children: [
            Container(width: 42, height: 42, decoration: BoxDecoration(color: pillColor(context), borderRadius: BorderRadius.circular(11)), child: Center(child: AppSvgIcon(icon, color: accentColor(context), size: 22))),
            const SizedBox(width: 11),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(context), fontSize: 13, fontWeight: FontWeight.w700)), const SizedBox(height: 3), Text(subtitle, style: TextStyle(color: mutedText(context), fontSize: 11))])),
            AppSvgIcon('chevron-right', color: mutedText(context), size: 18),
          ])),
        ),
      );
}
