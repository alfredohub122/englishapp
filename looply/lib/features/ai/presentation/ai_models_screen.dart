import 'dart:async';

import 'package:flutter/services.dart';
import 'package:m3e_segmented_list/m3e_segmented_list.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/app_snackbar.dart';
import '../services/local_ai_models_service.dart';
import '../../../core/notifications/notification_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_bar_surface.dart';
import '../../../core/localization/app_localization.dart';
import '../../../shared/widgets/app_icon.dart';
import '../../../shared/widgets/brand_icon.dart';
import '../../../shared/dialogs/app_dialog.dart';
import '../../../shared/widgets/material_symbols.dart';
import '../../../shared/widgets/app_loader.dart';

import 'package:flutter/material.dart' as flutter_material show SnackBar;
class AiModelsScreen extends StatefulWidget {
  const AiModelsScreen({super.key});

  @override
  State<AiModelsScreen> createState() => _AiModelsScreenState();
}

class _AiModelsScreenState extends State<AiModelsScreen> {
  Map<String, bool> _installed = <String, bool>{};
  final Set<String> _busy = <String>{};
  final Map<String, double> _progress = <String, double>{};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      await LocalAiModelsService.restoreSelected();
      final installed = await LocalAiModelsService.installedModels();
      if (!mounted) return;
      setState(() { _installed = installed; _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _download(LocalAiModelDefinition model) async {
    if (_busy.contains(model.id)) return;
    setState(() { _busy.add(model.id); _progress[model.id] = 0; });
    unawaited(BrowseItNotifications.downloadStarted('ai-${model.id}', model.name));
    try {
      await LocalAiModelsService.download(model.id, onProgress: (value) {
        if (mounted) setState(() => _progress[model.id] = value);
        unawaited(BrowseItNotifications.downloadProgress('ai-${model.id}', model.name, value));
      });
      await _refresh();
      unawaited(BrowseItNotifications.downloadCompleted('ai-${model.id}', model.name));
      _message('${model.name} descarregado.');
    } catch (error) {
      unawaited(BrowseItNotifications.downloadFailed('ai-${model.id}', model.name));
      _message(appText('model_download_failed', context).replaceAll('{error}', error.toString()));
    } finally {
      if (mounted) setState(() { _busy.remove(model.id); _progress.remove(model.id); });
    }
  }

  Future<void> _activate(LocalAiModelDefinition model) async {
    try {
      await LocalAiModelsService.setActiveModel(model.id);
      if (mounted) setState(() {});
      _message(appText('model_activated', context).replaceAll('{model}', model.name));
    } catch (error) {
      _message(error.toString());
    }
  }

  Future<void> _delete(LocalAiModelDefinition model) async {
    final accepted = await showLooplyDialog<bool>(
      context: context,
      title: appText('delete_model_title', context),
      content: Text(appText('delete_model_description', context).replaceAll('{model}', model.name)),
      actions: <LooplyDialogAction<bool>>[
        LooplyDialogAction<bool>(label: appText('cancel', context), value: false),
        LooplyDialogAction<bool>(label: appText('delete', context), value: true, isPrimary: true, isDestructive: true),
      ],
    );
    if (accepted != true) return;
    await LocalAiModelsService.delete(model.id);
    await _refresh();
    if (mounted) setState(() {});
  }

  void _message(String value) {
    if (mounted) showBrowseItSnackbar(context, flutter_material.SnackBar(content: Text(value)));
  }

  void _showDetails(LocalAiModelDefinition model) {
    final installed = _installed[model.id] == true;
    final selected = LocalAiModelsService.activeModelId.value == model.id;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      showDragHandle: false,
      barrierColor: Colors.black.withOpacity(.40),
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 330),
        reverseDuration: Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final busy = _busy.contains(model.id);
          return BrowseItModalSheet(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          color: pillColor(context),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        alignment: Alignment.center,
                        child: BrandSvgIcon(
                          folder: 'ai-models',
                          name: _modelOrigin(model),
                          size: 28,
                          fallback: 'ai-models',
                        ),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              model.name,
                              style: TextStyle(
                                color: mainText(context),
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${model.parameters} ${appText('parameters', context)} · ${model.quantization}',
                              style: TextStyle(
                                color: mutedText(context),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 15),
                  Text(
                    _modelDescription(model, context),
                    style: TextStyle(
                      color: mainText(context),
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 13),
                  Wrap(
                    spacing: 8,
                    runSpacing: 7,
                    children: [
                      _ModelTag(model.sizeLabel),
                      _ModelTag(model.publisher),
                      if (selected) _ModelTag(appText('model_active', context)),
                    ],
                  ),
                  const SizedBox(height: 18),
                  if (busy) ...[
                    LinearProgressIndicator(
                      value: (_progress[model.id] ?? 0) > 0
                          ? _progress[model.id]
                          : null,
                      minHeight: 5,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      appText('model_downloading', context).replaceAll('{percent}', '${((_progress[model.id] ?? 0) * 100).round()}'),
                      style: TextStyle(color: mutedText(context), fontSize: 12),
                    ),
                  ] else if (!installed)
                    _ActionButton(
                      label: appText('download_model_action', context).replaceAll('{size}', model.sizeLabel),
                      icon: 'downloads',
                      onTap: () async {
                        await _download(model);
                        if (mounted) setSheetState(() {});
                      },
                    )
                  else if (selected)
                    _ActionButton(
                      label: appText('model_selected', context),
                      icon: 'check',
                      enabled: false,
                    )
                  else
                    _ActionButton(
                      label: appText('use_model', context),
                      icon: 'play',
                      onTap: () async {
                        await _activate(model);
                        if (mounted) setSheetState(() {});
                      },
                    ),
                  if (installed) ...[
                    const SizedBox(height: 7),
                    GestureDetector(
                      onTap: () async {
                        Navigator.pop(sheetContext);
                        await _delete(model);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Center(
                          child: Text(
                            appText('delete_model_action', context),
                            style: TextStyle(
                              color: Color(0xFFE34B4B),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bg = pageBg(context);
    final text = mainText(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sections = _groupByOrigin(LocalAiModelsService.catalog);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        statusBarColor: pageBg(context),
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Scaffold(
        extendBodyBehindAppBar: false,
        backgroundColor: bg,
        appBar: AppBar(
          flexibleSpace: const FrostedAppBarBackground(),
          forceMaterialTransparency: true,
          toolbarHeight: 64,
          automaticallyImplyLeading: false,
          leadingWidth: 56,
          backgroundColor: Colors.transparent,
          foregroundColor: text,
          surfaceTintColor: Colors.transparent,
          shadowColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: AppBackButton(
            tooltip: appText('back', context),
            color: text,
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          title: Text(
            appText('ai_models', context),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: text, fontSize: 22, fontWeight: FontWeight.w600),
          ),
        ),
        body: FrostedAppBarBody(
            toolbarHeight: 64,
            bottomHeight: 0,
            child: SafeArea(
          top: false,
          bottom: true,
          child: RefreshIndicator.adaptive(
            onRefresh: _refresh,
            child: _loading
                ? const Center(child: BrowseItLoader(size: 32, strokeWidth: 3))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                    children: [
                      for (final section in sections) ...[
                        _ModelSection(
                          title: section.title,
                          children: [
                            for (final model in section.models)
                              _ModelTile(
                                model: model,
                                installed: _installed[model.id] == true,
                                selected: LocalAiModelsService.activeModelId.value == model.id,
                                busy: _busy.contains(model.id),
                                onTap: () => _showDetails(model),
                              ),
                          ],
                        ),
                        const SizedBox(height: 20),
                      ],
                    ],
                  ),
          ),
        )
          ),
      ),
    );
  }
}

class _OriginSection {
  const _OriginSection(this.title, this.models);
  final String title;
  final List<LocalAiModelDefinition> models;
}

List<_OriginSection> _groupByOrigin(List<LocalAiModelDefinition> catalog) {
  final order = <String>[];
  final grouped = <String, List<LocalAiModelDefinition>>{};
  for (final model in catalog) {
    final key = model.publisher;
    if (!grouped.containsKey(key)) {
      grouped[key] = <LocalAiModelDefinition>[];
      order.add(key);
    }
    grouped[key]!.add(model);
  }
  return [for (final key in order) _OriginSection(key, grouped[key]!)];
}

/// Icon of the inference *engine*/model family, shown in the list row.
/// llama/tinyllama-style checkpoints are served through Ollama's runtime
/// naming conventions in BrowseIt's UI, so they use the 'ollama' icon here.
String _modelBrand(LocalAiModelDefinition model) {
  if (model.id.startsWith('qwen')) return 'qwen';
  if (model.id.startsWith('smollm')) return 'smollm';
  if (model.id.startsWith('tinyllama') || model.id.contains('llama')) return 'ollama';
  if (model.id.startsWith('gemma')) return 'gemma';
  if (model.id.startsWith('mistral')) return 'mistral';
  return 'ai-models';
}

/// Icon of the model's *origin/publisher*, shown in the details modal.
/// Falls back to the publisher string itself when the id doesn't match a
/// known family, and finally to 'huggingface' since every catalog model is
/// currently hosted there.
String _modelOrigin(LocalAiModelDefinition model) {
  final origin = model.origin.trim().toLowerCase();
  if (origin.isNotEmpty) return origin;
  final publisher = model.publisher.trim().toLowerCase();
  if (publisher.contains('google')) return 'google';
  if (publisher.contains('qwen')) return 'qwen';
  if (publisher.contains('mistral')) return 'mistral';
  if (publisher.contains('hugging')) return 'huggingface';
  return 'huggingface';
}

class _ModelSection extends StatelessWidget {
  const _ModelSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 9),
          child: Text(
            title,
            style: TextStyle(
              color: mutedText(context),
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              letterSpacing: .15,
            ),
          ),
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(34),
          child: SizedBox(
            width: double.infinity,
            child: ExcludeFocus(
              child: M3ESegmentedColumn(
                children: children,
                color: settingsCardColor(context),
                outerRadius: 34,
                innerRadius: 8,
                gap: 2,
                padding: EdgeInsets.zero,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ModelTile extends StatelessWidget {
  const _ModelTile({required this.model, required this.installed, required this.selected, required this.busy, required this.onTap});
  final LocalAiModelDefinition model;
  final bool installed, selected, busy;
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
        focusColor: Colors.transparent,
        hoverColor: Colors.transparent,
        overlayColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.focused)) return Colors.transparent;
          return null;
        }),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: pillColor(context)),
                  alignment: Alignment.center,
                  child: BrandSvgIcon(folder: 'ai-models', name: _modelBrand(model), size: 20, fallback: 'ai-models'),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        model.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: text, fontSize: 14, height: 1.15, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${model.parameters} · ${model.sizeLabel}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: muted, fontSize: 11.5, height: 1.1),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (selected)
                  Padding(
                    padding: const EdgeInsets.only(right: 2),
                    child: Text(appText('model_active', context), style: const TextStyle(color: Color(0xFF23956F), fontSize: 11, fontWeight: FontWeight.w600)),
                  )
                else if (busy)
                  const BrowseItLoader(size: 15, strokeWidth: 2)
                else if (installed)
                  const AppSvgIcon('check', color: Color(0xFF23956F), size: 19),
                const SizedBox(width: 6),
                AppSvgIcon('chevron-right', color: muted, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ModelTag extends StatelessWidget {
  const _ModelTag(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7), decoration: BoxDecoration(color: pillColor(context), borderRadius: BorderRadius.circular(9)), child: Text(label, style: TextStyle(color: mutedText(context), fontSize: 11)));
}


String _modelDescription(LocalAiModelDefinition model, BuildContext context) => switch (model.id) {
  'qwen2_5_05b' => appText('model_desc_qwen05', context),
  'qwen3_06b' => appText('model_desc_qwen3', context),
  'smollm2_17b' => appText('model_desc_smollm17', context),
  'smollm2_360m' => appText('model_desc_smollm360', context),
  'tinyllama_11b' => appText('model_desc_tinyllama', context),
  'qwen25_15b' => appText('model_desc_qwen15', context),
  'gemma2_2b' => appText('model_desc_gemma2', context),
  'mistral_7b' => appText('model_desc_mistral', context),
  _ => model.description,
};

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.label, required this.icon, this.onTap, this.enabled = true});
  final String label, icon;
  final VoidCallback? onTap;
  final bool enabled;
  @override
  Widget build(BuildContext context) => GestureDetector(onTap: enabled ? onTap : null, child: Container(width: double.infinity, padding: const EdgeInsets.symmetric(vertical: 13), decoration: BoxDecoration(color: enabled ? mainText(context) : pillColor(context), borderRadius: BorderRadius.circular(12)), child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [AppSvgIcon(icon, color: enabled ? pageBg(context) : mutedText(context), size: 19), const SizedBox(width: 8), Text(label, style: TextStyle(color: enabled ? pageBg(context) : mutedText(context), fontSize: 13, fontWeight: FontWeight.w600))])));
}
