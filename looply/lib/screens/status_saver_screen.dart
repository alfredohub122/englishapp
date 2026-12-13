import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/browseit_snackbar.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/looply_loader.dart';

import 'package:flutter/material.dart' as flutter_material show SnackBar;
/// UI contract for the Android implementation added in the native phase.
/// It reads only statuses that WhatsApp has already cached locally; saving a
/// status copies that cached item into BrowseIt's private media directory.
class StatusSaverScreen extends StatefulWidget {
  const StatusSaverScreen({super.key});

  @override
  State<StatusSaverScreen> createState() => _StatusSaverScreenState();
}

class _StatusSaverScreenState extends State<StatusSaverScreen> {
  static const MethodChannel _channel = MethodChannel('browseit/status_saver');
  List<Map<String, dynamic>> _available = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _saved = <Map<String, dynamic>>[];
  bool _loading = true;
  String? _error;
  final Set<String> _saving = <String>{};

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final values = await Future.wait<List<dynamic>>(<Future<List<dynamic>>>[
        _channel.invokeListMethod<dynamic>('getAvailableStatuses').then((v) => v ?? <dynamic>[]),
        _channel.invokeListMethod<dynamic>('getSavedStatuses').then((v) => v ?? <dynamic>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _available = values[0].whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
        _saved = values[1].whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList(growable: false);
        _loading = false;
      });
    } on MissingPluginException {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Permite o acesso a fotografias e vídeos para o BrowseIt encontrar automaticamente os estados já carregados pelo WhatsApp.';
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() { _loading = false; _error = error.message ?? 'Não foi possível consultar os estados guardados pelo WhatsApp.'; });
    } catch (error) {
      if (!mounted) return;
      setState(() { _loading = false; _error = 'Não foi possível carregar os estados: $error'; });
    }
  }

  String _id(Map<String, dynamic> item) => (item['id'] ?? item['uri'] ?? item['path'] ?? item['name'] ?? '').toString();

  Future<void> _save(Map<String, dynamic> item) async {
    final id = _id(item);
    if (id.isEmpty || _saving.contains(id)) return;
    setState(() => _saving.add(id));
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>('saveStatus', <String, dynamic>{
        'id': item['id'],
        'uri': item['uri'],
        'path': item['path'],
        'name': item['name'],
        'mimeType': item['mimeType'],
      });
      if (result == null) throw StateError('O Android não confirmou a cópia do estado.');
      if (!mounted) return;
      setState(() {
        _saved = <Map<String, dynamic>>[result, ..._saved.where((saved) => _id(saved) != id)];
        _available = _available.where((available) => _id(available) != id).toList(growable: false);
      });
      _message('Estado guardado localmente. Podes voltar a vê-lo sem gastar dados móveis.');
    } on PlatformException catch (error) {
      _message(error.message ?? 'Não foi possível guardar este estado.');
    } catch (error) {
      _message('Não foi possível guardar este estado: $error');
    } finally {
      if (mounted) setState(() => _saving.remove(id));
    }
  }

  void _message(String value) {
    if (!mounted) return;
    showBrowseItSnackbar(context, flutter_material.SnackBar(content: Text(value)));
  }

  Widget _sectionTitle(String title, int count) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 18, 2, 10),
        child: Row(children: [
          Expanded(child: Text(title, style: TextStyle(color: mainText(context), fontSize: 16, fontWeight: FontWeight.w700))),
          Text('$count', style: TextStyle(color: mutedText(context), fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
      );

  Widget _statusTile(Map<String, dynamic> item, {required bool saved}) {
    final name = (item['name'] ?? (item['mimeType']?.toString().startsWith('video/') == true ? 'Vídeo' : 'Imagem')).toString();
    final video = item['mimeType']?.toString().startsWith('video/') == true;
    final id = _id(item);
    final busy = _saving.contains(id);
    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Container(width: 42, height: 42, decoration: BoxDecoration(color: pillColor(context), borderRadius: BorderRadius.circular(11)), child: Center(child: AppSvgIcon(video ? 'video' : 'photo', color: mainText(context), size: 23))),
        const SizedBox(width: 11),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(context), fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 3),
          Text(saved ? 'Guardado neste dispositivo' : 'Já carregado pelo WhatsApp', style: TextStyle(color: mutedText(context), fontSize: 11)),
        ])),
        if (saved)
          const AppSvgIcon('check', color: Color(0xFF24986D), size: 20)
        else if (busy)
          const BrowseItLoader(size: 20, strokeWidth: 2)
        else
          GestureDetector(onTap: () => _save(item), child: Padding(padding: const EdgeInsets.all(7), child: AppSvgIcon('downloads', color: accentColor(context), size: 21))),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: pageBg(context),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 15, 17, 15),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.of(context).maybePop(),
                    child: AppSvgIcon(
                      'back',
                      color: mainText(context),
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Text(
                      'Status Saver',
                      style: TextStyle(
                        color: mainText(context),
                        fontSize: 25,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: _refresh,
                    child: Padding(
                      padding: const EdgeInsets.all(7),
                      child: AppSvgIcon(
                        'refresh',
                        color: mainText(context),
                        size: 22,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                child: ColoredBox(
                  color: softColor(context),
                  child: RefreshIndicator.adaptive(
                    onRefresh: _refresh,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
                      children: [
                        Container(
                          padding: const EdgeInsets.all(15),
                          decoration: BoxDecoration(
                            color: settingsCardColor(context),
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(
                              color: lineColor(context).withOpacity(.45),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const AppSvgIcon(
                                'status-saver',
                                color: Color(0xFF24986D),
                                size: 25,
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Text(
                                  'O BrowseIt procura automaticamente os estados guardados em cache pelo WhatsApp e WhatsApp Business. Não precisas de escolher pastas. Guarda os ficheiros antes de expirarem.',
                                  style: TextStyle(
                                    color: mutedText(context),
                                    fontSize: 12.5,
                                    height: 1.45,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_loading)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 36),
                            child: Center(
                              child: BrowseItLoader(size: 28),
                            ),
                          )
                        else if (_error != null)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: Column(
                              children: [
                                AppSvgIcon(
                                  'info',
                                  color: mutedText(context),
                                  size: 27,
                                ),
                                const SizedBox(height: 9),
                                Text(
                                  _error!,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: mutedText(context),
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                TextButton(
                                  onPressed: _refresh,
                                  child: const Text('Tentar novamente'),
                                ),
                              ],
                            ),
                          )
                        else ...[
                          _sectionTitle('Estados disponíveis', _available.length),
                          if (_available.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 18),
                              child: Text(
                                'Não foram encontrados estados em cache. Abre os estados no WhatsApp, aguarda que as imagens ou vídeos carreguem e atualiza esta tela.',
                                style: TextStyle(
                                  color: mutedText(context),
                                  fontSize: 12.5,
                                  height: 1.4,
                                ),
                              ),
                            )
                          else
                            for (final item in _available)
                              _statusTile(item, saved: false),
                          _sectionTitle('Guardados neste dispositivo', _saved.length),
                          if (_saved.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              child: Text(
                                'Ainda não guardaste nenhum estado.',
                                style: TextStyle(
                                  color: mutedText(context),
                                  fontSize: 12.5,
                                ),
                              ),
                            )
                          else
                            for (final item in _saved)
                              _statusTile(item, saved: true),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
