import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/diagnostics_service.dart';
import '../widgets/looply_loader.dart';

/// When a previous crash is available, the recovery UI replaces the app shell.
/// This intentionally avoids mounting WebView, AI, SVG assets, network images,
/// and other services while the user is inspecting the crash report.
class StartupCrashGate extends StatefulWidget {
  const StartupCrashGate({super.key, required this.child, this.report});

  final Widget child;
  final DiagnosticReport? report;

  @override
  State<StartupCrashGate> createState() => _StartupCrashGateState();
}

class _StartupCrashGateState extends State<StartupCrashGate> {
  bool _continueToApp = false;

  @override
  void didUpdateWidget(covariant StartupCrashGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.report?.id != widget.report?.id) {
      _continueToApp = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    if (report == null || _continueToApp) return widget.child;

    return _CrashRecoveryScreen(
      report: report,
      onContinue: () {
        if (mounted) setState(() => _continueToApp = true);
      },
    );
  }
}

class ErrorReportsScreen extends StatefulWidget {
  const ErrorReportsScreen({super.key});

  @override
  State<ErrorReportsScreen> createState() => _ErrorReportsScreenState();
}

class _ErrorReportsScreenState extends State<ErrorReportsScreen> {
  late Future<List<DiagnosticReport>> _reportsFuture;

  static const List<_ReportArea> _areas = <_ReportArea>[
    _ReportArea(
      id: 'ai',
      title: 'BrowseIt AI',
      subtitle: 'Modelo local, memória, inferência e respostas.',
      icon: Icons.auto_awesome_outlined,
      description:
          'Regista falhas ao restaurar o modelo selecionado, consultar a memória disponível, carregar o ficheiro GGUF e receber tokens da inferência llama.cpp.',
      diagnosticNote:
          'O relatório não inclui o texto das perguntas. Regista o modelo ativo, a fase (memória, carregamento GGUF ou inferência), o motivo de saída do Android, a memória PSS/RSS e a exceção técnica disponível.',
    ),
    _ReportArea(
      id: 'browser',
      title: 'Browser Kotlin',
      subtitle: 'Activity nativa, WebView e processo de renderização.',
      icon: Icons.language_outlined,
      description:
          'Regista falhas da Activity OrbitBrowserActivity, erros fatais da camada Kotlin e encerramentos inesperados do processo WebView.',
      diagnosticNote:
          'A captura inclui o tipo de saída Android, thread e stack trace disponível. URLs completos de páginas visitadas não são incluídos.',
    ),
    _ReportArea(
      id: 'icons',
      title: 'Ícones e interface',
      subtitle: 'Escala SVG, dimensões e consistência visual.',
      icon: Icons.photo_size_select_small_outlined,
      description:
          'Reúne medições do ecrã e relatos de escala visual para comparar o tamanho solicitado com o tamanho aplicado aos ícones.',
      diagnosticNote:
          'A escala do SVG deve respeitar o parâmetro size pedido pelo widget. Não deve existir um mínimo artificial de 24 dp.',
    ),
    _ReportArea(
      id: 'startup',
      title: 'Arranque e Flutter',
      subtitle: 'Exceções globais, inicialização e falhas não tratadas.',
      icon: Icons.warning_amber_outlined,
      description:
          'Regista erros Flutter não tratados, falhas durante a inicialização e motivos de encerramento recuperados do Android.',
      diagnosticNote:
          'O relatório é recuperado no próximo arranque quando o Android ou o Flutter conseguem disponibilizar a causa do encerramento.',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _reportsFuture = DiagnosticsService.loadReports();
  }

  void _reload() {
    setState(() => _reportsFuture = DiagnosticsService.loadReports());
  }

  Future<void> _clearAll() async {
    await DiagnosticsService.clearReports();
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 9, 16, 12),
              child: Row(
                children: <Widget>[
                  IconButton(
                    tooltip: 'Voltar',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'Relatórios de erros',
                      style: TextStyle(color: text, fontSize: 21, fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Atualizar',
                    onPressed: _reload,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 26),
                children: <Widget>[
                  Text(
                    'Diagnóstico por componente',
                    style: TextStyle(color: text, fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'Cada relatório guarda a causa, a pilha de execução e o contexto técnico disponível. Os registos permanecem no dispositivo.',
                    style: TextStyle(color: muted, fontSize: 13, height: 1.45),
                  ),
                  const SizedBox(height: 15),
                  for (final area in _areas) ...[
                    _AreaTile(
                      area: area,
                      onTap: () => Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) => ErrorReportDetailScreen(area: area.id),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  const SizedBox(height: 9),
                  FutureBuilder<List<DiagnosticReport>>(
                    future: _reportsFuture,
                    builder: (context, snapshot) {
                      final reports = snapshot.data ?? const <DiagnosticReport>[];
                      final crashes = reports.where((report) => report.isCrash).length;
                      return _SurfaceCard(
                        child: Row(
                          children: <Widget>[
                            Icon(Icons.history, color: muted, size: 22),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text('Histórico local', style: TextStyle(color: text, fontSize: 14, fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 3),
                                  Text('${reports.length} registos · $crashes crashes capturados', style: TextStyle(color: muted, fontSize: 12)),
                                ],
                              ),
                            ),
                            TextButton(
                              onPressed: reports.isEmpty ? null : _clearAll,
                              child: const Text('Limpar'),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ErrorReportDetailScreen extends StatefulWidget {
  const ErrorReportDetailScreen({
    super.key,
    required this.area,
    this.startupReport,
    this.openedAfterCrash = false,
  });

  final String area;
  final DiagnosticReport? startupReport;
  final bool openedAfterCrash;

  @override
  State<ErrorReportDetailScreen> createState() => _ErrorReportDetailScreenState();
}

class _ErrorReportDetailScreenState extends State<ErrorReportDetailScreen> {
  late Future<List<DiagnosticReport>> _reportsFuture;
  bool _recording = false;

  _ReportArea get _area => _areaFor(widget.area);

  @override
  void initState() {
    super.initState();
    _reportsFuture = DiagnosticsService.loadReports(area: widget.area);
  }

  void _reload() {
    if (!mounted) return;
    setState(() => _reportsFuture = DiagnosticsService.loadReports(area: widget.area));
  }

  Future<void> _recordVisualReport() async {
    if (_recording) return;
    setState(() => _recording = true);
    try {
      final media = MediaQuery.of(context);
      await DiagnosticsService.record(
        area: 'icons',
        title: 'Relatório manual de dimensão dos ícones',
        message: 'Foi reportada uma inconsistência visual no tamanho dos ícones.',
        errorType: 'UI_SIZE_REPORT',
        metadata: <String, Object?>{
          'screenWidthDp': media.size.width,
          'screenHeightDp': media.size.height,
          'devicePixelRatio': media.devicePixelRatio,
          'theme': Theme.of(context).brightness.name,
          'iconSizingRule': 'O tamanho solicitado deve ser respeitado sem impor mínimo artificial de 24 dp.',
        },
      );
    } catch (_) {
      // A tela de diagnóstico não depende do sucesso do próprio registo.
    }
    if (!mounted) return;
    setState(() => _recording = false);
    _reload();
  }

  Future<void> _copyReport(DiagnosticReport report) async {
    final text = <String>[
      'BrowseIt — ${_area.title}',
      'Data: ${report.timestamp.toLocal()}',
      'Tipo: ${report.errorType}',
      'Mensagem: ${report.message}',
      if (report.metadata.isNotEmpty) 'Contexto: ${_safeMetadata(report.metadata)}',
      if (report.stackTrace.isNotEmpty) '',
      if (report.stackTrace.isNotEmpty) 'Stack trace:',
      if (report.stackTrace.isNotEmpty) report.stackTrace,
    ].join('\n');
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } catch (_) {
      // Copy is optional; viewing the report must continue to work offline.
    }
  }

  Future<void> _clearArea() async {
    try {
      await DiagnosticsService.clearReports(area: widget.area);
    } catch (_) {}
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
              child: Row(
                children: <Widget>[
                  IconButton(
                    tooltip: 'Voltar',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(_area.title, style: TextStyle(color: text, fontSize: 19, fontWeight: FontWeight.w700)),
                  ),
                  IconButton(tooltip: 'Atualizar', onPressed: _reload, icon: const Icon(Icons.refresh)),
                  IconButton(tooltip: 'Limpar', onPressed: _clearArea, icon: const Icon(Icons.delete_outline)),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder<List<DiagnosticReport>>(
                future: _reportsFuture,
                builder: (context, snapshot) {
                  final reports = snapshot.data ?? const <DiagnosticReport>[];
                  final report = widget.startupReport ?? (reports.isEmpty ? null : reports.first);
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(15, 0, 15, 26),
                    children: <Widget>[
                      if (widget.openedAfterCrash && report != null) ...[
                        _CrashNotice(report: report),
                        const SizedBox(height: 12),
                      ],
                      _SurfaceCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Icon(_area.icon, color: theme.colorScheme.primary, size: 22),
                                const SizedBox(width: 10),
                                Expanded(child: Text('O que é monitorizado', style: TextStyle(color: text, fontSize: 15, fontWeight: FontWeight.w700))),
                              ],
                            ),
                            const SizedBox(height: 9),
                            Text(_area.description, style: TextStyle(color: muted, fontSize: 13, height: 1.5)),
                            const SizedBox(height: 10),
                            Text(_area.diagnosticNote, style: TextStyle(color: text, fontSize: 12.5, height: 1.45)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: <Widget>[
                          Expanded(child: Text('Registo mais recente', style: TextStyle(color: text, fontSize: 15, fontWeight: FontWeight.w700))),
                          Text('${reports.length} registos', style: TextStyle(color: muted, fontSize: 11.5)),
                        ],
                      ),
                      const SizedBox(height: 9),
                      if (snapshot.connectionState == ConnectionState.waiting && report == null)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: Center(child: BrowseItLoader(size: 24, strokeWidth: 2)),
                        )
                      else if (report == null)
                        _SurfaceCard(
                          child: Text(
                            'Ainda não foi registada uma falha neste componente. Quando ocorrer uma exceção, a mensagem e o contexto técnico disponíveis aparecerão aqui.',
                            style: TextStyle(color: muted, fontSize: 12.5, height: 1.5),
                          ),
                        )
                      else
                        _ReportCard(report: report, onCopy: () => _copyReport(report)),
                      if (widget.area == 'icons') ...[
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _recording ? null : _recordVisualReport,
                            icon: const Icon(Icons.warning_amber_outlined, size: 18),
                            label: Text(_recording ? 'A guardar…' : 'Registar problema visual'),
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Standalone crash screen. It uses only Flutter's built-in Material widgets,
/// local strings and an already-decoded report. No SVG, image, browser, AI,
/// network, settings controller, or report-loading Future is required.
class _CrashRecoveryScreen extends StatelessWidget {
  const _CrashRecoveryScreen({required this.report, required this.onContinue});

  final DiagnosticReport report;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final error = theme.colorScheme.error;
    final area = _areaFor(report.area);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(19, 18, 19, 13),
              child: Row(
                children: <Widget>[
                  Icon(Icons.warning_amber_rounded, color: error, size: 25),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      'Relatório de recuperação',
                      style: TextStyle(color: text, fontSize: 20, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 5, 18, 20),
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: error.withOpacity(.09),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: error.withOpacity(.42)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'O BrowseIt terminou inesperadamente na sessão anterior.',
                          style: TextStyle(color: error, fontSize: 15, fontWeight: FontWeight.w700, height: 1.35),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'O relatório foi recuperado antes de abrir o navegador. Esta tela está isolada dos componentes que falharam.',
                          style: TextStyle(color: text, fontSize: 13, height: 1.45),
                        ),
                        const SizedBox(height: 7),
                        Text(report.timestamp.toLocal().toString(), style: TextStyle(color: muted, fontSize: 11.5)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 13),
                  _SurfaceCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Icon(area.icon, color: theme.colorScheme.primary, size: 22),
                            const SizedBox(width: 10),
                            Expanded(child: Text(area.title, style: TextStyle(color: text, fontSize: 15, fontWeight: FontWeight.w700))),
                            Text('CRASH', style: TextStyle(color: error, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .6)),
                          ],
                        ),
                        const SizedBox(height: 13),
                        _LabelValue(label: 'Tipo', value: _safeText(report.errorType, 'UnknownError')),
                        const SizedBox(height: 10),
                        Text('Mensagem', style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 4),
                        SelectableText(
                          _safeText(report.message, 'A origem não foi disponibilizada pelo sistema.'),
                          style: TextStyle(color: text, fontSize: 13, height: 1.45),
                        ),
                        if (report.metadata.isNotEmpty) ...[
                          const SizedBox(height: 13),
                          Text('Contexto técnico', style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 5),
                          SelectableText(
                            _safeMetadata(report.metadata),
                            style: TextStyle(color: text, fontSize: 11.5, height: 1.45),
                          ),
                        ],
                        if (report.stackTrace.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          ExpansionTile(
                            tilePadding: EdgeInsets.zero,
                            childrenPadding: EdgeInsets.zero,
                            title: Text('Stack trace', style: TextStyle(color: text, fontSize: 12, fontWeight: FontWeight.w600)),
                            children: <Widget>[
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(9)),
                                child: SelectableText(
                                  report.stackTrace.length > 24000 ? report.stackTrace.substring(0, 24000) : report.stackTrace,
                                  style: TextStyle(color: muted, fontSize: 10, height: 1.35, fontFamily: 'monospace'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: onContinue,
                      icon: const Icon(Icons.arrow_forward, size: 18),
                      label: const Text('Continuar para o BrowseIt'),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    'O relatório permanece guardado no histórico local. Não é necessário abrir o browser para consultar esta informação.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: muted, fontSize: 11, height: 1.4),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({required this.report, required this.onCopy});

  final DiagnosticReport report;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    return _SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: Text(_safeText(report.title, 'Erro registado'), style: TextStyle(color: text, fontSize: 14, fontWeight: FontWeight.w700))),
              const SizedBox(width: 8),
              Text(report.isCrash ? 'CRASH' : 'ERRO', style: TextStyle(color: report.isCrash ? theme.colorScheme.error : muted, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .5)),
            ],
          ),
          const SizedBox(height: 5),
          Text(report.timestamp.toLocal().toString(), style: TextStyle(color: muted, fontSize: 11)),
          const SizedBox(height: 12),
          _LabelValue(label: 'Tipo', value: _safeText(report.errorType, 'UnknownError')),
          const SizedBox(height: 9),
          Text('Mensagem', style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          SelectableText(_safeText(report.message, 'Sem mensagem disponível.'), style: TextStyle(color: text, fontSize: 13, height: 1.45)),
          if (report.metadata.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Contexto técnico', style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w600)),
            const SizedBox(height: 5),
            SelectableText(_safeMetadata(report.metadata), style: TextStyle(color: text, fontSize: 11.5, height: 1.45)),
          ],
          if (report.stackTrace.isNotEmpty) ...[
            const SizedBox(height: 11),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: EdgeInsets.zero,
              title: Text('Stack trace completo', style: TextStyle(color: text, fontSize: 12, fontWeight: FontWeight.w600)),
              children: <Widget>[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(9)),
                  child: SelectableText(
                    report.stackTrace.length > 24000 ? report.stackTrace.substring(0, 24000) : report.stackTrace,
                    style: TextStyle(color: muted, fontSize: 10, height: 1.35, fontFamily: 'monospace'),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: onCopy,
              icon: const Icon(Icons.copy_outlined, size: 16),
              label: const Text('Copiar relatório'),
            ),
          ),
        ],
      ),
    );
  }
}

class _CrashNotice extends StatelessWidget {
  const _CrashNotice({required this.report});
  final DiagnosticReport report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = theme.colorScheme.error;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: error.withOpacity(.09),
        border: Border.all(color: error.withOpacity(.4)),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.warning_amber_rounded, color: error, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('O BrowseIt terminou inesperadamente na sessão anterior.', style: TextStyle(color: error, fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('Este relatório foi recuperado no arranque.', style: TextStyle(color: theme.colorScheme.onSurface, fontSize: 12, height: 1.4)),
                const SizedBox(height: 6),
                Text(report.timestamp.toLocal().toString(), style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 10.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AreaTile extends StatelessWidget {
  const _AreaTile({required this.area, required this.onTap});
  final _ReportArea area;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      color: theme.colorScheme.surfaceContainerLow,
      elevation: 0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: <Widget>[
              Icon(area.icon, color: theme.colorScheme.primary, size: 23),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(area.title, style: TextStyle(color: theme.colorScheme.onSurface, fontSize: 14, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 3),
                    Text(area.subtitle, style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 11.5, height: 1.35)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: theme.colorScheme.onSurfaceVariant, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _SurfaceCard extends StatelessWidget {
  const _SurfaceCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        child: Padding(padding: const EdgeInsets.all(15), child: child),
      );
}

class _LabelValue extends StatelessWidget {
  const _LabelValue({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(width: 74, child: Text(label, style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 11, fontWeight: FontWeight.w600))),
        Expanded(child: SelectableText(value, style: TextStyle(color: theme.colorScheme.onSurface, fontSize: 11.5))),
      ],
    );
  }
}

class _ReportArea {
  const _ReportArea({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.description,
    required this.diagnosticNote,
  });

  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final String description;
  final String diagnosticNote;
}

_ReportArea _areaFor(String id) {
  const fallback = _ReportArea(
    id: 'startup',
    title: 'Arranque e Flutter',
    subtitle: '',
    icon: Icons.warning_amber_outlined,
    description: 'Erros Flutter não tratados, falhas durante a inicialização e motivos de encerramento recuperados do Android.',
    diagnosticNote: 'O relatório é recuperado no próximo arranque quando o Android ou o Flutter disponibilizam a causa.',
  );
  const areas = <String, _ReportArea>{
    'ai': _ReportArea(id: 'ai', title: 'BrowseIt AI', subtitle: '', icon: Icons.auto_awesome_outlined, description: 'Falhas do modelo local, memória, carregamento GGUF e inferência.', diagnosticNote: 'O texto das perguntas não é guardado no relatório.'),
    'browser': _ReportArea(id: 'browser', title: 'Browser Kotlin', subtitle: '', icon: Icons.language_outlined, description: 'Falhas da Activity nativa, WebView e processo de renderização.', diagnosticNote: 'URLs completos de páginas visitadas não são incluídos.'),
    'icons': _ReportArea(id: 'icons', title: 'Ícones e interface', subtitle: '', icon: Icons.photo_size_select_small_outlined, description: 'Medições de escala visual e dimensões dos ícones.', diagnosticNote: 'Os ícones devem respeitar o tamanho solicitado.'),
    'startup': fallback,
  };
  return areas[id] ?? fallback;
}

String _safeText(String value, String fallback) {
  try {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return fallback;
    return trimmed.length > 24000 ? trimmed.substring(0, 24000) : trimmed;
  } catch (_) {
    return fallback;
  }
}

String _safeMetadata(Map<String, dynamic> metadata) {
  try {
    final lines = <String>[];
    for (final entry in metadata.entries.take(80)) {
      String value;
      try {
        value = entry.value?.toString() ?? 'null';
      } catch (_) {
        value = '<valor indisponível>';
      }
      if (value.length > 2000) value = value.substring(0, 2000);
      lines.add('${entry.key}: $value');
    }
    return lines.join('\n');
  } catch (_) {
    return 'Os metadados deste relatório não puderam ser apresentados.';
  }
}
