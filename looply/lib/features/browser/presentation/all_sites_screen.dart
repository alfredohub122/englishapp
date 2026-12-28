import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../../../shared/widgets/app_snackbar.dart';
import '../../../core/localization/app_localization.dart';
import '../../../core/models/app_models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_bar_surface.dart';
import '../navigation/browser_navigation.dart';
import '../../ai/presentation/ai_screen.dart';
import '../../../app/navigation/page_transitions.dart';
import '../../../shared/widgets/material_symbols.dart';
import '../../../shared/widgets/app_icon.dart';
import '../../../shared/dialogs/app_dialog.dart';
import '../../../shared/widgets/material_switch.dart';
import '../../../shared/widgets/category_pill.dart';
import '../../../shared/widgets/app_loader.dart';

import 'package:flutter/material.dart' as flutter_material show SnackBar;
String siteCategoryIcon(SiteCategory category) => switch (category) {
      SiteCategory.downloads => 'downloads',
      SiteCategory.social => 'comment',
      SiteCategory.entretenimento => 'video',
      SiteCategory.noticias => 'article',
      SiteCategory.destaque => 'search',
      SiteCategory.produtividade => 'document-text',
      SiteCategory.desenvolvimento => 'code',
      SiteCategory.ia => 'ai-models',
      SiteCategory.apostas => 'games',
      SiteCategory.compras => 'shopping-bag',
      SiteCategory.viagens => 'map-pin',
      SiteCategory.financas => 'analytics',
      SiteCategory.personalizados => 'folder',
    };

Color siteCategoryAccent(SiteCategory category) => switch (category) {
      SiteCategory.downloads => const Color(0xFF4C78E8),
      SiteCategory.social => const Color(0xFF35B45C),
      SiteCategory.entretenimento => const Color(0xFF8060D7),
      SiteCategory.noticias => const Color(0xFFC02E72),
      SiteCategory.destaque => const Color(0xFF4C78E8),
      SiteCategory.produtividade => const Color(0xFF269E9A),
      SiteCategory.desenvolvimento => const Color(0xFF4389D5),
      SiteCategory.ia => const Color(0xFF9566D8),
      SiteCategory.apostas => const Color(0xFF38A169),
      SiteCategory.compras => const Color(0xFFE38A32),
      SiteCategory.viagens => const Color(0xFF279DB7),
      SiteCategory.financas => const Color(0xFF37A36C),
      SiteCategory.personalizados => const Color(0xFF8792A2),
    };

class AllSitesScreen extends StatefulWidget {
  const AllSitesScreen({super.key});

  @override
  State<AllSitesScreen> createState() => _AllSitesScreenState();
}

class _AllSitesScreenState extends State<AllSitesScreen> {
  late Map<SiteCategory, List<QuickSite>> _groupedSites;
  late List<SiteCategory> _categories;
  final ScrollController _sitesScroll = ScrollController();
  final ScrollController _categoryScroll = ScrollController();
  final Map<SiteCategory, GlobalKey> _sectionKeys = <SiteCategory, GlobalKey>{};
  SiteCategory? _selectedCategory;

  @override
  void initState() {
    super.initState();
    _prepareSites();
    customSitesController.addListener(_onCustomSitesChanged);
  }

  @override
  void dispose() {
    customSitesController.removeListener(_onCustomSitesChanged);
    _sitesScroll.dispose();
    _categoryScroll.dispose();
    super.dispose();
  }

  void _prepareSites() {
    final grouped = <SiteCategory, List<QuickSite>>{};
    for (final site in allSites) {
      grouped.putIfAbsent(site.category, () => <QuickSite>[]).add(site);
    }
    for (final site in customSitesController.sites) {
      grouped.putIfAbsent(SiteCategory.personalizados, () => <QuickSite>[]).add(site);
    }
    _groupedSites = grouped;
    const preferredOrder = <SiteCategory>[
      SiteCategory.downloads, SiteCategory.social, SiteCategory.entretenimento,
      SiteCategory.noticias, SiteCategory.destaque, SiteCategory.produtividade,
      SiteCategory.desenvolvimento, SiteCategory.ia, SiteCategory.compras,
      SiteCategory.viagens, SiteCategory.financas, SiteCategory.apostas,
      SiteCategory.personalizados,
    ];
    _categories = preferredOrder.where(grouped.containsKey).toList(growable: false);
    for (final category in _categories) {
      _sectionKeys.putIfAbsent(category, GlobalKey.new);
    }
    _selectedCategory ??= _categories.isEmpty ? null : _categories.first;
  }

  void _onCustomSitesChanged() {
    if (!mounted) return;
    setState(_prepareSites);
  }

  Future<void> _selectCategory(SiteCategory category) async {
    setState(() => _selectedCategory = category);
    final target = _sectionKeys[category]?.currentContext;
    if (target != null) {
      await Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic, alignment: .02);
    }
  }

  void _scrollCategoryRail() {
    if (!_categoryScroll.hasClients) return;
    final max = _categoryScroll.position.maxScrollExtent;
    _categoryScroll.animateTo((_categoryScroll.offset + 150).clamp(0.0, max).toDouble(), duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
  }

  String _faviconUrl(QuickSite site) {
    final host = Uri.tryParse(site.url)?.host ?? '';
    return site.faviconUrl?.trim().isNotEmpty == true
        ? site.faviconUrl!.trim()
        : 'https://www.google.com/s2/favicons?domain=${Uri.encodeComponent(host)}&sz=128';
  }

  bool _isPinned(QuickSite site) => customSitesController.sites.any((entry) => Uri.tryParse(entry.url)?.host == Uri.tryParse(site.url)?.host);

  Future<void> _pinSite(QuickSite site) async {
    if (_isPinned(site)) {
      await customSitesController.remove(site.url);
      if (mounted) showBrowseItSnackbar(context, flutter_material.SnackBar(content: Text(appText('site_removed_home', context).replaceAll('{site}', site.name))));
      return;
    }
    await customSitesController.add(QuickSite(name: site.name, url: site.url, category: SiteCategory.personalizados, faviconUrl: _faviconUrl(site)));
    if (mounted) showBrowseItSnackbar(context, flutter_material.SnackBar(content: Text(appText('site_added_home', context).replaceAll('{site}', site.name))));
  }

  Future<void> _openAddSiteModal() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withOpacity(.40),
      sheetAnimationStyle: const AnimationStyle(duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 240)),
      builder: (sheetContext) => BrowseItModalSurface(
        backgroundColor: pillColor(sheetContext),
        safeArea: false,
        child: AnimatedPadding(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheetContext).bottom),
          child: const _AddCustomSiteSheet(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    return Scaffold(
      extendBodyBehindAppBar: false,
      backgroundColor: pageBg(context),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        flexibleSpace: const FrostedAppBarBackground(),
        forceMaterialTransparency: true,
        toolbarHeight: 62,
        automaticallyImplyLeading: false,
        leading: Padding(
          padding: const EdgeInsets.only(left: 8),
          child: Material(
            color: pillColor(context),
            shape: const CircleBorder(),
            child: IconButton(
              tooltip: appText('close', context),
              onPressed: () => Navigator.of(context).maybePop(),
              icon: AppSvgIcon('close', size: 20, color: text),
            ),
          ),
        ),
        title: Text(appText('all_sites', context)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Material(
              color: pillColor(context),
              shape: const CircleBorder(),
              child: IconButton(
                tooltip: appText('add_site', context),
                onPressed: _openAddSiteModal,
                icon: AppSvgIcon('plus', size: 22, color: text),
              ),
            ),
          ),
        ],
      ),
      body: FrostedAppBarBody(
            toolbarHeight: 62,
            bottomHeight: 0,
            child: Column(children: [
        SizedBox(
          height: 54,
          child: Stack(children: [
            ListView.separated(
              controller: _categoryScroll,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 7, 52, 7),
              itemCount: _categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final category = _categories[index];
                final selected = category == _selectedCategory;
                return BrowseItCategoryPill(
                  label: siteCategoryLabel(category),
                  icon: siteCategoryIcon(category),
                  iconColor: siteCategoryAccent(category),
                  outlined: true,
                  selected: selected,
                  onTap: () => _selectCategory(category),
                );
              },
            ),
            Positioned(right: 0, top: 0, bottom: 0, child: Container(width: 48, decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, colors: [pageBg(context).withOpacity(0), pageBg(context)])), child: IconButton(onPressed: _scrollCategoryRail, icon: AppSvgIcon('chevron-right', color: mutedText(context), size: 22)))),
          ]),
        ),
        Expanded(
          child: ListView.separated(
            controller: _sitesScroll,
            padding: const EdgeInsets.fromLTRB(16, 13, 16, 28),
            itemCount: _categories.length,
            separatorBuilder: (_, __) => const SizedBox(height: 24),
            itemBuilder: (context, index) {
              final category = _categories[index];
              return _CategorySection(
                key: _sectionKeys[category],
                category: category,
                sites: _groupedSites[category]!,
                isPinned: _isPinned,
                onPin: _pinSite,
                onOpen: (site) { if (site.url == 'browseit://ai') { Navigator.of(context).push<void>(BrowseItSlideUpRoute<void>(builder: (_) => const BrowseItAiScreen())); } else { openOrbitTab(context, site.url, title: site.name); } },
              );
            },
          ),
        ),
      ])
          ),
    );
  }
}

class _CategorySection extends StatelessWidget {
  const _CategorySection({super.key, required this.category, required this.sites, required this.isPinned, required this.onPin, required this.onOpen});
  final SiteCategory category;
  final List<QuickSite> sites;
  final bool Function(QuickSite) isPinned;
  final ValueChanged<QuickSite> onPin;
  final ValueChanged<QuickSite> onOpen;

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(2, 0, 2, 12),
        child: Row(
          children: [
            AppSvgIcon(
              siteCategoryIcon(category),
              size: 20,
              color: siteCategoryAccent(category),
            ),
            const SizedBox(width: 9),
            Text(
              siteCategoryLabel(category),
              style: TextStyle(color: text, fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
      LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth < 350 ? 1 : 2;
          return GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: sites.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: 9,
              mainAxisSpacing: 10,
              mainAxisExtent: 58,
            ),
            itemBuilder: (context, index) {
              final site = sites[index];
          final host = Uri.tryParse(site.url)?.host ?? '';
          final asset = faviconAssetForUrl(site.url);
          return Material(
            color: settingsCardColor(context),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => onOpen(site),
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7), child: Row(children: [
                ClipOval(child: Container(width: 34, height: 34, color: pillColor(context), alignment: Alignment.center, child: site.url == 'browseit://ai'
                  ? const AppSvgIcon('ai-models', size: 21)
                  : site.iconBase64 != null
                  ? Image.memory(base64Decode(site.iconBase64!), fit: BoxFit.cover, errorBuilder: (_, __, ___) => _siteFallback(context, site))
                  : Image.asset(asset, fit: BoxFit.contain, errorBuilder: (_, __, ___) => Image.network('https://www.google.com/s2/favicons?domain=${Uri.encodeComponent(host)}&sz=128', fit: BoxFit.contain, errorBuilder: (_, __, ___) => _siteFallback(context, site))))),
                const SizedBox(width: 9),
                Expanded(child: Text(site.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: text, fontSize: 14.2, fontWeight: FontWeight.w500, height: 1.12))),
                GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => onPin(site), child: Padding(padding: const EdgeInsets.all(5), child: AppSvgIcon(isPinned(site) ? 'check' : 'plus', size: 22, color: isPinned(site) ? accentColor(context) : mutedText(context)))),
              ])),
            ),
          );
            },
          );
        },
      ),
    ]);
  }

  Widget _siteFallback(BuildContext context, QuickSite site) => Text(site.name.isEmpty ? '?' : site.name.substring(0, 1).toUpperCase(), style: TextStyle(color: mainText(context), fontWeight: FontWeight.w700, fontSize: 16));
}


class _AddCustomSiteSheet extends StatefulWidget {
  const _AddCustomSiteSheet();

  @override
  State<_AddCustomSiteSheet> createState() => _AddCustomSiteSheetState();
}

class _AddCustomSiteSheetState extends State<_AddCustomSiteSheet> {
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  final ImagePicker _imagePicker = ImagePicker();
  bool _automaticName = true;
  bool _automaticFavicon = true;
  bool _saving = false;
  Uint8List? _pickedIcon;
  String? _error;

  @override
  void dispose() {
    _urlController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickIcon() async {
    try {
      final image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 256,
        maxHeight: 256,
        imageQuality: 88,
      );
      if (image == null) return;
      final bytes = await image.readAsBytes();
      if (!mounted) return;
      setState(() {
        _pickedIcon = bytes;
        _automaticFavicon = false;
        _error = null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = appText('gallery_open_failed', context));
    }
  }

  Uri? _normaliseUri() {
    var input = _urlController.text.trim();
    if (input.isEmpty) return null;
    if (!input.contains('://')) input = 'https://$input';
    final uri = Uri.tryParse(input);
    if (uri == null || uri.host.isEmpty || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return null;
    }
    return uri;
  }

  Future<String> _discoverName(Uri uri) async {
    try {
      final response = await http.get(
        uri,
        headers: const {'User-Agent': 'Mozilla/5.0 (compatible; BrowseIt/1.0)'},
      ).timeout(const Duration(seconds: 5));
      if (response.statusCode >= 200 && response.statusCode < 400) {
        final html = utf8.decode(response.bodyBytes, allowMalformed: true);
        final title = RegExp(
          r'<title[^>]*>(.*?)</title>',
          caseSensitive: false,
          dotAll: true,
        ).firstMatch(html)?.group(1);
        if (title != null) {
          final cleaned = _decodeBasicHtml(title.replaceAll(RegExp(r'<[^>]*>'), ' '));
          if (cleaned.isNotEmpty) return cleaned;
        }
      }
    } catch (_) {
      // A extração do título é opcional; o domínio serve de alternativa.
    }

    final parts = uri.host.replaceFirst(RegExp(r'^www\.'), '').split('.');
    final index = parts.length >= 3 && parts[parts.length - 2].length <= 3
        ? parts.length - 3
        : parts.length - 2;
    final hostName = parts[index.clamp(0, parts.length - 1).toInt()];
    if (hostName.isEmpty) return uri.host;
    return hostName[0].toUpperCase() + hostName.substring(1);
  }

  String _decodeBasicHtml(String value) => value
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  Future<void> _saveSite() async {
    final uri = _normaliseUri();
    if (uri == null) {
      setState(() => _error = appText('valid_http_url', context));
      return;
    }
    if (!_automaticName && _nameController.text.trim().isEmpty) {
      setState(() => _error = appText('site_name_required', context));
      return;
    }
    if (!_automaticFavicon && _pickedIcon == null) {
      setState(() => _error = appText('site_icon_required', context));
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final name = _automaticName
          ? await _discoverName(uri)
          : _nameController.text.trim();
      final host = uri.host;
      final site = QuickSite(
        name: name,
        url: uri.toString(),
        category: SiteCategory.personalizados,
        iconBase64: _automaticFavicon ? null : base64Encode(_pickedIcon!),
        faviconUrl: _automaticFavicon
            ? 'https://www.google.com/s2/favicons?domain=${Uri.encodeComponent(host)}&sz=128'
            : null,
      );
      await customSitesController.add(site);
      if (!mounted) return;
      Navigator.of(context).pop();
      showBrowseItSnackbar(context, 
        flutter_material.SnackBar(content: Text(appText('add_site_success', context).replaceAll('{name}', name))),
      );
    } catch (_) {
      if (mounted) setState(() => _error = appText('save_site_failed', context));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // Decoração de input "não material": fundo preenchido, sem contorno
  // visível em nenhum estado (normal, focado, erro), cantos arredondados
  // e o prefixIcon alinhado ao mesmo tamanho dos restantes ícones do
  // sheet (20), em vez do tamanho default gigante do AppMaterialIcon.
  InputDecoration _inputDecoration(BuildContext context, {required String label, String? hint, required IconData icon}) {
    final muted = mutedText(context);
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Padding(
        padding: const EdgeInsets.only(left: 2),
        child: AppMaterialIcon(icon, size: 20, color: muted),
      ),
      filled: true,
      fillColor: settingsCardColor(context),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      labelStyle: TextStyle(color: muted, fontSize: 13),
      hintStyle: TextStyle(color: muted.withOpacity(.6), fontSize: 13),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    final accent = accentColor(context);
    final panel = pillColor(context);

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .9),
      color: panel,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 34,
              height: 4,
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(color: muted.withOpacity(.45), borderRadius: BorderRadius.circular(99)),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(appText('add_site', context), style: TextStyle(color: text, fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
              TextField(
                controller: _urlController,
                textDirection: TextDirection.ltr,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.next,
                style: TextStyle(color: text, fontSize: 14),
                decoration: _inputDecoration(context, label: appText('site_url', context), hint: 'https://exemplo.com', icon: AppIcons.link),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(appText('auto_site_name', context), style: TextStyle(color: text, fontSize: 13, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 3),
                    Text(appText('auto_site_name_help', context), style: TextStyle(color: muted, fontSize: 11)),
                  ])),
                  M3ExpressiveSwitch(value: _automaticName, onChanged: (value) => setState(() => _automaticName = value)),
                ]),
              ),
              if (!_automaticName) ...[
                const SizedBox(height: 4),
                TextField(
                  controller: _nameController,
                  textInputAction: TextInputAction.done,
                  style: TextStyle(color: text, fontSize: 14),
                  decoration: _inputDecoration(context, label: appText('site_name', context), icon: AppIcons.pencilSimple),
                ),
              ],
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: Text(appText('site_icon', context), style: TextStyle(color: text, fontWeight: FontWeight.w700, fontSize: 13))),
                PopupMenuButton<String>(
                  tooltip: appText('icon_options', context),
                  color: popupSurfaceColor(context),
                  surfaceTintColor: Colors.transparent,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                  onSelected: (value) {
                    if (value == 'favicon') {
                      setState(() { _automaticFavicon = true; _pickedIcon = null; });
                    } else {
                      setState(() => _automaticFavicon = false);
                      _pickIcon();
                    }
                  },
                  itemBuilder: (menuContext) => [
                    PopupMenuItem(value: 'favicon', child: Row(children: [AppSvgIcon('global', size: 20, color: mainText(menuContext)), const SizedBox(width: 10), Text(appText('load_site_favicon', menuContext))])),
                    PopupMenuItem(value: 'upload', child: Row(children: [AppSvgIcon('upload', size: 20, color: mainText(menuContext)), const SizedBox(width: 10), Text(appText('upload_icon_device', menuContext))])),
                  ],
                  child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(20)), child: Row(mainAxisSize: MainAxisSize.min, children: [Text(_automaticFavicon ? 'Favicon' : appText('custom_icon', context), style: TextStyle(color: text, fontSize: 11.5, fontWeight: FontWeight.w600)), const SizedBox(width: 5), AppSvgIcon('chevron-down', size: 18, color: muted)])),
                ),
              ]),
              if (_pickedIcon != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.memory(_pickedIcon!, width: 48, height: 48, fit: BoxFit.contain),
                    ),
                    const SizedBox(width: 9),
                    Text(appText('selected_icon', context), style: TextStyle(color: muted, fontSize: 12)),
                  ]),
                ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
              ],
            ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: SizedBox(height: 48, child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFFDCE5), foregroundColor: const Color(0xFFB4234D), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                  onPressed: _saving ? null : () => Navigator.of(context).pop(),
                  child: Text(appText('cancel', context), style: const TextStyle(fontWeight: FontWeight.w700)),
                )),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(height: 48, child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: mainText(context), foregroundColor: pageBg(context), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                  onPressed: _saving ? null : _saveSite,
                  child: _saving
                      ? SizedBox(width: 18, height: 18, child: BrowseItLoader(size: 18, strokeWidth: 2, color: pageBg(context)))
                      : Text(appText('add', context), style: const TextStyle(fontWeight: FontWeight.w700)),
                )),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}