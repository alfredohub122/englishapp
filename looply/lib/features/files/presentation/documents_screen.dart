import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/app_snackbar.dart';
import '../../media/services/media_library_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/localization/app_localization.dart';
import '../../../shared/widgets/app_icon.dart';
import '../../../shared/widgets/app_loader.dart';
import '../../../shared/widgets/library_search_field.dart';

import 'package:flutter/material.dart' as flutter_material show SnackBar;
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
  final FocusNode _searchFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _searchController.addListener(_onSearchChanged);
    // Carrega automaticamente todos os documentos do telemóvel assim que a
    // tela abre, sem exigir nenhum toque do utilizador — tal como a
    // biblioteca de Música/Vídeos/Galeria já faz.
    _loadDocuments(refresh: true);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    if (!mounted) return;
    setState(() => _query = _searchController.text);
  }

  void _onScroll() {
    if (!_scrollController.hasClients || !_hasMoreDocuments || _loading || _loadingMore) return;
    if (_scrollController.position.extentAfter < 650) _loadDocuments();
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
      setState(() { _error = error.message ?? appText('documents_query_failed', context); _loading = false; _loadingMore = false; });
    } catch (error) {
      if (!mounted) return;
      setState(() { _error = appText('documents_query_error', context).replaceAll('{error}', error.toString()); _loading = false; _loadingMore = false; });
    }
  }

  /// Ação secundária, para ficheiros fora do âmbito da consulta automática
  /// (por exemplo dentro de uma pasta isolada por Storage Access Framework).
  /// A lista principal já é povoada sozinha por `_loadDocuments`.
  Future<void> _pickDocuments() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'txt', 'rtf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'csv', 'md', 'odt', 'ods', 'odp', 'html', 'htm', 'xhtml'],
      );
      if (files.isEmpty || !mounted) return;
      for (final file in files.reversed) {
        _selectedFiles.removeWhere((item) => item.path == file.path && item.name == file.name);
        _selectedFiles.insert(0, file);
      }
      setState(() {});
    } on PlatformException catch (error) {
      _message(error.message ?? appText('documents_select_failed', context));
    } catch (error) {
      _message(appText('documents_select_error', context).replaceAll('{error}', error.toString()));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openHtmlDocument(String uri) async {
    final opened = await const MethodChannel('looply/native_ui').invokeMethod<bool>(
      'openLocalHtmlDocument',
      <String, Object?>{'uri': uri},
    );
    if (opened != true) {
      throw PlatformException(code: 'html_open_failed', message: appText('document_open_failed', context));
    }
  }

  Future<void> _openDocument(DocumentLibraryEntry entry) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final extension = entry.name.split('.').last.toLowerCase();
      if (extension == 'html' || extension == 'htm' || extension == 'xhtml' ||
          entry.mimeType == 'text/html' || entry.mimeType == 'application/xhtml+xml') {
        await _openHtmlDocument(entry.uri);
        return;
      }
      await MediaLibraryService.openDocument(entry);
    } on PlatformException catch (error) {
      _message(error.message ?? appText('document_open_failed', context));
    } catch (error) {
      _message(appText('document_open_error', context).replaceAll('{error}', error.toString()));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _mimeFor(PlatformFile file) {
    final ext = file.extension?.toLowerCase() ?? '';
    return switch (ext) {
      'pdf' => 'application/pdf',
      'txt' || 'md' => 'text/plain',
      'html' || 'htm' => 'text/html',
      'xhtml' => 'application/xhtml+xml',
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

  int _selectedFileSize(PlatformFile file) {
    // file_picker 13.x / platform interface 4.5.0 não expõe `bytes`
    // quando o seletor é chamado sem withData. O caminho temporário é a
    // fonte compatível e evita carregar ficheiros inteiros apenas para
    // apresentar o tamanho na lista.
    final path = file.path;
    if (path == null || path.isEmpty) return 0;

    try {
      return File(path).lengthSync();
    } on FileSystemException {
      return 0;
    } catch (_) {
      return 0;
    }
  }

  Future<void> _openSelected(PlatformFile file) async {
    final path = file.path;
    if (_busy || path == null || path.isEmpty) {
      _message(appText('documents_path_unavailable', context));
      return;
    }
    setState(() => _busy = true);
    try {
      final extension = file.extension?.toLowerCase() ?? '';
      if (extension == 'html' || extension == 'htm' || extension == 'xhtml') {
        await _openHtmlDocument(Uri.file(path).toString());
      } else {
        await MediaLibraryService.openPath(path, name: file.name, mimeType: _mimeFor(file));
      }
    } on PlatformException catch (error) {
      _message(error.message ?? appText('document_open_failed', context));
    } catch (error) {
      _message(appText('document_open_error', context).replaceAll('{error}', error.toString()));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String value) {
    if (mounted) showBrowseItSnackbar(context, flutter_material.SnackBar(content: Text(value)));
  }

  String _sizeLabel(int bytes) {
    if (bytes <= 0) return appText('file_size_unavailable', context);
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  /// Extensão real extraída do nome, usada como chave de ícone/cor por tipo
  /// de documento (PDF, Word, Excel, PowerPoint, texto, genérico).
  String _extensionOf(String name, String mime) {
    final dot = name.lastIndexOf('.');
    if (dot != -1 && dot < name.length - 1) return name.substring(dot + 1).toLowerCase();
    if (mime.contains('pdf')) return 'pdf';
    if (mime.contains('wordprocessingml') || mime.contains('msword')) return 'docx';
    if (mime.contains('spreadsheetml') || mime.contains('ms-excel')) return 'xlsx';
    if (mime.contains('presentationml') || mime.contains('ms-powerpoint')) return 'pptx';
    if (mime.contains('csv')) return 'csv';
    if (mime.contains('text/plain')) return 'txt';
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    final normalized = _query.trim().toLowerCase();
    final docs = _documents.where((entry) => normalized.isEmpty || entry.name.toLowerCase().contains(normalized)).toList(growable: false);
    final picked = _selectedFiles.where((entry) => normalized.isEmpty || entry.name.toLowerCase().contains(normalized)).toList(growable: false);
    final isEmpty = !_loading && docs.isEmpty && picked.isEmpty;

    return Scaffold(
      backgroundColor: pageBg(context),
      body: SafeArea(
        child: Column(children: [
          // Mesmo cabeçalho usado em Música/Vídeos/Galeria: título, lupa e
          // a pílula com duas ações (adicionar por seletor / fechar).
          Padding(
            padding: const EdgeInsets.fromLTRB(17, 13, 17, 9),
            child: Row(children: [
              Expanded(child: Text(appText('documents', context), style: TextStyle(color: text, fontSize: 27, fontWeight: FontWeight.w700, letterSpacing: -.5))),
              GestureDetector(
                onTap: () {
                  setState(() { _searchVisible = !_searchVisible; if (!_searchVisible) _searchController.clear(); });
                  if (_searchVisible) FocusScope.of(context).requestFocus(_searchFocus);
                },
                child: Padding(padding: const EdgeInsets.all(8), child: AppSvgIcon(_searchVisible ? 'close' : 'search', color: text, size: 23)),
              ),
              Container(
                decoration: BoxDecoration(border: Border.all(color: lineColor(context).withOpacity(.65)), borderRadius: BorderRadius.circular(24)),
                child: Row(children: [
                  GestureDetector(
                    onTap: _busy ? null : _pickDocuments,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                      child: _busy ? const BrowseItLoader(size: 22, strokeWidth: 2) : AppSvgIcon('folder', color: text, size: 22),
                    ),
                  ),
                  Container(width: 1, height: 25, color: lineColor(context).withOpacity(.65)),
                  GestureDetector(onTap: () => Navigator.of(context).maybePop(), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8), child: AppSvgIcon('close', color: text, size: 22))),
                ]),
              ),
            ]),
          ),
          if (_searchVisible) Padding(
            padding: const EdgeInsets.fromLTRB(17, 8, 17, 10),
            child: LibrarySearchField(
              controller: _searchController,
              focusNode: _searchFocus,
              hintText: appText('search_documents', context),
              height: 40,
              onBack: () {
                _searchController.clear();
                FocusScope.of(context).unfocus();
                setState(() => _searchVisible = false);
              },
            ),
          ),
          if (!_nativeLibraryAvailable)
            Padding(
              padding: const EdgeInsets.fromLTRB(17, 0, 17, 10),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(12), border: Border.all(color: lineColor(context).withOpacity(.35))),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  AppSvgIcon('info', color: muted, size: 19),
                  const SizedBox(width: 9),
                  Expanded(child: Text(appText('documents_first_use_hint', context), style: TextStyle(color: muted, fontSize: 11.5, height: 1.4))),
                ]),
              ),
            ),
          Expanded(
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              child: ColoredBox(
                color: softColor(context),
                child: RefreshIndicator.adaptive(
                  onRefresh: () => _loadDocuments(refresh: true),
                  child: _loading
                      ? const Center(child: BrowseItLoader(size: 27))
                      : _error != null
                          ? _DocumentsEmptyState(
                              icon: 'document-text',
                              title: appText('documents_load_failed', context),
                              subtitle: _error!,
                              action: appText('retry', context),
                              onAction: () => _loadDocuments(refresh: true),
                            )
                          : isEmpty
                              ? _DocumentsEmptyState(
                                  icon: 'folder-open',
                                  title: normalized.isEmpty ? appText('no_documents_yet', context) : appText('no_results', context),
                                  subtitle: normalized.isEmpty
                                      ? appText('documents_on_phone_appear', context)
                                      : appText('try_another_search', context),
                                  action: appText('reload', context),
                                  onAction: () => _loadDocuments(refresh: true),
                                )
                              : ListView.separated(
                                  controller: _scrollController,
                                  physics: const AlwaysScrollableScrollPhysics(),
                                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 26),
                                  itemCount: docs.length + picked.length + (picked.isNotEmpty ? 1 : 0) + (_loadingMore ? 1 : 0) + (!_hasMoreDocuments && docs.isNotEmpty ? 1 : 0),
                                  separatorBuilder: (_, __) => Divider(height: 1, indent: 66, color: lineColor(context).withOpacity(.35)),
                                  itemBuilder: (context, index) {
                                    if (index < docs.length) {
                                      final entry = docs[index];
                                      return _DocumentRow(
                                        name: entry.name,
                                        subtitle: _sizeLabel(entry.size),
                                        extension: _extensionOf(entry.name, entry.mimeType),
                                        onTap: _busy ? null : () => _openDocument(entry),
                                      );
                                    }
                                    var remaining = index - docs.length;
                                    if (picked.isNotEmpty) {
                                      if (remaining == 0) {
                                        return Padding(
                                          padding: const EdgeInsets.fromLTRB(1, 14, 1, 7),
                                          child: Text(appText('selected_recently', context), style: TextStyle(color: text, fontSize: 15, fontWeight: FontWeight.w800)),
                                        );
                                      }
                                      remaining -= 1;
                                      if (remaining < picked.length) {
                                        final file = picked[remaining];
                                        return _DocumentRow(
                                          name: file.name,
                                          subtitle: _sizeLabel(_selectedFileSize(file)),
                                          extension: _extensionOf(file.name, _mimeFor(file)),
                                          onTap: _busy ? null : () => _openSelected(file),
                                        );
                                      }
                                      remaining -= picked.length;
                                    }
                                    if (_loadingMore && remaining == 0) {
                                      return const Padding(padding: EdgeInsets.all(18), child: Center(child: BrowseItLoader(size: 32, strokeWidth: 3)));
                                    }
                                    if (_loadingMore) remaining -= 1;
                                    if (!_hasMoreDocuments && docs.isNotEmpty && remaining == 0) {
                                      return Padding(padding: const EdgeInsets.only(top: 14, bottom: 4), child: Center(child: Text(appText('end_of_list', context), style: TextStyle(color: muted, fontSize: 11))));
                                    }
                                    return const SizedBox.shrink();
                                  },
                                ),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _DocumentsEmptyState extends StatelessWidget {
  const _DocumentsEmptyState({required this.icon, required this.title, required this.subtitle, required this.action, required this.onAction});
  final String icon, title, subtitle, action;
  final VoidCallback onAction;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AppSvgIcon(icon, size: 48, color: mutedText(context)),
            const SizedBox(height: 15),
            Text(title, style: TextStyle(color: mainText(context), fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(subtitle, textAlign: TextAlign.center, style: TextStyle(color: mutedText(context), fontSize: 12.5)),
            const SizedBox(height: 14),
            GestureDetector(onTap: onAction, child: Text(action, style: TextStyle(color: accentColor(context), fontWeight: FontWeight.w600))),
          ]),
        ),
      );
}

/// Linha de documento no mesmo formato visual de `_MediaRow` (thumbnail
/// arredondada + nome + subtítulo + chevron), mas com um ícone e uma cor
/// próprios por tipo de ficheiro (PDF, Word, Excel, PowerPoint, texto...)
/// em vez de um único ícone genérico para todos os documentos.
class _DocumentRow extends StatelessWidget {
  const _DocumentRow({required this.name, required this.subtitle, required this.extension, required this.onTap});
  final String name;
  final String subtitle;
  final String extension;
  final VoidCallback? onTap;

  _DocumentTypeStyle get _style => _documentTypeStyles[extension] ?? _documentTypeStyles['']!;

  @override
  Widget build(BuildContext context) {
    final style = _style;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: Container(
              width: 50,
              height: 50,
              color: style.color.withOpacity(.16),
              alignment: Alignment.center,
              child: AppSvgIcon(style.icon, color: style.color, size: 24),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(context), fontSize: 14.5, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mutedText(context), fontSize: 12)),
            ]),
          ),
          AppSvgIcon('chevron-right', color: mutedText(context), size: 18),
        ]),
      ),
    );
  }
}

class _DocumentTypeStyle {
  const _DocumentTypeStyle(this.icon, this.color);
  final String icon;
  final Color color;
}

/// Mapa de extensão → (ícone vetorial, cor). As entradas 'doc'/'docx',
/// 'xls'/'xlsx' e 'ppt'/'pptx' usam os nomes de ícone baixados pelo
/// the SVG icon bundle refreshed by the project build tools.
const Map<String, _DocumentTypeStyle> _documentTypeStyles = <String, _DocumentTypeStyle>{
  'pdf': _DocumentTypeStyle('file-pdf', Color(0xFFC0463D)),
  'doc': _DocumentTypeStyle('file-word', Color(0xFF3A66B0)),
  'docx': _DocumentTypeStyle('file-word', Color(0xFF3A66B0)),
  'odt': _DocumentTypeStyle('file-word', Color(0xFF3A66B0)),
  'xls': _DocumentTypeStyle('file-excel', Color(0xFF3B8752)),
  'xlsx': _DocumentTypeStyle('file-excel', Color(0xFF3B8752)),
  'csv': _DocumentTypeStyle('file-excel', Color(0xFF3B8752)),
  'ods': _DocumentTypeStyle('file-excel', Color(0xFF3B8752)),
  'ppt': _DocumentTypeStyle('file-powerpoint', Color(0xFFBD6A34)),
  'pptx': _DocumentTypeStyle('file-powerpoint', Color(0xFFBD6A34)),
  'odp': _DocumentTypeStyle('file-powerpoint', Color(0xFFBD6A34)),
  'txt': _DocumentTypeStyle('file-text', Color(0xFF6B6F76)),
  'md': _DocumentTypeStyle('file-text', Color(0xFF6B6F76)),
  'rtf': _DocumentTypeStyle('file-text', Color(0xFF6B6F76)),
  '': _DocumentTypeStyle('document-text', Color(0xFF6B6F76)),
};
