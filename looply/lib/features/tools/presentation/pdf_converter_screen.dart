import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cross_file/cross_file.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as image_lib;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import 'package:xml/xml.dart';

import '../../../core/localization/app_localization.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_icon.dart';
import '../../../shared/widgets/app_snackbar.dart';

class PdfConverterScreen extends StatefulWidget {
  const PdfConverterScreen({super.key});

  @override
  State<PdfConverterScreen> createState() => _PdfConverterScreenState();
}

class _PdfConverterScreenState extends State<PdfConverterScreen> {
  static const _supportedExtensions = <String>[
    'jpg', 'jpeg', 'png', 'webp', 'bmp', 'gif', 'tif', 'tiff',
    'txt', 'md', 'csv', 'rtf', 'html', 'htm', 'docx', 'odt', 'xlsx', 'ods', 'pptx', 'bdoc', 'bsheet',
  ];

  List<PlatformFile> _files = <PlatformFile>[];
  bool _converting = false;
  double _progress = 0;

  Future<void> _pickFiles() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: _supportedExtensions,
        allowMultiple: true,
        withData: true,
      );
      if (result == null || !mounted) return;
      setState(() => _files = result.files);
    } catch (error) {
      if (!mounted) return;
      showBrowseItSnackbar(
        context,
        SnackBar(content: Text('${appText('file_open_failed', context)} $error')),
      );
    }
  }

  Future<Uint8List> _bytesFor(PlatformFile file) async {
    final data = file.bytes;
    if (data != null) return data;
    final path = file.path;
    if (path == null) throw const FileSystemException('Ficheiro sem dados.');
    return File(path).readAsBytes();
  }

  Future<void> _convert() async {
    if (_files.isEmpty || _converting) return;
    setState(() {
      _converting = true;
      _progress = 0;
    });

    try {
      final output = pw.Document(compress: true);
      for (var index = 0; index < _files.length; index++) {
        final file = _files[index];
        final bytes = await _bytesFor(file);
        final extension = (file.extension ?? '').toLowerCase();

        if (_isImage(extension)) {
          _addImagePage(output, file.name, bytes);
        } else {
          final text = _extractText(file.name, extension, bytes);
          if (text.trim().isEmpty) {
            throw FormatException('Não foi possível extrair texto de ${file.name}.');
          }
          _addTextPages(output, file.name, text);
        }
        if (mounted) setState(() => _progress = (index + 1) / _files.length);
      }

      final pdfBytes = await output.save();
      final root = await getApplicationDocumentsDirectory();
      final folder = Directory('${root.path}/BrowseIt/Converted');
      if (!await folder.exists()) await folder.create(recursive: true);
      final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
      final outFile = File('${folder.path}/BrowseIt-$timestamp.pdf');
      await outFile.writeAsBytes(pdfBytes, flush: true);

      if (!mounted) return;
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(outFile.path, mimeType: 'application/pdf')],
          title: appText('pdf_converter', context),
        ),
      );
      if (mounted) {
        showBrowseItSnackbar(
          context,
          SnackBar(content: Text(appText('pdf_ready_to_share', context))),
        );
      }
    } catch (error) {
      if (mounted) {
        showBrowseItSnackbar(
          context,
          SnackBar(content: Text('${appText('pdf_conversion_failed', context)} $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _converting = false);
    }
  }

  bool _isImage(String extension) => const <String>{
        'jpg', 'jpeg', 'png', 'webp', 'bmp', 'gif', 'tif', 'tiff',
      }.contains(extension);

  void _addImagePage(pw.Document pdf, String name, Uint8List bytes) {
    final decoded = image_lib.decodeImage(bytes);
    if (decoded == null) throw FormatException('Imagem inválida: $name');
    final scaled = decoded.width > 1800
        ? image_lib.copyResize(decoded, width: 1800)
        : decoded;
    final png = Uint8List.fromList(image_lib.encodePng(scaled));
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Text(name, style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
            pw.SizedBox(height: 12),
            pw.Expanded(
              child: pw.Center(
                child: pw.Image(pw.MemoryImage(png), fit: pw.BoxFit.contain),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _addTextPages(pw.Document pdf, String name, String text) {
    final normalized = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final paragraphs = normalized
        .split(RegExp(r'\n\s*\n'))
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList(growable: false);

    pdf.addPage(
      pw.MultiPage(
        maxPages: 500,
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(42, 42, 42, 46),
        header: (context) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(bottom: 16),
          child: pw.Text(
            name,
            style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
          ),
        ),
        footer: (context) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(top: 14),
          child: pw.Text(
            '${context.pageNumber}',
            style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
          ),
        ),
        build: (context) => <pw.Widget>[
          pw.Text(
            name,
            style: pw.TextStyle(fontSize: 19, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 18),
          for (final paragraph in paragraphs)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 9),
              child: pw.Text(
                paragraph,
                style: const pw.TextStyle(fontSize: 10.5),
              ),
            ),
        ],
      ),
    );
  }

  String _extractText(String name, String extension, Uint8List bytes) {
    String decodeText() => utf8.decode(bytes, allowMalformed: true);
    switch (extension) {
      case 'docx':
        return _extractOfficeXml(bytes, 'word/document.xml', 'w:p');
      case 'odt':
        return _extractOfficeXml(bytes, 'content.xml', 'text:p');
      case 'xlsx':
        return _extractXlsx(bytes);
      case 'ods':
        return _extractOds(bytes);
      case 'pptx':
        return _extractPptx(bytes);
      case 'rtf':
        return _stripRtf(decodeText());
      case 'html':
      case 'htm':
        return _stripHtml(decodeText());
      case 'bdoc':
        return _extractBrowseItDocument(decodeText());
      case 'bsheet':
        return _extractBrowseItSheet(decodeText());
      case 'csv':
        return decodeText().split(RegExp(r'\r?\n')).map((line) => line.replaceAll(',', '  |  ')).join('\n');
      case 'txt':
      case 'md':
        return decodeText();
      default:
        throw FormatException('Formato não suportado: $extension ($name)');
    }
  }

  String _extractOfficeXml(
    Uint8List bytes,
    String archivePath,
    String paragraphTag,
  ) {
    final archive = ZipDecoder().decodeBytes(bytes);
    final entry = archive.findFile(archivePath);
    if (entry == null) throw const FormatException('Documento Office inválido.');
    final data = entry.content;
    if (data is! List<int>) throw const FormatException('Conteúdo Office inválido.');
    final document = XmlDocument.parse(utf8.decode(data, allowMalformed: true));
    final paragraphs = document.findAllElements(paragraphTag)
        .map((paragraph) => paragraph.innerText.trim())
        .where((line) => line.isNotEmpty)
        .toList(growable: false);
    return paragraphs.join('\n\n');
  }

  String _extractXlsx(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    final sharedFile = archive.findFile('xl/sharedStrings.xml');
    final sharedStrings = <String>[];
    if (sharedFile != null && sharedFile.content is List<int>) {
      final xml = XmlDocument.parse(utf8.decode(sharedFile.content as List<int>, allowMalformed: true));
      sharedStrings.addAll(xml.findAllElements('si').map((item) => item.innerText));
    }
    final sheetFiles = archive.files
        .where((file) => file.isFile && RegExp(r'^xl/worksheets/sheet\d+\.xml$').hasMatch(file.name))
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    if (sheetFiles.isEmpty) throw const FormatException('Folha XLSX inválida.');
    final output = <String>[];
    for (final file in sheetFiles) {
      final xml = XmlDocument.parse(utf8.decode(file.content as List<int>, allowMalformed: true));
      for (final row in xml.findAllElements('row')) {
        final values = <String>[];
        for (final cell in row.findAllElements('c')) {
          final valueNodes = cell.findElements('v').toList(growable: false);
          final raw = valueNodes.isEmpty ? cell.innerText : valueNodes.first.innerText;
          if (cell.getAttribute('t') == 's') {
            final index = int.tryParse(raw) ?? -1;
            values.add(index >= 0 && index < sharedStrings.length ? sharedStrings[index] : '');
          } else {
            values.add(raw);
          }
        }
        if (values.any((value) => value.isNotEmpty)) output.add(values.join('  |  '));
      }
      output.add('');
    }
    return output.join('\n');
  }

  String _extractOds(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    final content = archive.findFile('content.xml');
    if (content == null || content.content is! List<int>) {
      throw const FormatException('Folha ODS inválida.');
    }
    final xml = XmlDocument.parse(utf8.decode(content.content as List<int>, allowMalformed: true));
    final output = <String>[];
    for (final row in xml.findAllElements('table:table-row')) {
      final values = row.findElements('table:table-cell').map((cell) => cell.innerText.trim()).toList();
      if (values.any((value) => value.isNotEmpty)) output.add(values.join('  |  '));
    }
    return output.join('\n');
  }

  String _extractPptx(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    final slides = archive.files
        .where((file) => file.isFile && RegExp(r'^ppt/slides/slide\d+\.xml$').hasMatch(file.name))
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    if (slides.isEmpty) throw const FormatException('Apresentação PPTX inválida.');
    return slides.map((slide) {
      final xml = XmlDocument.parse(utf8.decode(slide.content as List<int>, allowMalformed: true));
      return xml.findAllElements('a:t').map((node) => node.innerText).join(' ');
    }).join('\n\n');
  }

  String _stripRtf(String value) {
    return value
        .replaceAll(RegExp(r"\\'[0-9a-fA-F]{2}"), '')
        .replaceAll(RegExp(r'\\[a-zA-Z]+-?\d* ?'), ' ')
        .replaceAll(RegExp(r'[{}]'), '')
        .replaceAll(RegExp(r'\\[\\{}]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  String _stripHtml(String value) {
    return value
        .replaceAll(RegExp(r'<(script|style)[^>]*>[\s\S]*?</\1>', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'<br\s*/?>|</p>|</div>|</h[1-6]>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .trim();
  }

  String _extractBrowseItDocument(String raw) {
    final payload = jsonDecode(raw);
    if (payload is! Map) return _stripHtml(raw);
    final pages = payload['pagesHtml'];
    if (pages is! List) return _stripHtml(raw);
    return pages.map((page) => _stripHtml(page.toString())).join('\n\n');
  }

  String _extractBrowseItSheet(String raw) {
    final payload = jsonDecode(raw);
    if (payload is! Map) return raw;
    final workbook = payload['workbook'];
    if (workbook is Map && workbook['sheets'] is Map) {
      final output = <String>[];
      final sheets = workbook['sheets'] as Map;
      for (final sheetEntry in sheets.entries) {
        final sheet = sheetEntry.value;
        if (sheet is! Map) continue;
        output.add(sheet['name']?.toString() ?? 'Folha');
        final cells = sheet['cells'];
        if (cells is Map) {
          for (final cell in cells.entries) {
            final value = cell.value;
            final text = value is Map
                ? (value['value'] ?? value['input'] ?? value['formula'] ?? '').toString()
                : value?.toString() ?? '';
            if (text.isNotEmpty) output.add('${cell.key}: $text');
          }
        }
        output.add('');
      }
      return output.join('\n');
    }
    final cells = payload['cells'];
    if (cells is Map) {
      return cells.entries.map((entry) => '${entry.key}: ${entry.value}').join('\n');
    }
    return JsonEncoder.withIndent('  ').convert(payload);
  }

  void _removeFile(int index) => setState(() => _files.removeAt(index));

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    final background = pageBg(context);

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          tooltip: appText('back', context),
          onPressed: () => Navigator.of(context).maybePop(),
          icon: AppSvgIcon('back', color: text, size: 23),
        ),
        title: Text(
          appText('pdf_converter', context),
          style: TextStyle(color: text, fontSize: 20, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 30),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: settingsCardColor(context),
                borderRadius: BorderRadius.circular(28),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.picture_as_pdf_outlined, color: text, size: 30),
                  const SizedBox(height: 10),
                  Text(
                    appText('pdf_converter_description', context),
                    style: TextStyle(color: muted, fontSize: 13, height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _converting ? null : _pickFiles,
                      icon: const Icon(Icons.add_rounded),
                      label: Text(appText('select_files', context)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            if (_files.isNotEmpty) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      appText('selected_files', context),
                      style: TextStyle(color: text, fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                  ),
                  TextButton(
                    onPressed: _converting ? null : () => setState(() => _files.clear()),
                    child: Text(appText('clear', context)),
                  ),
                ],
              ),
              Container(
                decoration: BoxDecoration(
                  color: settingsCardColor(context),
                  borderRadius: BorderRadius.circular(24),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (var index = 0; index < _files.length; index++) ...[
                      if (index > 0) Divider(height: 1, thickness: 1, color: lineColor(context)),
                      ListTile(
                        leading: Icon(
                          _isImage(_files[index].extension?.toLowerCase() ?? '')
                              ? Icons.image_outlined
                              : Icons.description_outlined,
                          color: muted,
                        ),
                        title: Text(
                          _files[index].name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: text, fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${(_files[index].size / 1024).toStringAsFixed(0)} KB',
                          style: TextStyle(color: muted, fontSize: 11),
                        ),
                        trailing: IconButton(
                          tooltip: appText('remove', context),
                          onPressed: _converting ? null : () => _removeFile(index),
                          icon: Icon(Icons.close_rounded, color: muted, size: 19),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (_converting) ...[
                const SizedBox(height: 18),
                LinearProgressIndicator(value: _progress),
                const SizedBox(height: 8),
                Text(
                  '${(_progress * 100).round()}%',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 12),
                ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _converting ? null : _convert,
                  icon: _converting
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.picture_as_pdf_rounded),
                  label: Text(appText('convert_to_pdf', context)),
                ),
              ),
            ] else
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 34),
                child: Column(
                  children: [
                    Icon(Icons.description_outlined, color: muted.withOpacity(.7), size: 42),
                    const SizedBox(height: 12),
                    Text(
                      appText('no_files_selected', context),
                      style: TextStyle(color: muted, fontSize: 13),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
