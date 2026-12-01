import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/local_ai_models_service.dart';
import '../theme.dart';
import '../widgets/material_symbols.dart';

class AiModelsScreen extends StatefulWidget {
  const AiModelsScreen({super.key});

  @override
  State<AiModelsScreen> createState() => _AiModelsScreenState();
}

class _AiModelsScreenState extends State<AiModelsScreen> {
  Map<String, bool> _installed = <String, bool>{};
  final Map<String, double> _progress = <String, double>{};
  final Set<String> _busy = <String>{};

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    await LocalAiModelsService.restoreSelected();
    final installed = await LocalAiModelsService.installedModels();
    if (mounted) setState(() => _installed = installed);
  }

  Future<void> _download(LocalAiModelDefinition model) async {
    if (_busy.contains(model.id)) return;
    setState(() {
      _busy.add(model.id);
      _progress[model.id] = 0;
    });
    try {
      await LocalAiModelsService.download(
        model.id,
        onProgress: (value) {
          if (mounted) setState(() => _progress[model.id] = value);
        },
      );
      await _refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${model.name} foi descarregado para o armazenamento privado do BrowseIt.')),
      );
    } catch (error) {
      if (!mounted) return;
      final message = error.toString().replaceFirst(RegExp(r'^(Exception|HttpException|FileSystemException):\s*'), '');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) {
        setState(() {
          _busy.remove(model.id);
          _progress.remove(model.id);
        });
      }
    }
  }

  Future<void> _activate(LocalAiModelDefinition model) async {
    try {
      await LocalAiModelsService.setActiveModel(model.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${model.name} está selecionado para a IA local.')),
        );
        setState(() {});
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _remove(LocalAiModelDefinition model) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Apagar modelo?'),
        content: Text('O ficheiro ${model.name} será removido do armazenamento privado do BrowseIt.'),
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

  @override
  Widget build(BuildContext context) {
    final bg = pageBg(context);
    final text = mainText(context);
    final muted = mutedText(context);
    final surface = settingsCardColor(context);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        toolbarHeight: 64,
        automaticallyImplyLeading: false,
        backgroundColor: bg,
        foregroundColor: text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: AppBackButton(
          tooltip: 'Voltar',
          color: text,
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text('Modelos de IA', style: TextStyle(color: text, fontSize: 21, fontWeight: FontWeight.w600)),
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator.adaptive(
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: lineColor(context).withOpacity(.7)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(color: pillColor(context), shape: BoxShape.circle),
                      child: Icon(Icons.offline_bolt_rounded, color: text, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('IA no próprio telemóvel', style: TextStyle(color: text, fontSize: 15, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 5),
                        Text(
                          'Os modelos só são descarregados quando pedires. Ficam na pasta privada da aplicação, não na pasta pública de transferências, e funcionam sem internet depois da instalação.',
                          style: TextStyle(color: muted, fontSize: 12.5, height: 1.4),
                        ),
                      ]),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              Text('Modelos leves', style: TextStyle(color: text, fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              for (final model in LocalAiModelsService.catalog)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _ModelCard(
                    model: model,
                    installed: _installed[model.id] ?? false,
                    selected: LocalAiModelsService.activeModelId.value == model.id,
                    busy: _busy.contains(model.id),
                    progress: _progress[model.id] ?? 0,
                    onDownload: () => unawaited(_download(model)),
                    onActivate: () => unawaited(_activate(model)),
                    onRemove: () => unawaited(_remove(model)),
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                'A execução é feita com llama.cpp e modelos GGUF. O Qwen 2.5 0.5B é o primeiro modelo disponível; outros modelos leves podem ser adicionados ao catálogo sem os incluir no APK.',
                style: TextStyle(color: muted, fontSize: 11.5, height: 1.4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModelCard extends StatelessWidget {
  const _ModelCard({
    required this.model,
    required this.installed,
    required this.selected,
    required this.busy,
    required this.progress,
    required this.onDownload,
    required this.onActivate,
    required this.onRemove,
  });

  final LocalAiModelDefinition model;
  final bool installed;
  final bool selected;
  final bool busy;
  final double progress;
  final VoidCallback onDownload;
  final VoidCallback onActivate;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    final surface = settingsCardColor(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(23),
        border: Border.all(color: selected ? accentColor(context).withOpacity(.65) : lineColor(context).withOpacity(.7), width: selected ? 1.3 : .8),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: Container(
              width: 54,
              height: 54,
              color: Colors.white,
              padding: const EdgeInsets.all(5),
              child: Image.network(
                model.iconUrl,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => Icon(Icons.memory_rounded, size: 30, color: Colors.black87),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(model.name, style: TextStyle(color: text, fontSize: 15.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 3),
              Text('${model.publisher} · ${model.parameters} parâmetros', style: TextStyle(color: muted, fontSize: 11.5)),
              const SizedBox(height: 7),
              Wrap(spacing: 6, runSpacing: 5, children: [
                _MetaChip(label: model.quantization),
                _MetaChip(label: model.sizeLabel),
                if (selected) const _MetaChip(label: 'Ativo', selected: true),
              ]),
            ]),
          ),
          if (installed)
            IconButton(
              tooltip: 'Apagar modelo',
              visualDensity: VisualDensity.compact,
              onPressed: onRemove,
              icon: Icon(Icons.delete_outline_rounded, color: muted, size: 21),
            ),
        ]),
        const SizedBox(height: 12),
        Text(model.description, style: TextStyle(color: muted, fontSize: 12.5, height: 1.35)),
        const SizedBox(height: 13),
        if (busy) ...[
          LinearProgressIndicator(value: progress > 0 ? progress : null, minHeight: 5, borderRadius: BorderRadius.circular(99)),
          const SizedBox(height: 8),
          Text(progress > 0 ? 'A descarregar ${(progress * 100).round()}%' : 'A iniciar transferência…', style: TextStyle(color: muted, fontSize: 11.5)),
        ] else if (!installed)
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: onDownload,
              icon: const Icon(Icons.download_rounded, size: 19),
              label: Text('Descarregar · ${model.sizeLabel}'),
            ),
          )
        else
          SizedBox(
            width: double.infinity,
            child: selected
                ? OutlinedButton.icon(
                    onPressed: null,
                    icon: const Icon(Icons.check_circle_rounded, size: 18),
                    label: const Text('Modelo selecionado'),
                  )
                : FilledButton.icon(
                    onPressed: onActivate,
                    icon: const Icon(Icons.play_arrow_rounded, size: 19),
                    label: const Text('Usar este modelo'),
                  ),
          ),
      ]),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.label, this.selected = false});
  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: selected ? accentColor(context).withOpacity(.13) : pillColor(context),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(label, style: TextStyle(color: selected ? accentColor(context) : mutedText(context), fontSize: 10.5, fontWeight: FontWeight.w600)),
    );
  }
}
