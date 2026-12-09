import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/media_library_service.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';

class DocumentsScreen extends StatefulWidget {
  const DocumentsScreen({super.key});
  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  bool _busy = false;
  final List<PlatformFile> _recent = [];

  Future<void> _pick() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'txt', 'rtf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'csv', 'md'],
      );
      if (files.isEmpty) return;
      final selected = files.where((file) => file.path?.isNotEmpty == true).toList(growable: false);
      if (selected.isEmpty) {
        _message('O Android não devolveu um caminho acessível para estes documentos. Seleciona-os novamente.');
        return;
      }
      for (final file in selected.reversed) {
        _recent.removeWhere((item) => item.path == file.path);
        _recent.insert(0, file);
      }
      if (mounted) setState(() {});
    } on PlatformException catch (error) {
      _message(error.message ?? 'Não foi possível abrir os documentos.');
    } catch (error) {
      _message('Erro ao selecionar documentos: $error');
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
      _ => 'application/octet-stream',
    };
  }

  Future<void> _open(PlatformFile file) async {
    final path = file.path;
    if (_busy || path == null || path.isEmpty) return;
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
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: pageBg(context),
    body: SafeArea(child: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(18, 16, 18, 18), child: Row(children: [GestureDetector(onTap: () => Navigator.of(context).maybePop(), child: AppSvgIcon('back', color: mainText(context), size: 25)), const SizedBox(width: 13), Expanded(child: Text('Documentos', style: TextStyle(color: mainText(context), fontSize: 27, fontWeight: FontWeight.w700))), const AppSvgIcon('document-text', size: 25)])),
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(18, 0, 18, 25), children: [
        GestureDetector(onTap: _pick, child: Container(padding: const EdgeInsets.all(22), decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(19)), child: Column(children: [const AppSvgIcon('document-text', size: 46, color: Color(0xFFE0AD19)), const SizedBox(height: 12), Text('Documentos do telemóvel', style: TextStyle(color: mainText(context), fontSize: 17, fontWeight: FontWeight.w700)), const SizedBox(height: 5), Text('Seleciona vários ficheiros de uma vez; depois toca num documento para o abrir.', textAlign: TextAlign.center, style: TextStyle(color: mutedText(context), fontSize: 12)), const SizedBox(height: 14), Container(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9), decoration: BoxDecoration(color: mainText(context), borderRadius: BorderRadius.circular(22)), child: Text(_busy ? 'A processar…' : 'Selecionar documentos', style: TextStyle(color: pageBg(context), fontSize: 13, fontWeight: FontWeight.w600)))]))),
        const SizedBox(height: 23),
        Text('Formatos suportados', style: TextStyle(color: mainText(context), fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: const ['PDF', 'DOCX', 'XLSX', 'PPTX', 'TXT', 'RTF', 'CSV'].map((v) => _FormatChip(label: v)).toList()),
        if (_recent.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text('Documentos selecionados', style: TextStyle(color: mainText(context), fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          for (final file in _recent)
            InkWell(
              onTap: _busy ? null : () => _open(file),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
                child: Row(children: [
                  const AppSvgIcon('document-text', color: Color(0xFFE0AD19), size: 24),
                  const SizedBox(width: 12),
                  Expanded(child: Text(file.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(context), fontSize: 13))),
                  AppSvgIcon('chevron-right', color: mutedText(context), size: 18),
                ]),
              ),
            )
        ],
      ])),
    ])),
  );
}

class _FormatChip extends StatelessWidget {
  const _FormatChip({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(10)), child: Text(label, style: TextStyle(color: mutedText(context), fontSize: 11, fontWeight: FontWeight.w600)));
}
