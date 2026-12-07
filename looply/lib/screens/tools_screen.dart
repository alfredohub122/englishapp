import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import 'activity_screen.dart';
import 'downloads_screen.dart';
import 'media_library_screen.dart';
import 'utilities_screen.dart';
import 'documents_screen.dart';
import 'status_saver_screen.dart';

class ToolsScreen extends StatefulWidget {
  const ToolsScreen({super.key});

  @override
  State<ToolsScreen> createState() => _ToolsScreenState();
}

class _ToolsScreenState extends State<ToolsScreen> {
  bool _searchOpen = false;
  String _query = '';

  void _open(Widget screen) {
    Navigator.of(context).push<void>(CupertinoPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final bg = pageBg(context);
    final text = mainText(context);
    final muted = mutedText(context);
    final query = _query.trim().toLowerCase();
    final show = (String title) => query.isEmpty || title.toLowerCase().contains(query);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(19, 18, 15, 15),
              child: Row(
                children: [
                  Expanded(
                    child: _searchOpen
                        ? TextField(
                            autofocus: true,
                            onChanged: (value) => setState(() => _query = value),
                            style: TextStyle(color: text, fontSize: 17),
                            decoration: InputDecoration(
                              hintText: 'Pesquisar ferramentas',
                              hintStyle: TextStyle(color: muted),
                              border: InputBorder.none,
                              isDense: true,
                            ),
                          )
                        : Text('Ferramentas', style: TextStyle(color: text, fontSize: 29, fontWeight: FontWeight.w700, letterSpacing: -.5)),
                  ),
                  GestureDetector(
                    onTap: () => setState(() { _searchOpen = !_searchOpen; _query = ''; }),
                    child: Padding(padding: const EdgeInsets.all(8), child: AppSvgIcon(_searchOpen ? 'close' : 'search', color: text, size: 24)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 28),
                children: [
                  if (show('Status saver')) ...[
                    _sectionCard(
                      context,
                      title: 'Status saver',
                      trailing: 'Gerir',
                      onTrailing: () => _open(const StatusSaverScreen()),
                      child: GestureDetector(
                        onTap: () => _open(const StatusSaverScreen()),
                        child: Container(
                          margin: const EdgeInsets.fromLTRB(13, 2, 13, 13),
                          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 14),
                          decoration: BoxDecoration(color: pillColor(context), borderRadius: BorderRadius.circular(16)),
                          child: Row(children: [
                            Container(width: 52, height: 52, decoration: BoxDecoration(color: const Color(0xFF3E9F7A), borderRadius: BorderRadius.circular(14)), child: const Center(child: AppSvgIcon('photo', color: Colors.white, size: 28))),
                            const SizedBox(width: 13),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('Guardar estados', style: TextStyle(color: text, fontSize: 14, fontWeight: FontWeight.w600)),
                              const SizedBox(height: 3),
                              Text('Selecionar imagens e vídeos para guardar', style: TextStyle(color: muted, fontSize: 11.5)),
                            ])),
                            _outlineAction(context, 'Ver'),
                          ]),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (show('Música')) ...[
                    _sectionCard(
                      context,
                      title: 'Música',
                      trailing: 'Todas as músicas',
                      onTrailing: () => _open(const MediaLibraryScreen(kind: 'audio', title: 'Música')),
                      child: GestureDetector(
                        onTap: () => _open(const MediaLibraryScreen(kind: 'audio', title: 'Música')),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
                          child: Row(children: [
                            Container(width: 76, height: 76, decoration: BoxDecoration(color: const Color(0xFF0E9C7C), borderRadius: BorderRadius.circular(13)), child: const Center(child: AppSvgIcon('music', color: Colors.white, size: 39))),
                            const SizedBox(width: 14),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('Biblioteca de áudio', style: TextStyle(color: text, fontSize: 14.5, fontWeight: FontWeight.w600)),
                              const SizedBox(height: 5),
                              Text('Músicas guardadas no telemóvel', style: TextStyle(color: muted, fontSize: 11.5)),
                              const SizedBox(height: 9),
                              Row(children: [AppSvgIcon('play', size: 15, color: muted), const SizedBox(width: 5), Text('Abrir leitor', style: TextStyle(color: muted, fontSize: 11.5))]),
                            ])),
                          ]),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (show('Ficheiros') || show('Downloads') || show('Vídeos') || show('Documentos')) ...[
                    _sectionCard(
                      context,
                      title: 'Ficheiros',
                      trailing: 'Recentes',
                      onTrailing: () => _open(const DownloadsScreen()),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(8, 2, 8, 13),
                        child: Row(
                          children: [
                            _FileShortcut(title: 'Downloads', icon: 'downloads', color: const Color(0xFF379DEB), onTap: () => _open(const DownloadsScreen())),
                            _FileShortcut(title: 'Música', icon: 'music', color: const Color(0xFFE84F78), onTap: () => _open(const MediaLibraryScreen(kind: 'audio', title: 'Música'))),
                            _FileShortcut(title: 'Vídeos', icon: 'video', color: const Color(0xFF9054D8), onTap: () => _open(const MediaLibraryScreen(kind: 'video', title: 'Vídeos'))),
                            _FileShortcut(title: 'Documentos', icon: 'document-text', color: const Color(0xFFE5B300), onTap: () => _open(const DocumentsScreen())),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (show('Leitor de documentos')) _simpleTool(context, title: 'Leitor de documentos', subtitle: 'PDF, texto e ficheiros de escritório', icon: 'document-text', color: const Color(0xFFE3AD18), onTap: () => _open(const DocumentsScreen())),
                  if (show('Vídeos')) _simpleTool(context, title: 'Leitor de vídeos', subtitle: 'Abrir vídeos guardados no telemóvel', icon: 'video', color: const Color(0xFF8A56D7), onTap: () => _open(const MediaLibraryScreen(kind: 'video', title: 'Vídeos'))),
                  if (show('Galeria')) _simpleTool(context, title: 'Galeria', subtitle: 'Ver imagens do dispositivo', icon: 'photo', color: const Color(0xFF3B9C82), onTap: () => _open(const MediaLibraryScreen(kind: 'image', title: 'Imagens'))),
                  if (show('Utilitários')) _simpleTool(context, title: 'Utilitários', subtitle: 'Calculadora, tradutor e conversores', icon: 'tools', color: const Color(0xFF4B6CCB), onTap: () => _open(const UtilitiesScreen())),
                  if (show('Atividade')) _simpleTool(context, title: 'Atividade do navegador', subtitle: 'Consultar o uso e a navegação recente', icon: 'activity', color: const Color(0xFF359BD6), onTap: () => _open(const ActivityScreen())),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionCard(BuildContext context, {required String title, required String trailing, required VoidCallback onTrailing, required Widget child}) {
    final text = mainText(context);
    final muted = mutedText(context);
    return Container(
      decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(22)),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(15, 13, 13, 11),
          child: Row(children: [
            Expanded(child: Text(title, style: TextStyle(color: text, fontSize: 17, fontWeight: FontWeight.w700))),
            GestureDetector(onTap: onTrailing, child: Row(children: [Text(trailing, style: TextStyle(color: muted, fontSize: 12)), const SizedBox(width: 3), AppSvgIcon('chevron-right', color: muted, size: 17)])),
          ]),
        ),
        child,
      ]),
    );
  }

  Widget _outlineAction(BuildContext context, String label) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(border: Border.all(color: mainText(context), width: 1.1), borderRadius: BorderRadius.circular(22)),
        child: Text(label, style: TextStyle(color: mainText(context), fontSize: 12, fontWeight: FontWeight.w600)),
      );

  Widget _simpleTool(BuildContext context, {required String title, required String subtitle, required String icon, required Color color, required VoidCallback onTap}) => Container(
        margin: const EdgeInsets.only(bottom: 9),
        decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(17)),
        child: GestureDetector(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(children: [
              Container(width: 43, height: 43, decoration: BoxDecoration(color: color.withOpacity(.14), borderRadius: BorderRadius.circular(12)), child: Center(child: AppSvgIcon(icon, size: 23, color: color))),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: TextStyle(color: mainText(context), fontSize: 14, fontWeight: FontWeight.w600)), const SizedBox(height: 3), Text(subtitle, style: TextStyle(color: mutedText(context), fontSize: 11.5))])),
              AppSvgIcon('chevron-right', size: 19, color: mutedText(context)),
            ]),
          ),
        ),
      );
}

class _FileShortcut extends StatelessWidget {
  const _FileShortcut({required this.title, required this.icon, required this.color, required this.onTap});
  final String title;
  final String icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: Column(children: [
            Container(width: 48, height: 48, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)), child: Center(child: AppSvgIcon(icon, size: 27, color: Colors.white))),
            const SizedBox(height: 7),
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(context), fontSize: 10.5, fontWeight: FontWeight.w600)),
          ]),
        ),
      );
}
