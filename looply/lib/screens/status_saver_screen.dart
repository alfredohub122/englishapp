import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/media_library_service.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';

class StatusSaverScreen extends StatefulWidget {
  const StatusSaverScreen({super.key});
  @override
  State<StatusSaverScreen> createState() => _StatusSaverScreenState();
}

class _StatusSaverScreenState extends State<StatusSaverScreen> {
  bool _busy = false;
  final List<PlatformFile> _saved = [];

  Future<void> _chooseAndSave() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final files = await FilePicker.pickFiles(type: FileType.media);
      if (files.isEmpty) return;
      var count = 0;
      for (final file in files) {
        final path = file.path;
        if (path == null || path.isEmpty) continue;
        final extension = (file.extension ?? '').toLowerCase();
        final video = const {'mp4', 'mkv', 'mov', 'webm', '3gp', 'avi'}.contains(extension);
        final mime = video ? 'video/${extension == 'mkv' ? 'x-matroska' : extension}' : 'image/${extension == 'jpg' ? 'jpeg' : extension.isEmpty ? 'jpeg' : extension}';
        await MediaLibraryService.savePath(path, name: file.name, mimeType: mime);
        _saved.removeWhere((item) => item.path == path);
        _saved.insert(0, file);
        count++;
      }
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(count == 1 ? '1 ficheiro guardado.' : '$count ficheiros guardados.')));
      }
    } on PlatformException catch (error) {
      _show(error.message ?? 'Não foi possível guardar os ficheiros.');
    } catch (error) {
      _show('Erro ao guardar: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _show(String value) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value))); }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      GestureDetector(
        onTap: _chooseAndSave,
        child: Container(
          padding: const EdgeInsets.all(21),
          decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(19)),
          child: Column(
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(color: const Color(0xFFE3F4EC), borderRadius: BorderRadius.circular(16)),
                child: const Center(child: AppSvgIcon('downloads', color: Color(0xFF21966F), size: 31)),
              ),
              const SizedBox(height: 12),
              Text('Guardar imagens e vídeos', style: TextStyle(color: mainText(context), fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(
                'Seleciona os estados ou outros ficheiros multimédia do telemóvel. Serão copiados para a pasta BrowseIt/Status Saver.',
                textAlign: TextAlign.center,
                style: TextStyle(color: mutedText(context), fontSize: 12, height: 1.35),
              ),
              const SizedBox(height: 15),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                decoration: BoxDecoration(color: mainText(context), borderRadius: BorderRadius.circular(24)),
                child: Text(_busy ? 'A guardar…' : 'Selecionar ficheiros', style: TextStyle(color: pageBg(context), fontSize: 13, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 22),
      Text('Guardados nesta sessão', style: TextStyle(color: mainText(context), fontSize: 16, fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
    ];

    if (_saved.isEmpty) {
      children.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: 22),
        child: Text('Os ficheiros guardados aparecerão aqui.', style: TextStyle(color: mutedText(context), fontSize: 12.5)),
      ));
    } else {
      for (final file in _saved) {
        final extension = (file.extension ?? '').toLowerCase();
        final isVideo = const {'mp4', 'mkv', 'mov', 'webm', '3gp', 'avi'}.contains(extension);
        children.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Row(
              children: [
                AppSvgIcon(isVideo ? 'video' : 'photo', color: const Color(0xFF2F9B77), size: 24),
                const SizedBox(width: 12),
                Expanded(child: Text(file.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(context), fontSize: 13))),
                const AppSvgIcon('check', color: Color(0xFF2F9B77), size: 19),
              ],
            ),
          ),
        );
      }
    }

    return Scaffold(
      backgroundColor: pageBg(context),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              child: Row(
                children: [
                  GestureDetector(onTap: () => Navigator.of(context).maybePop(), child: AppSvgIcon('back', color: mainText(context), size: 25)),
                  const SizedBox(width: 13),
                  Expanded(child: Text('Status Saver', style: TextStyle(color: mainText(context), fontSize: 27, fontWeight: FontWeight.w700))),
                  const AppSvgIcon('photo', color: Color(0xFF37A37A), size: 25),
                ],
              ),
            ),
            Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(18, 0, 18, 25), children: children)),
          ],
        ),
      ),
    );
  }

}
