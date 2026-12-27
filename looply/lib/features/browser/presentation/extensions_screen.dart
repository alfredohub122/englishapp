import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import '../../../shared/widgets/app_snackbar.dart';
import '../../../core/localization/app_localization.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_bar_surface.dart';
import '../../../shared/widgets/app_icon.dart';
import '../../../shared/widgets/library_search_field.dart';
import '../../../shared/dialogs/app_dialog.dart';
import '../../../shared/widgets/app_loader.dart';
import '../../../shared/widgets/material_switch.dart';
import '../navigation/browser_navigation.dart';

import 'package:flutter/material.dart' as flutter_material show SnackBar;
class ExtensionsScreen extends StatefulWidget {
  const ExtensionsScreen({super.key});

  @override
  State<ExtensionsScreen> createState() => _ExtensionsScreenState();
}

class _ExtensionsScreenState extends State<ExtensionsScreen> {
  static const MethodChannel _native = MethodChannel('looply/native_extensions');
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final GlobalKey _infoButtonKey = GlobalKey();
  final List<_UserScriptListing> _results = <_UserScriptListing>[];
  List<Map<String, dynamic>> _installed = <Map<String, dynamic>>[];
  bool _searching = false;
  bool _loadingInstalled = true;
  bool _searchActive = false;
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
    _searchFocusNode.dispose();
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

  void _openSearch() {
    setState(() => _searchActive = true);
    _searchFocusNode.requestFocus();
  }

  void _closeSearch() {
    _searchFocusNode.unfocus();
    _searchController.clear();
    setState(() {
      _searchActive = false;
      _results.clear();
      _searchError = null;
    });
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
          name: (map['name'] ?? appText('extension_script_unnamed', context)).toString(),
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
      setState(() => _searchError = appText('extension_store_failed', context));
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
      _showMessage(appText('extension_url_https_required', context));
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
        throw Exception(appText('extension_script_http_failed', context).replaceAll('{code}', response.statusCode.toString()));
      }
      final finalUri = response.request?.url ?? uri;
      if (finalUri.scheme != 'https') {
        throw Exception(appText('extension_https_redirect', context));
      }
      final source = response.body;
      if (utf8.encode(source).length > 2 * 1024 * 1024) {
        throw Exception(appText('extension_script_too_large', context));
      }
      if (!source.contains('==UserScript==') || !source.contains('==/UserScript==')) {
        throw Exception(appText('extension_invalid_userscript', context));
      }
      await _native.invokeMapMethod<String, dynamic>('install', <String, dynamic>{
        'id': id,
        'name': name,
        'description': description,
        'sourceUrl': finalUri.toString(),
        'sourceCode': source,
      });
      await _loadInstalled();
      _showMessage(appText('extension_script_installed', context));
    } on PlatformException catch (error) {
      _showMessage(error.message ?? appText('extension_script_install_failed', context));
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
      _showMessage(appText('extension_extension_installed', context));
    } on PlatformException catch (error) {
      _showMessage(error.message ?? appText('extension_install_failed', context));
    } catch (_) {
      _showMessage(appText('extension_install_failed', context));
    } finally {
      if (mounted) setState(() => _workingId = null);
    }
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
      builder: (sheetContext) => BrowseItModalSheet(
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 2, 20, 18 + MediaQuery.viewInsetsOf(sheetContext).bottom),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(appText('extension_add_url', context), style: TextStyle(color: mainText(sheetContext), fontSize: 19, fontWeight: FontWeight.w700)),
              const SizedBox(height: 14),
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(hintText: 'https://site.com/script.user.js', labelText: 'URL do UserScript'),
                onSubmitted: (value) => Navigator.of(sheetContext).pop(value.trim()),
              ),
              const SizedBox(height: 18),
              Row(children: [
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: mainText(sheetContext),
                        side: BorderSide(color: lineColor(sheetContext)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text(appText('cancel', sheetContext), style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: FilledButton(
                      onPressed: () => Navigator.of(sheetContext).pop(controller.text.trim()),
                      style: FilledButton.styleFrom(
                        backgroundColor: mainText(sheetContext),
                        foregroundColor: pageBg(sheetContext),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text(appText('continue', sheetContext), style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ),
                ),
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
      title: appText('install_script_title', context),
      content: Text(appText('extension_install_confirmation', context).replaceAll('{name}', name).replaceAll('{host}', host)),
      actions: <LooplyDialogAction<bool>>[
        LooplyDialogAction<bool>(label: appText('cancel', context), value: false),
        LooplyDialogAction<bool>(label: appText('install', context), value: true, isPrimary: true),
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
      _showMessage(appText('extension_apply_next_page', context));
    } catch (_) {
      _showMessage(appText('extension_script_update_failed', context));
    }
  }

  Future<void> _removeInstalled(Map<String, dynamic> item) async {
    final id = item['id']?.toString() ?? '';
    final confirmed = await showLooplyDialog<bool>(
      context: context,
      title: appText('extension_remove_script_title', context),
      content: Text(appText('extension_remove_script_body', context).replaceAll('{name}', item['name']?.toString() ?? 'Script')),
      actions: <LooplyDialogAction<bool>>[
        LooplyDialogAction<bool>(label: appText('cancel', context), value: false),
        LooplyDialogAction<bool>(label: appText('remove', context), value: true, isPrimary: true, isDestructive: true),
      ],
    );
    if (confirmed != true) return;
    try {
      await _native.invokeMethod<bool>('remove', <String, dynamic>{'id': id});
      await _loadInstalled();
      _showMessage(appText('extension_script_removed', context));
    } catch (_) {
      _showMessage(appText('extension_remove_script_failed', context));
    }
  }

  Future<void> _showExtensionsInfo() async {
    final anchorContext = _infoButtonKey.currentContext;
    if (anchorContext == null || !mounted) return;
    final anchor = anchorContext.findRenderObject();
    final overlay = Overlay.of(context).context.findRenderObject();
    if (anchor is! RenderBox || overlay is! RenderBox) return;

    final topLeft = anchor.localToGlobal(Offset.zero, ancestor: overlay);
    final bottomRight = anchor.localToGlobal(anchor.size.bottomRight(Offset.zero), ancestor: overlay);
    final position = RelativeRect.fromRect(
      Rect.fromPoints(topLeft, bottomRight),
      Offset.zero & overlay.size,
    );

    await showMenu<void>(
      context: context,
      position: position,
      color: popupSurfaceColor(context),
      elevation: 12,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: lineColor(context).withOpacity(.55)),
      ),
      items: <PopupMenuEntry<void>>[
        PopupMenuItem<void>(
          enabled: false,
          padding: EdgeInsets.zero,
          height: 0,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(15, 13, 15, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    AppSvgIcon('info', size: 24, color: mutedText(context)),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        appText('extension_about', context),
                        style: TextStyle(color: mainText(context), fontSize: 14, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  Text(
                    appText('extension_install_info', context),
                    style: TextStyle(color: mutedText(context), fontSize: 12, height: 1.45),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    showBrowseItSnackbar(context, flutter_material.SnackBar(content: Text(message)));
  }

  void _showBuiltinDetails(_BuiltinExtension extension) {
    final installed = _isInstalled(extension.id);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
      showDragHandle: false,
      sheetAnimationStyle: const AnimationStyle(duration: Duration(milliseconds: 320), reverseDuration: Duration(milliseconds: 230)),
      builder: (sheetContext) => BrowseItModalSheet(
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(21, 2, 21, 24),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(width: 48, height: 48, decoration: BoxDecoration(color: extension.color, shape: BoxShape.circle), child: Center(child: AppSvgIcon(extension.icon, size: 25, color: Colors.white))),
              const SizedBox(width: 13),
              Expanded(child: Text(_builtinExtensionName(extension, sheetContext), style: TextStyle(color: mainText(sheetContext), fontSize: 18, fontWeight: FontWeight.w700))),
            ]),
            const SizedBox(height: 15),
            Text(_builtinExtensionDescription(extension, sheetContext), style: TextStyle(color: mainText(sheetContext), fontSize: 13.5, height: 1.5)),
            const SizedBox(height: 10),
            Text(appText('extension_compatibility', sheetContext).replaceAll('{site}', extension.siteLabel), style: TextStyle(color: mutedText(sheetContext), fontSize: 11.5)),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: mainText(context),
                      side: BorderSide(color: lineColor(context)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(appText('cancel', sheetContext), style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: installed
                      ? FilledButton(
                          onPressed: () async {
                            Navigator.pop(sheetContext);
                            await _removeInstalled(_installed.firstWhere((item) => item['id']?.toString() == extension.id));
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFFFDCE5),
                            foregroundColor: const Color(0xFFB4234D),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: Text(appText('remove', context), style: TextStyle(fontWeight: FontWeight.w700)),
                        )
                      : FilledButton(
                          onPressed: () {
                            Navigator.pop(sheetContext);
                            _installBuiltin(extension);
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: mainText(context),
                            foregroundColor: pageBg(context),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: Text(appText('install', context), style: TextStyle(fontWeight: FontWeight.w700)),
                        ),
                ),
              ),
            ]),
          ]),
          ),
        ),
      ),
    );
  }

  void _showInstalledDetails(Map<String, dynamic> item) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      showDragHandle: false,
      sheetAnimationStyle: const AnimationStyle(duration: Duration(milliseconds: 320), reverseDuration: Duration(milliseconds: 230)),
      builder: (sheetContext) => BrowseItModalSheet(
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 22),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item['name']?.toString() ?? 'Extensão', style: TextStyle(color: mainText(sheetContext), fontSize: 19, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              Text(item['description']?.toString().trim().isNotEmpty == true ? item['description'].toString() : appText('extension_no_description', context), style: TextStyle(color: mutedText(sheetContext), fontSize: 13, height: 1.45)),
              const SizedBox(height: 20),
              Row(children: [
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: mainText(sheetContext),
                        side: BorderSide(color: lineColor(sheetContext)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text(appText('cancel', sheetContext), style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: FilledButton(
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        _removeInstalled(item);
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFFFDCE5),
                        foregroundColor: const Color(0xFFB4234D),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text(appText('remove', context), style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }

  void _showListingDetails(_UserScriptListing item) {
    final installed = _isInstalled('greasyfork-${item.id}');
    final working = _workingId == 'greasyfork-${item.id}';
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      showDragHandle: false,
      sheetAnimationStyle: const AnimationStyle(duration: Duration(milliseconds: 320), reverseDuration: Duration(milliseconds: 230)),
      builder: (sheetContext) => BrowseItModalSheet(
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item.name, style: TextStyle(color: mainText(context), fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              Text(item.description.isEmpty ? appText('extension_no_description', context) : item.description, style: TextStyle(color: mutedText(context), fontSize: 13, height: 1.45)),
              const SizedBox(height: 12),
              Text(appText('installations_count', context).replaceAll('{count}', item.totalInstalls.toString()), style: TextStyle(color: mutedText(context), fontSize: 11)),
              const SizedBox(height: 20),
              Row(children: [
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: mainText(context),
                        side: BorderSide(color: lineColor(context)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text(appText('cancel', sheetContext), style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: FilledButton(
                      onPressed: installed || working ? null : () { Navigator.pop(sheetContext); _installListing(item); },
                      style: FilledButton.styleFrom(
                        backgroundColor: mainText(context),
                        foregroundColor: pageBg(context),
                        disabledBackgroundColor: mutedText(context).withOpacity(.2),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text(
                        installed ? appText('installed', context) : working ? appText('extension_installing', context) : appText('install', context),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bg = pageBg(context);
    final dark = Theme.of(context).brightness == Brightness.dark;

    return PopScope<void>(
      canPop: !_searchActive,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _closeSearch();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
          statusBarColor: pageBg(context),
          statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
          systemNavigationBarDividerColor: Colors.transparent,
          systemNavigationBarContrastEnforced: false,
        ),
        child: Scaffold(
          backgroundColor: bg,
          body: SafeArea(
            top: false,
            bottom: true,
            child: CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                _ExtensionsSliverAppBar(
                  searchActive: _searchActive,
                  searchController: _searchController,
                  searchFocusNode: _searchFocusNode,
                  searching: _searching,
                  onBack: () => _searchActive ? _closeSearch() : Navigator.of(context).maybePop(),
                  onOpenSearch: _openSearch,
                  onCloseSearch: _closeSearch,
                  onSubmitSearch: _search,
                  onAddByUrl: _promptImportByUrl,
                  infoButtonKey: _infoButtonKey,
                  onShowInfo: _showExtensionsInfo,
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                  sliver: SliverList.list(children: [
                    if (!_searchActive) ...[
                      const SizedBox(height: 8),
                      _ExtensionsSection(
                        title: appText('installed_extensions', context),
                        trailing: '${_installed.length}',
                        children: _loadingInstalled
                            ? [const Padding(padding: EdgeInsets.all(16), child: Center(child: BrowseItLoader(size: 32, strokeWidth: 3)))]
                            : _installed.isEmpty
                                ? [_EmptyExtensionsRow(onImport: _promptImportByUrl)]
                                : [for (final item in _installed) _InstalledRow(item: item, onTap: () => _showInstalledDetails(item), onToggle: (value) => _toggleInstalled(item, value), onRemove: () => _removeInstalled(item))],
                      ),
                      const SizedBox(height: 18),
                      _ExtensionsSection(
                        title: appText('included_in_browseit', context),
                        trailing: appText('add_by_url', context),
                        onTrailing: _promptImportByUrl,
                        children: [for (final extension in _builtinExtensions) _BuiltinRow(extension: extension, installed: _isInstalled(extension.id), working: _workingId == extension.id, onTap: () => _showBuiltinDetails(extension), onInstall: () => _installBuiltin(extension))],
                      ),
                    ],
                    if (_searchActive) ...[
                      const SizedBox(height: 4),
                      if (_searchError != null)
                        Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(_searchError!, style: TextStyle(color: mutedText(context), fontSize: 12)))
                      else if (_searching)
                        const Padding(padding: EdgeInsets.all(18), child: Center(child: BrowseItLoader(size: 32, strokeWidth: 3)))
                      else if (_results.isEmpty)
                        Padding(padding: const EdgeInsets.symmetric(vertical: 18), child: Center(child: Text(appText('userscript_store_hint', context), style: TextStyle(color: mutedText(context), fontSize: 12.5))))
                      else
                        _ExtensionsSection(
                          title: appText('store_results', context),
                          trailing: '${_results.length}',
                          children: [for (final item in _results) _ListingRow(item: item, installed: _isInstalled('greasyfork-${item.id}'), working: _workingId == 'greasyfork-${item.id}', onTap: () => _showListingDetails(item))],
                        ),
                    ],
                  ]),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// AppBar 100% idêntica à de downloads_screen.dart / history_screen.dart:
// mesmo SliverAppBar, mesmo LibrarySearchField, mesmo AnimatedSwitcher.
class _ExtensionsSliverAppBar extends StatelessWidget {
  const _ExtensionsSliverAppBar({
    required this.searchActive,
    required this.searchController,
    required this.searchFocusNode,
    required this.searching,
    required this.onBack,
    required this.onOpenSearch,
    required this.onCloseSearch,
    required this.onSubmitSearch,
    required this.onAddByUrl,
    required this.infoButtonKey,
    required this.onShowInfo,
  });

  final bool searchActive;
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final bool searching;
  final VoidCallback onBack;
  final VoidCallback onOpenSearch;
  final VoidCallback onCloseSearch;
  final ValueChanged<String> onSubmitSearch;
  final VoidCallback onAddByUrl;
  final GlobalKey infoButtonKey;
  final VoidCallback onShowInfo;

  @override
  Widget build(BuildContext context) {
    final bg = pageBg(context);
    final text = mainText(context);

    return SliverAppBar(
      flexibleSpace: const FrostedAppBarBackground(),
      forceMaterialTransparency: true,
      pinned: true,
      floating: false,
      snap: false,
      primary: true,
      toolbarHeight: 64,
      titleSpacing: NavigationToolbar.kMiddleSpacing,
      backgroundColor: Colors.transparent,
      foregroundColor: text,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      automaticallyImplyLeading: false,
      leading: searchActive
          ? null
          : _ExtensionsIconButton(
              tooltip: appText('back_tooltip', context),
              icon: 'back',
              onTap: onBack,
            ),
      title: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SizeTransition(sizeFactor: animation, axis: Axis.horizontal, axisAlignment: -1, child: child),
        ),
        child: searchActive
            ? LibrarySearchField(
                key: const ValueKey<String>('search-field'),
                controller: searchController,
                focusNode: searchFocusNode,
                onBack: onCloseSearch,
                hintText: appText('search_userscripts', context),
                onSubmitted: onSubmitSearch,
              )
            : Text(
                appText('extensions_title', context),
                key: const ValueKey<String>('title'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: text, fontSize: 22, fontWeight: FontWeight.w500),
              ),
      ),
      actions: searchActive
          ? [
              if (searching)
                const Padding(padding: EdgeInsets.all(18), child: SizedBox(width: 18, height: 18, child: BrowseItLoader(size: 18, strokeWidth: 2)))
              else
                _ExtensionsIconButton(tooltip: appText('search_action', context), icon: 'search', onTap: () => onSubmitSearch(searchController.text)),
              const SizedBox(width: 4),
            ]
          : [
              _ExtensionsIconButton(key: infoButtonKey, tooltip: appText('extensions', context), icon: 'info', onTap: onShowInfo),
              _ExtensionsIconButton(tooltip: appText('search_userscripts', context), icon: 'search', onTap: onOpenSearch),
              const SizedBox(width: 4),
            ],
    );
  }
}

class _ExtensionsIconButton extends StatelessWidget {
  const _ExtensionsIconButton({super.key, required this.tooltip, required this.icon, required this.onTap});
  final String tooltip;
  final String icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        icon: AppSvgIcon(icon, color: mainText(context), size: 23),
        splashRadius: 22,
        style: IconButton.styleFrom(backgroundColor: Colors.transparent, highlightColor: Colors.transparent, padding: EdgeInsets.zero),
      );
}

// Seção sem M3ESegmentedColumn: Container + Column manuais com divisores
// de ponta a ponta, no mesmo padrão de settings_screen.dart.
class _ExtensionsSection extends StatelessWidget {
  const _ExtensionsSection({required this.title, required this.children, this.trailing, this.onTrailing});

  final String title;
  final List<Widget> children;
  final String? trailing;
  final VoidCallback? onTrailing;

  @override
  Widget build(BuildContext context) {
    final muted = mutedText(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 9),
          child: Row(children: [
            Expanded(child: Text(title, style: TextStyle(color: muted, fontSize: 12.5, fontWeight: FontWeight.w700, letterSpacing: .15))),
            if (trailing != null)
              GestureDetector(
                onTap: onTrailing,
                child: Text(trailing!, style: TextStyle(color: onTrailing == null ? muted : accentColor(context), fontSize: 12, fontWeight: onTrailing == null ? FontWeight.w500 : FontWeight.w700)),
              ),
          ]),
        ),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: settingsCardColor(context),
            borderRadius: BorderRadius.circular(34),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) Container(height: 2, color: pageBg(context)),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// Linha compacta de scripts instalados: o nome abre os detalhes, enquanto
// switch e remover ficam acessíveis sem repetir a descrição no cartão.
class _InstalledRow extends StatelessWidget {
  const _InstalledRow({required this.item, required this.onTap, required this.onToggle, required this.onRemove});
  final Map<String, dynamic> item;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggle;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final name = item['name']?.toString() ?? 'Script';
    final enabled = item['enabled'] == true;
    final text = mainText(context);

    return SizedBox(
      width: double.infinity,
      child: InkWell(
        onTap: onTap,
        canRequestFocus: false,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 58),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: pillColor(context), shape: BoxShape.circle),
                alignment: Alignment.center,
                child: AppSvgIcon('extensions', size: 18, color: text),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: text, fontSize: 13.5, fontWeight: FontWeight.w600)),
                ]),
              ),
              const SizedBox(width: 6),
              M3ExpressiveSwitch(value: enabled, onChanged: onToggle),
              GestureDetector(onTap: onRemove, child: const Padding(padding: EdgeInsets.all(8), child: AppSvgIcon('trash', color: Color(0xFFE44848), size: 18))),
            ]),
          ),
        ),
      ),
    );
  }
}

// Linha de extensão incluída no BrowseIt. Ícone colorido agora SEMPRE
// em container circular (shape: BoxShape.circle), em vez do quadrado
// arredondado anterior.

String _builtinExtensionName(_BuiltinExtension extension, BuildContext context) => switch (extension.id) {
  'browseit-night-toggle' => appText('extension_night_name', context),
  'browseit-youtube-shorts-cleaner' => appText('extension_shorts_name', context),
  'browseit-youtube-speed-control' => appText('extension_speed_name', context),
  _ => extension.name,
};

String _builtinExtensionDescription(_BuiltinExtension extension, BuildContext context) => switch (extension.id) {
  'browseit-night-toggle' => appText('extension_night_description', context),
  'browseit-youtube-shorts-cleaner' => appText('extension_shorts_description', context),
  'browseit-youtube-speed-control' => appText('extension_speed_description', context),
  _ => extension.description,
};

class _BuiltinRow extends StatelessWidget {
  const _BuiltinRow({required this.extension, required this.installed, required this.working, required this.onTap, required this.onInstall});
  final _BuiltinExtension extension;
  final bool installed;
  final bool working;
  final VoidCallback onTap;
  final VoidCallback onInstall;

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);

    return SizedBox(
      width: double.infinity,
      child: InkWell(
        onTap: onTap,
        canRequestFocus: false,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: extension.color, shape: BoxShape.circle),
                child: Center(child: AppSvgIcon(extension.icon, color: Colors.white, size: 20)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(_builtinExtensionName(extension, context), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: text, fontSize: 13.5, fontWeight: FontWeight.w600)),
                ]),
              ),
              const SizedBox(width: 8),
              if (working)
                const BrowseItLoader(size: 18, strokeWidth: 2)
              else
                TextButton(
                  onPressed: installed ? null : onInstall,
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7)),
                  child: Text(installed ? appText('installed', context) : working ? appText('extension_installing', context) : appText('install', context), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

// Linha compacta de resultado da loja: sem badge de ícone genérico,
// só o nome, o número de instalações e um indicador de estado à direita.
class _ListingRow extends StatelessWidget {
  const _ListingRow({required this.item, required this.installed, required this.working, required this.onTap});
  final _UserScriptListing item;
  final bool installed;
  final bool working;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);

    return SizedBox(
      width: double.infinity,
      child: InkWell(
        onTap: onTap,
        canRequestFocus: false,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 58),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: text, fontSize: 13.5, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 3),
                  Text(appText('installations_count', context).replaceAll('{count}', item.totalInstalls.toString()), style: TextStyle(color: muted, fontSize: 10.5)),
                ]),
              ),
              const SizedBox(width: 8),
              if (working)
                const BrowseItLoader(size: 16, strokeWidth: 2)
              else
                AppSvgIcon(installed ? 'check' : 'chevron-right', color: installed ? const Color(0xFF23956F) : muted, size: 18),
            ]),
          ),
        ),
      ),
    );
  }
}

class _EmptyExtensionsRow extends StatelessWidget {
  const _EmptyExtensionsRow({required this.onImport});
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(children: [
          Expanded(child: Text(appText('no_installed_scripts', context), style: TextStyle(color: mutedText(context), fontSize: 12))),
          TextButton(onPressed: onImport, child: Text(appText('add', context))),
        ]),
      );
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

class _BuiltinExtension {
  const _BuiltinExtension({
    required this.id,
    required this.name,
    required this.description,
    required this.siteLabel,
    required this.icon,
    required this.color,
    required this.source,
  });

  final String id;
  final String name;
  final String description;
  final String siteLabel;
  final String icon;
  final Color color;
  final String source;
}

const List<_BuiltinExtension> _builtinExtensions = <_BuiltinExtension>[
  _BuiltinExtension(
    id: 'browseit-night-toggle',
    name: 'Modo escuro com botão',
    description: 'Adiciona um botão discreto para alternar uma aparência escura em páginas compatíveis.',
    siteLabel: 'Vários sites',
    icon: 'theme',
    color: Color(0xFF4F6598),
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
    color: Color(0xFFB2586F),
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
    color: Color(0xFFA8793F),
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
    color: Color(0xFF3F8572),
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