import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import '../localization.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/library_search_field.dart';
import '../widgets/looply_dialog.dart';
import '../widgets/looply_loader.dart';
import '../widgets/m3_switch.dart';
import '../shell/browser_navigation.dart';

class ExtensionsScreen extends StatefulWidget {
  const ExtensionsScreen({super.key});

  @override
  State<ExtensionsScreen> createState() => _ExtensionsScreenState();
}

class _ExtensionsScreenState extends State<ExtensionsScreen> {
  static const MethodChannel _native = MethodChannel('looply/native_extensions');
  final TextEditingController _searchController = TextEditingController();
  final List<_UserScriptListing> _results = <_UserScriptListing>[];
  List<Map<String, dynamic>> _installed = <Map<String, dynamic>>[];
  bool _searching = false;
  bool _loadingInstalled = true;
  bool _searchVisible = false;
  String? _searchError;
  String? _workingId;

  @override
  void initState() {
    super.initState();
    _loadInstalled();

  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadInstalled() async {
    try {
      final entries = await _native.invokeListMethod<dynamic>('list') ?? const <dynamic>[];
      if (!mounted) return;
      setState(() {
        _installed = entries
            .whereType<Map>()
            .map((entry) => Map<String, dynamic>.from(entry))
            .toList(growable: false);
        _loadingInstalled = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingInstalled = false);
    }
  }

  Future<void> _search(String query) async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _searching = true;
      _searchError = null;
      _results.clear();
    });

    try {
      final uri = Uri.https('greasyfork.org', '/scripts.json', <String, String>{
        if (query.trim().isNotEmpty) 'q': query.trim(),
        'page': '1',
      });
      final response = await http.get(uri, headers: const <String, String>{
        'Accept': 'application/json',
      }).timeout(const Duration(seconds: 18));
      if (response.statusCode != 200) {
        throw Exception('A loja respondeu com o código ${response.statusCode}.');
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! List) throw const FormatException('Formato de catálogo inválido.');
      final listings = decoded.whereType<Map>().map((item) {
        final map = Map<String, dynamic>.from(item);
        final id = (map['id'] ?? '').toString();
        final rawCodeUrl = (map['code_url'] ?? '').toString();
        final codeUrl = rawCodeUrl.startsWith('https://')
            ? rawCodeUrl
            : 'https://greasyfork.org/scripts/$id/code/script.js';
        return _UserScriptListing(
          id: id,
          name: (map['name'] ?? 'Script sem nome').toString(),
          description: (map['description'] ?? '').toString(),
          codeUrl: codeUrl,
          totalInstalls: int.tryParse((map['total_installs'] ?? '0').toString()) ?? 0,
        );
      }).where((item) => item.id.isNotEmpty && item.codeUrl.startsWith('https://')).toList();

      if (!mounted) return;
      setState(() {
        _results
          ..clear()
          ..addAll(listings);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _searchError = 'Não foi possível carregar a loja. Verifica a ligação e tenta novamente.');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  bool _isInstalled(String id) => _installed.any((item) => item['id']?.toString() == id);

  Future<void> _installListing(_UserScriptListing listing) async {
    await _installFromUrl(
      id: 'greasyfork-${listing.id}',
      name: listing.name,
      description: listing.description,
      url: listing.codeUrl,
    );
  }

  Future<void> _installFromUrl({
    required String id,
    required String name,
    required String description,
    required String url,
  }) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      _showMessage('Introduz um URL HTTPS válido.');
      return;
    }
    final confirmed = await _confirmInstall(
      name: name.trim().isEmpty ? 'UserScript personalizado' : name,
      host: uri.host,
    );
    if (!confirmed || !mounted) return;
    setState(() => _workingId = id);
    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 22));
      if (response.statusCode != 200) {
        throw Exception('Não foi possível transferir o script (${response.statusCode}).');
      }
      final finalUri = response.request?.url ?? uri;
      if (finalUri.scheme != 'https') {
        throw Exception('O servidor redirecionou para uma ligação sem HTTPS.');
      }
      final source = response.body;
      if (utf8.encode(source).length > 2 * 1024 * 1024) {
        throw Exception('O script excede o limite de 2 MB.');
      }
      if (!source.contains('==UserScript==') || !source.contains('==/UserScript==')) {
        throw Exception('O endereço não contém um UserScript reconhecido.');
      }
      await _native.invokeMapMethod<String, dynamic>('install', <String, dynamic>{
        'id': id,
        'name': name,
        'description': description,
        'sourceUrl': finalUri.toString(),
        'sourceCode': source,
      });
      await _loadInstalled();
      _showMessage('Script instalado. Abre novamente a página para o ativar.');
    } on PlatformException catch (error) {
      _showMessage(error.message ?? 'O BrowseIt não conseguiu instalar este script.');
    } catch (error) {
      _showMessage(error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _workingId = null);
    }
  }

  Future<void> _installBuiltin(_BuiltinExtension extension) async {
    if (_isInstalled(extension.id) || _workingId == extension.id) return;
    final confirmed = await _confirmInstall(
      name: extension.name,
      host: 'biblioteca incluída no BrowseIt',
    );
    if (!confirmed || !mounted) return;
    setState(() => _workingId = extension.id);
    try {
      await _native.invokeMapMethod<String, dynamic>('install', <String, dynamic>{
        'id': extension.id,
        'name': extension.name,
        'description': extension.description,
        'sourceUrl': 'https://browseit.local/extensions/${extension.id}.user.js',
        'sourceCode': extension.source,
      });
      await _loadInstalled();
      _showMessage('Extensão instalada. Abre novamente a página compatível para a ativar.');
    } on PlatformException catch (error) {
      _showMessage(error.message ?? 'Não foi possível instalar esta extensão.');
    } catch (_) {
      _showMessage('Não foi possível instalar esta extensão.');
    } finally {
      if (mounted) setState(() => _workingId = null);
    }
  }

  Widget _builtinCard(_BuiltinExtension extension) {
    final installed = _isInstalled(extension.id);
    final working = _workingId == extension.id;
    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        GestureDetector(onTap: () => _showBuiltinDetails(extension), child: Container(width: 42, height: 42, decoration: BoxDecoration(color: pillColor(context), borderRadius: BorderRadius.circular(12)), child: Center(child: AppSvgIcon(extension.icon, color: mainText(context), size: 23)))),
        const SizedBox(width: 12),
        Expanded(child: GestureDetector(onTap: () => _showBuiltinDetails(extension), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(extension.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(context), fontSize: 13.5, fontWeight: FontWeight.w600)), const SizedBox(height: 3), Text(extension.siteLabel, style: TextStyle(color: mutedText(context), fontSize: 11))]))),
        const SizedBox(width: 8),
        if (working) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator.adaptive(strokeWidth: 2))
        else TextButton(
          onPressed: installed ? null : () => _installBuiltin(extension),
          style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7)),
          child: Text(installed ? 'Instalada' : 'Instalar', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
        ),
      ]),
    );
  }

  Future<void> _promptImportByUrl() async {
    final controller = TextEditingController();
    final url = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      enableDrag: true,
      isDismissible: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(.40),
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 330),
        reverseDuration: Duration(milliseconds: 240),
      ),
      builder: (sheetContext) => Material(
        color: popupSurfaceColor(sheetContext),
        shape: RoundedRectangleBorder(side: BorderSide(color: lineColor(sheetContext).withOpacity(.65)), borderRadius: const BorderRadius.vertical(top: Radius.circular(13))),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 14, 20, 18 + MediaQuery.viewInsetsOf(sheetContext).bottom),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: mutedText(sheetContext).withOpacity(.45), borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: 16),
              Text('Instalar por URL', style: TextStyle(color: mainText(sheetContext), fontSize: 19, fontWeight: FontWeight.w700)),
              const SizedBox(height: 14),
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(hintText: 'https://site.com/script.user.js', labelText: 'URL do UserScript'),
                onSubmitted: (value) => Navigator.of(sheetContext).pop(value.trim()),
              ),
              const SizedBox(height: 16),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                TextButton(onPressed: () => Navigator.of(sheetContext).pop(), child: const Text('Cancelar')),
                const SizedBox(width: 8),
                FilledButton(onPressed: () => Navigator.of(sheetContext).pop(controller.text.trim()), child: const Text('Continuar')),
              ]),
            ]),
          ),
        ),
      ),
    );
    controller.dispose();
    if (url == null || url.isEmpty || !mounted) return;
    final uri = Uri.tryParse(url);
    final host = uri?.host.isNotEmpty == true ? uri!.host : 'script';
    final id = 'custom-$host-${url.hashCode.abs()}';
    await _installFromUrl(id: id, name: '', description: '', url: url);
  }

  Future<bool> _confirmInstall({required String name, required String host}) async {
    final accepted = await showLooplyDialog<bool>(
      context: context,
      title: 'Instalar script?',
      content: Text(
        '“$name” será transferido de $host. Um UserScript pode ler e alterar o conteúdo das páginas dos sites indicados no seu cabeçalho e pode enviar dados para servidores externos. Instala apenas código de fontes em que confias.',
      ),
      actions: const <LooplyDialogAction<bool>>[
        LooplyDialogAction<bool>(label: 'Cancelar', value: false),
        LooplyDialogAction<bool>(label: 'Instalar', value: true, isPrimary: true),
      ],
    );
    return accepted == true;
  }

  Future<void> _toggleInstalled(Map<String, dynamic> item, bool enabled) async {
    final id = item['id']?.toString() ?? '';
    try {
      await _native.invokeMethod<bool>('setEnabled', <String, dynamic>{
        'id': id,
        'enabled': enabled,
      });
      await _loadInstalled();
      _showMessage('A alteração será aplicada na próxima página carregada.');
    } catch (_) {
      _showMessage('Não foi possível atualizar este script.');
    }
  }

  Future<void> _removeInstalled(Map<String, dynamic> item) async {
    final id = item['id']?.toString() ?? '';
    final confirmed = await showLooplyDialog<bool>(
      context: context,
      title: 'Remover script?',
      content: Text('Queres remover “${item['name'] ?? 'Script'}” do BrowseIt?'),
      actions: const <LooplyDialogAction<bool>>[
        LooplyDialogAction<bool>(label: 'Cancelar', value: false),
        LooplyDialogAction<bool>(label: 'Remover', value: true, isPrimary: true, isDestructive: true),
      ],
    );
    if (confirmed != true) return;
    try {
      await _native.invokeMethod<bool>('remove', <String, dynamic>{'id': id});
      await _loadInstalled();
      _showMessage('Script removido.');
    } catch (_) {
      _showMessage('Não foi possível remover este script.');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _showBuiltinDetails(_BuiltinExtension extension) {
    final installed = _isInstalled(extension.id);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(13))),
      showDragHandle: false,
      sheetAnimationStyle: const AnimationStyle(duration: Duration(milliseconds: 320), reverseDuration: Duration(milliseconds: 230)),
      builder: (sheetContext) => Material(
        color: settingsCardColor(sheetContext),
        shape: RoundedRectangleBorder(side: BorderSide(color: lineColor(sheetContext).withOpacity(.65)), borderRadius: const BorderRadius.vertical(top: Radius.circular(13))),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(21, 8, 21, 24),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(width: 48, height: 48, decoration: BoxDecoration(color: pillColor(context), borderRadius: BorderRadius.circular(13)), child: Center(child: AppSvgIcon(extension.icon, size: 27, color: mainText(context)))),
              const SizedBox(width: 13),
              Expanded(child: Text(extension.name, style: TextStyle(color: mainText(context), fontSize: 18, fontWeight: FontWeight.w700))),
            ]),
            const SizedBox(height: 15),
            Text(extension.description, style: TextStyle(color: mainText(context), fontSize: 13.5, height: 1.5)),
            const SizedBox(height: 10),
            Text('Compatibilidade: ${extension.siteLabel}', style: TextStyle(color: mutedText(context), fontSize: 11.5)),
            const SizedBox(height: 18),
            if (installed)
              Row(children: [
                Expanded(child: Text('Esta extensão já está instalada.', style: TextStyle(color: mutedText(context), fontSize: 12))),
                GestureDetector(onTap: () async { Navigator.pop(sheetContext); await _removeInstalled(_installed.firstWhere((item) => item['id']?.toString() == extension.id)); }, child: const Text('Remover', style: TextStyle(color: Color(0xFFE34B4B), fontWeight: FontWeight.w600))),
              ])
            else
              _extensionAction('Instalar extensão', 'downloads', () { Navigator.pop(sheetContext); _installBuiltin(extension); }),
          ]),
          ),
        ),
      ),
    );
  }

  Widget _extensionAction(String label, String icon, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: Container(width: double.infinity, padding: const EdgeInsets.symmetric(vertical: 13), decoration: BoxDecoration(color: mainText(context), borderRadius: BorderRadius.circular(12)), child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [AppSvgIcon(icon, color: pageBg(context), size: 18), const SizedBox(width: 8), Text(label, style: TextStyle(color: pageBg(context), fontSize: 13, fontWeight: FontWeight.w600))])),
  );

  @override
  Widget build(BuildContext context) {
    final bg = pageBg(context);
    final text = mainText(context);
    final muted = mutedText(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        statusBarColor: bg,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Scaffold(
        backgroundColor: bg,
        body: SafeArea(child: Column(children: [
          Padding(padding: const EdgeInsets.fromLTRB(18, 16, 18, 13), child: Row(children: [
            GestureDetector(onTap: () => Navigator.of(context).maybePop(), child: AppSvgIcon('back', color: text, size: 25)),
            const SizedBox(width: 13),
            Expanded(child: Text('Extensões', style: TextStyle(color: text, fontSize: 27, fontWeight: FontWeight.w700))),
            GestureDetector(onTap: () => setState(() { _searchVisible = !_searchVisible; if (!_searchVisible) { _searchController.clear(); _results.clear(); _searchError = null; } }), child: Padding(padding: const EdgeInsets.all(7), child: AppSvgIcon(_searchVisible ? 'close' : 'search', color: text, size: 23))),
            GestureDetector(onTap: _promptImportByUrl, child: Padding(padding: const EdgeInsets.all(7), child: AppSvgIcon('plus', color: text, size: 24))),
          ])),
          if (_searchVisible) Padding(
            padding: const EdgeInsets.fromLTRB(17, 0, 17, 10),
            child: Row(children: [
              Expanded(child: LibrarySearchField(
                controller: _searchController,
                hintText: 'Pesquisar UserScripts',
                height: 40,
                onSubmitted: _search,
                onBack: () {
                  _searchController.clear();
                  setState(() { _searchVisible = false; _results.clear(); _searchError = null; });
                  FocusScope.of(context).unfocus();
                },
              )),
              const SizedBox(width: 7),
              IconButton(
                tooltip: 'Pesquisar',
                onPressed: _searching ? null : () => _search(_searchController.text),
                icon: _searching ? const BrowseItLoader(size: 19, strokeWidth: 2) : AppSvgIcon('search', color: text, size: 21),
              ),
            ]),
          ),
          Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(17, 0, 17, 26), children: [
            Text('Scripts compatíveis', style: TextStyle(color: text, fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: pillColor(context), borderRadius: BorderRadius.circular(12)),
              child: Text(
                'O BrowseIt instala UserScripts JavaScript compatíveis com o WebView. Extensões CRX e aplicações da Chrome Web Store não são instaladas nesta versão.',
                style: TextStyle(color: muted, fontSize: 11.5, height: 1.4),
              ),
            ),
            const SizedBox(height: 18),
            Row(children: [Expanded(child: Text('Instaladas no BrowseIt', style: TextStyle(color: text, fontSize: 16, fontWeight: FontWeight.w700))), Text('${_installed.length}', style: TextStyle(color: muted, fontSize: 12))]),
            const SizedBox(height: 8),
            if (_loadingInstalled) const Padding(padding: EdgeInsets.all(18), child: Center(child: CircularProgressIndicator.adaptive()))
            else if (_installed.isEmpty) _EmptyExtensionsCard(onImport: _promptImportByUrl)
            else ..._installed.map(_installedCard),
            const SizedBox(height: 18),
            Text('Incluídas no BrowseIt', style: TextStyle(color: text, fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 7),
            for (final extension in _builtinExtensions) _builtinCard(extension),
            if (_searchError != null) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(_searchError!, style: TextStyle(color: muted, fontSize: 12))),
            if (_results.isNotEmpty) ...[
              const SizedBox(height: 17),
              Text('Resultados da loja', style: TextStyle(color: text, fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 7),
              ..._results.map(_listingCard),
            ],
            const SizedBox(height: 10),
          ])),
        ])),
      ),
    );
  }

  Widget _installedCard(Map<String, dynamic> item) {
    final name = item['name']?.toString() ?? 'Script';
    final description = item['description']?.toString() ?? '';
    final enabled = item['enabled'] == true;
    return Container(margin: const EdgeInsets.only(bottom: 7), decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(12)), child: Padding(padding: const EdgeInsets.fromLTRB(12, 10, 7, 10), child: Row(children: [
      Container(width: 39, height: 39, decoration: BoxDecoration(color: pillColor(context), borderRadius: BorderRadius.circular(11)), child: Center(child: AppSvgIcon('extensions', color: mainText(context), size: 22))),
      const SizedBox(width: 11),
      Expanded(child: GestureDetector(onTap: () => _showInstalledDetails(item), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(context), fontSize: 13.5, fontWeight: FontWeight.w600)), if (description.isNotEmpty) const SizedBox(height: 3), if (description.isNotEmpty) Text(description, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mutedText(context), fontSize: 11))]))),
      M3ExpressiveSwitch(value: enabled, onChanged: (value) => _toggleInstalled(item, value)),
      GestureDetector(onTap: () => _removeInstalled(item), child: const Padding(padding: EdgeInsets.all(7), child: AppSvgIcon('trash', color: Color(0xFFE44848), size: 20))),
    ])));
  }

  void _showInstalledDetails(Map<String, dynamic> item) {
    showModalBottomSheet<void>(context: context, backgroundColor: Colors.transparent, showDragHandle: false, sheetAnimationStyle: const AnimationStyle(duration: Duration(milliseconds: 320), reverseDuration: Duration(milliseconds: 230)), builder: (sheetContext) => Material(color: settingsCardColor(sheetContext), shape: RoundedRectangleBorder(side: BorderSide(color: lineColor(sheetContext).withOpacity(.65)), borderRadius: const BorderRadius.vertical(top: Radius.circular(13))), clipBehavior: Clip.antiAlias, child: SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 22), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(item['name']?.toString() ?? 'Extensão', style: TextStyle(color: mainText(context), fontSize: 19, fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      Text(item['description']?.toString().trim().isNotEmpty == true ? item['description'].toString() : 'Sem descrição disponível.', style: TextStyle(color: mutedText(context), fontSize: 13, height: 1.45)),
      const SizedBox(height: 18),
      GestureDetector(onTap: () { Navigator.pop(sheetContext); _removeInstalled(item); }, child: const Center(child: Text('Remover extensão', style: TextStyle(color: Color(0xFFE44848), fontWeight: FontWeight.w600)))),
    ])))));
  }

  Widget _listingCard(_UserScriptListing item) {
    final installed = _isInstalled('greasyfork-${item.id}');
    final working = _workingId == 'greasyfork-${item.id}';

    return GestureDetector(
      onTap: () {
        showModalBottomSheet<void>(
          context: context,
          backgroundColor: Colors.transparent,
          showDragHandle: false,
          sheetAnimationStyle: const AnimationStyle(duration: Duration(milliseconds: 320), reverseDuration: Duration(milliseconds: 230)),
          builder: (sheetContext) => Material(
            color: settingsCardColor(sheetContext),
            shape: RoundedRectangleBorder(side: BorderSide(color: lineColor(sheetContext).withOpacity(.65)), borderRadius: const BorderRadius.vertical(top: Radius.circular(13))),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    style: TextStyle(
                      color: mainText(context),
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    item.description.isEmpty
                        ? 'Sem descrição disponível.'
                        : item.description,
                    style: TextStyle(
                      color: mutedText(context),
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${item.totalInstalls} instalações',
                    style: TextStyle(
                      color: mutedText(context),
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 17),
                  GestureDetector(
                    onTap: installed || working
                        ? null
                        : () {
                            Navigator.pop(sheetContext);
                            _installListing(item);
                          },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      decoration: BoxDecoration(
                        color: mainText(context),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(
                        child: Text(
                          installed
                              ? 'Instalada'
                              : working
                                  ? 'A instalar…'
                                  : 'Instalar',
                          style: TextStyle(
                            color: pageBg(context),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                ),
              ),
            ),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 7),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: settingsCardColor(context),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Container(
              width: 39,
              height: 39,
              decoration: BoxDecoration(
                color: pillColor(context),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Center(
                child: AppSvgIcon(
                  'extensions',
                  color: mainText(context),
                  size: 22,
                ),
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: mainText(context),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${item.totalInstalls} instalações',
                    style: TextStyle(
                      color: mutedText(context),
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ),
            ),
            AppSvgIcon(
              installed ? 'check' : 'chevron-right',
              color: installed ? const Color(0xFF23956F) : mutedText(context),
              size: 19,
            ),
          ],
        ),
      ),
    );
  }

}

class _UserScriptListing {
  const _UserScriptListing({
    required this.id,
    required this.name,
    required this.description,
    required this.codeUrl,
    required this.totalInstalls,
  });

  final String id;
  final String name;
  final String description;
  final String codeUrl;
  final int totalInstalls;
}

class _CompatibilityNotice extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final bg = settingsCardColor(context);
    final muted = mutedText(context);
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(13)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSvgIcon('info', size: 21, color: mainText(context)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'O WebView usa Chromium, mas não inclui o runtime completo de extensões do Chrome. Esta loja instala UserScripts com @match/@include (padrões simples com *). APIs chrome.*, processos em segundo plano, @require e GM_* não são suportados.',
              style: TextStyle(color: muted, fontSize: 10.5, height: 1.3),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyExtensionsCard extends StatelessWidget {
  const _EmptyExtensionsCard({required this.onImport});

  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(20)),
      child: Row(
        children: [
          AppSvgIcon('extensions', color: mutedText(context), size: 22),
          const SizedBox(width: 10),
          Expanded(child: Text('Ainda não instalaste scripts.', style: TextStyle(color: mutedText(context), fontSize: 12))),
          TextButton(onPressed: onImport, child: const Text('Adicionar')),
        ],
      ),
    );
  }
}


class _BuiltinExtension {
  const _BuiltinExtension({
    required this.id,
    required this.name,
    required this.description,
    required this.siteLabel,
    required this.icon,
    required this.source,
  });

  final String id;
  final String name;
  final String description;
  final String siteLabel;
  final String icon;
  final String source;
}

const List<_BuiltinExtension> _builtinExtensions = <_BuiltinExtension>[
  _BuiltinExtension(
    id: 'browseit-night-toggle',
    name: 'Modo escuro com botão',
    description: 'Adiciona um botão discreto para alternar uma aparência escura em páginas compatíveis.',
    siteLabel: 'Vários sites',
    icon: 'theme',
    source: r'''// ==UserScript==
// @name BrowseIt Night Toggle
// @namespace browseit.local
// @version 1.0.0
// @description Adiciona um botão local para alternar um modo escuro simples.
// @match *://*/*
// @run-at document-end
// @grant none
// ==/UserScript==
(function () {
  if (document.getElementById('browseit-night-toggle')) return;
  const style = document.createElement('style');
  style.id = 'browseit-night-style';
  style.textContent = `
    html.browseit-night, html.browseit-night body {
      background: #111315 !important; color: #e7e9ec !important;
      color-scheme: dark !important;
    }
    html.browseit-night body *:not(img):not(video):not(canvas):not(svg):not(#browseit-night-toggle) {
      background-color: transparent !important; color: inherit !important;
      border-color: #34383d !important;
    }
    html.browseit-night a { color: #8ab4f8 !important; }
    html.browseit-night input, html.browseit-night textarea, html.browseit-night select {
      background: #202327 !important; color: #f2f3f4 !important;
    }
  `;
  document.documentElement.appendChild(style);
  const button = document.createElement('button');
  button.id = 'browseit-night-toggle';
  button.type = 'button';
  button.textContent = '☾';
  button.setAttribute('aria-label', 'Alternar modo escuro');
  button.style.cssText = 'position:fixed!important;right:16px!important;bottom:24px!important;z-index:2147483647!important;width:44px!important;height:44px!important;border:0!important;border-radius:50%!important;background:#272a30!important;color:#fff!important;font:22px sans-serif!important;box-shadow:0 3px 14px #0006!important;';
  button.addEventListener('click', () => document.documentElement.classList.toggle('browseit-night'));
  document.body.appendChild(button);
  document.documentElement.classList.add('browseit-night');
})();''',
  ),
  _BuiltinExtension(
    id: 'browseit-youtube-shorts-cleaner',
    name: 'Limpar YouTube Shorts',
    description: 'Oculta prateleiras e blocos de Shorts para reduzir distrações no YouTube.',
    siteLabel: 'YouTube',
    icon: 'play',
    source: r'''// ==UserScript==
// @name BrowseIt YouTube Shorts Cleaner
// @namespace browseit.local
// @version 1.0.0
// @description Oculta prateleiras e secções de YouTube Shorts.
// @match https://www.youtube.com/*
// @match https://m.youtube.com/*
// @run-at document-end
// @grant none
// ==/UserScript==
(function () {
  if (window.__browseitShortsCleaner) return;
  window.__browseitShortsCleaner = true;
  const css = document.createElement('style');
  css.textContent = `ytd-reel-shelf-renderer, ytd-reel-video-renderer, a[href^="/shorts/"] { display:none!important; }`;
  document.documentElement.appendChild(css);
  const clean = () => {
    document.querySelectorAll('ytd-rich-section-renderer').forEach(section => {
      if (section.querySelector('a[href^="/shorts/"]')) section.style.display = 'none';
    });
  };
  clean();
  new MutationObserver(clean).observe(document.documentElement, { childList:true, subtree:true });
})();''',
  ),
  _BuiltinExtension(
    id: 'browseit-youtube-speed-control',
    name: 'Controlo rápido de velocidade',
    description: 'Botão flutuante para alternar a velocidade do vídeo entre 1× e 2×.',
    siteLabel: 'YouTube',
    icon: 'speed',
    source: r'''// ==UserScript==
// @name BrowseIt YouTube Speed Control
// @namespace browseit.local
// @version 1.0.0
// @description Botão para alternar a velocidade de reprodução dos vídeos.
// @match https://www.youtube.com/*
// @match https://m.youtube.com/*
// @run-at document-end
// @grant none
// ==/UserScript==
(function () {
  if (document.getElementById('browseit-speed-toggle')) return;
  const speeds = [1, 1.25, 1.5, 1.75, 2];
  let index = 0;
  const button = document.createElement('button');
  button.id = 'browseit-speed-toggle';
  button.type = 'button';
  button.textContent = '1×';
  button.style.cssText = 'position:fixed!important;right:16px!important;bottom:84px!important;z-index:2147483647!important;padding:10px 13px!important;border:0!important;border-radius:999px!important;background:#202124!important;color:#fff!important;font:600 13px sans-serif!important;box-shadow:0 3px 14px #0006!important;';
  button.addEventListener('click', () => {
    index = (index + 1) % speeds.length;
    const video = document.querySelector('video');
    if (video) video.playbackRate = speeds[index];
    button.textContent = speeds[index] + '×';
  });
  document.body.appendChild(button);
})();''',
  ),
  _BuiltinExtension(
    id: 'browseit-wikipedia-reading-layout',
    name: 'Leitura confortável',
    description: 'Alarga a coluna do artigo e reduz elementos laterais na Wikipédia.',
    siteLabel: 'Wikipedia',
    icon: 'document',
    source: r'''// ==UserScript==
// @name BrowseIt Wikipedia Reading Layout
// @namespace browseit.local
// @version 1.0.0
// @description Ajusta a largura e a tipografia da área principal dos artigos da Wikipédia.
// @match https://*.wikipedia.org/wiki/*
// @run-at document-end
// @grant none
// ==/UserScript==
(function () {
  if (document.getElementById('browseit-wikipedia-reader')) return;
  const style = document.createElement('style');
  style.id = 'browseit-wikipedia-reader';
  style.textContent = `
    #content, #bodyContent, .mw-body { max-width: 980px!important; margin-left:auto!important; margin-right:auto!important; }
    #mw-panel, #right-navigation, #left-navigation, .vector-sidebar-container { display:none!important; }
    .mw-parser-output { font-size:1.08rem!important; line-height:1.75!important; }
    .mw-parser-output p { margin:0 0 1.05em!important; }
  `;
  document.documentElement.appendChild(style);
})();''',
  ),
];
