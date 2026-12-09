import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/local_ai_models_service.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/brand_svg_icon.dart';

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

  Future<void> _download(LocalAiModelDefinition model, {VoidCallback? onChanged}) async {
    if (_busy.contains(model.id)) return;
    setState(() { _busy.add(model.id); _progress[model.id] = 0; });
    onChanged?.call();
    var lastUiProgress = -1.0;
    try {
      await LocalAiModelsService.download(model.id, onProgress: (value) {
        if (value >= 1 || value - lastUiProgress >= 0.01) {
          if (mounted) setState(() => _progress[model.id] = value);
          onChanged?.call();
          lastUiProgress = value;
        }
      });
      await _refresh();
      _message('${model.name} descarregado.');
    } catch (error) {
      _message('Não foi possível descarregar o modelo: $error');
    } finally {
      if (mounted) setState(() { _busy.remove(model.id); _progress.remove(model.id); });
      onChanged?.call();
    }
  }

  Future<void> _activate(LocalAiModelDefinition model) async {
    try {
      await LocalAiModelsService.setActiveModel(model.id);
      if (mounted) setState(() {});
      _message('${model.name} selecionado.');
    } catch (error) {
      _message(error.toString());
    }
  }

  Future<void> _delete(LocalAiModelDefinition model) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Apagar modelo?'),
        content: Text('O ficheiro local de ${model.name} será removido.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Apagar')),
        ],
      ),
    );
    if (accepted != true) return;
    await LocalAiModelsService.delete(model.id);
    await _refresh();
    if (mounted) setState(() {});
  }

  void _message(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  void _showDetails(LocalAiModelDefinition model) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: settingsCardColor(context),
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(builder: (context, setSheetState) {
        final installed = _installed[model.id] == true;
        final selected = LocalAiModelsService.activeModelId.value == model.id;
        final busy = _busy.contains(model.id);
        return SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(22, 8, 22, 24), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Container(width: 54, height: 54, decoration: BoxDecoration(color: pillColor(context), borderRadius: BorderRadius.circular(15)), child: Center(child: BrandSvgIcon(folder: 'ai-models', name: _modelBrand(model), size: 31, fallback: 'ai-models'))), const SizedBox(width: 14), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(model.name, style: TextStyle(color: mainText(context), fontSize: 19, fontWeight: FontWeight.w700)), Text('${model.parameters} parâmetros · ${model.quantization}', style: TextStyle(color: mutedText(context), fontSize: 12))]))]),
          const SizedBox(height: 16),
          Text(model.description, style: TextStyle(color: mainText(context), fontSize: 14, height: 1.5)),
          const SizedBox(height: 14),
          Wrap(spacing: 8, children: [_ModelTag(model.sizeLabel), _ModelTag(model.publisher), if (selected) const _ModelTag('Ativo')]),
          const SizedBox(height: 18),
          if (busy) ...[LinearProgressIndicator(value: (_progress[model.id] ?? 0) > 0 ? _progress[model.id] : null, minHeight: 5), const SizedBox(height: 8), Text('A transferir ${((_progress[model.id] ?? 0) * 100).round()}%', style: TextStyle(color: mutedText(context), fontSize: 12))]
          else if (!installed) _ActionButton(label: 'Descarregar · ${model.sizeLabel}', icon: 'downloads', onTap: () => _download(model, onChanged: () { if (sheetContext.mounted) setSheetState(() {}); }))
          else if (selected) const _ActionButton(label: 'Modelo selecionado', icon: 'check', enabled: false)
          else _ActionButton(label: 'Usar este modelo', icon: 'play', onTap: () async { await _activate(model); if (mounted) setSheetState(() {}); }),
          if (installed) ...[const SizedBox(height: 7), GestureDetector(onTap: () async { Navigator.pop(sheetContext); await _delete(model); }, child: const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Center(child: Text('Apagar modelo', style: TextStyle(color: Color(0xFFE34B4B), fontWeight: FontWeight.w600)))))],
        ])));
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    return Scaffold(
      backgroundColor: pageBg(context),
      body: SafeArea(child: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(18, 16, 18, 13), child: Row(children: [GestureDetector(onTap: () => Navigator.of(context).maybePop(), child: AppSvgIcon('back', size: 25, color: text)), const SizedBox(width: 13), Expanded(child: Text('Modelos de IA', style: TextStyle(color: text, fontSize: 27, fontWeight: FontWeight.w700))), const AppSvgIcon('ai-models', size: 26)])),
        Expanded(child: RefreshIndicator.adaptive(onRefresh: _refresh, child: _loading ? const Center(child: CircularProgressIndicator.adaptive()) : ListView(padding: const EdgeInsets.fromLTRB(17, 2, 17, 28), children: [
          const SizedBox(height: 4),
          for (final model in LocalAiModelsService.catalog)
            _ModelRow(
              model: model,
              installed: _installed[model.id] == true,
              selected: LocalAiModelsService.activeModelId.value == model.id,
              busy: _busy.contains(model.id),
              progress: _progress[model.id] ?? 0,
              onTap: () => _showDetails(model),
              onDownload: () => _download(model),
            ),
        ]))),
      ])),
    );
  }
}

String _modelBrand(LocalAiModelDefinition model) {
  if (model.id.startsWith('qwen')) return 'qwen';
  if (model.id.startsWith('smollm')) return 'smollm';
  if (model.id.startsWith('tinyllama')) return 'tinyllama';
  if (model.id.startsWith('gemma')) return 'gemma';
  return 'ai-models';
}

class _ModelRow extends StatelessWidget {
  const _ModelRow({
    required this.model,
    required this.installed,
    required this.selected,
    required this.busy,
    required this.progress,
    required this.onTap,
    required this.onDownload,
  });
  final LocalAiModelDefinition model;
  final bool installed, selected, busy;
  final double progress;
  final VoidCallback onTap, onDownload;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
          decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            Container(width: 43, height: 43, decoration: BoxDecoration(color: pillColor(context), borderRadius: BorderRadius.circular(12)), child: Center(child: BrandSvgIcon(folder: 'ai-models', name: _modelBrand(model), size: 24, fallback: 'ai-models'))),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(model.name, style: TextStyle(color: mainText(context), fontSize: 14, fontWeight: FontWeight.w600)),
              const SizedBox(height: 3),
              Text('${model.parameters} · ${model.sizeLabel}', style: TextStyle(color: mutedText(context), fontSize: 11)),
              if (busy) ...[
                const SizedBox(height: 8),
                LinearProgressIndicator(value: progress > 0 ? progress : null, minHeight: 3),
              ],
            ])),
            const SizedBox(width: 8),
            if (selected)
              const AppSvgIcon('check', color: Color(0xFF23956F), size: 20)
            else if (busy)
              const SizedBox(width: 18, height: 18, child: CircularProgressIndicator.adaptive(strokeWidth: 2))
            else if (installed)
              const AppSvgIcon('check', color: Color(0xFF23956F), size: 20)
            else
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onDownload,
                child: Padding(
                  padding: const EdgeInsets.all(7),
                  child: AppSvgIcon('downloads', color: mainText(context), size: 21),
                ),
              ),
          ]),
        ),
      );
}

class _ModelTag extends StatelessWidget {
  const _ModelTag(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7), decoration: BoxDecoration(color: pillColor(context), borderRadius: BorderRadius.circular(9)), child: Text(label, style: TextStyle(color: mutedText(context), fontSize: 11)));
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.label, required this.icon, this.onTap, this.enabled = true});
  final String label, icon;
  final VoidCallback? onTap;
  final bool enabled;
  @override
  Widget build(BuildContext context) => GestureDetector(onTap: enabled ? onTap : null, child: Container(width: double.infinity, padding: const EdgeInsets.symmetric(vertical: 13), decoration: BoxDecoration(color: enabled ? mainText(context) : pillColor(context), borderRadius: BorderRadius.circular(12)), child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [AppSvgIcon(icon, color: enabled ? pageBg(context) : mutedText(context), size: 19), const SizedBox(width: 8), Text(label, style: TextStyle(color: enabled ? pageBg(context) : mutedText(context), fontSize: 13, fontWeight: FontWeight.w600))])));
}
