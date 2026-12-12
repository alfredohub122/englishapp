import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/diagnostics_service.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/looply_loader.dart';
import '../shell/slide_up_push_route.dart';

/// Recuperação isolada: usa as cores e os componentes do BrowseIt, mas não
/// inicia browser, IA, imagens remotas ou outros serviços que possam falhar.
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
    if (oldWidget.report?.id != widget.report?.id) _continueToApp = false;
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
      icon: 'ai-models',
      description:
          'Regista falhas ao restaurar o modelo selecionado, consultar a memória disponível, carregar o ficheiro GGUF e receber tokens da inferência llama.cpp.',
      diagnosticNote:
          'O relatório não inclui o texto das perguntas. Regista o modelo ativo, a fase de execução e a exceção técnica disponível.',
    ),
    _ReportArea(
      id: 'browser',
      title: 'Browser Kotlin',
      subtitle: 'Activity nativa, WebView e processo de renderização.',
      icon: 'browser',
      description:
          'Regista falhas da OrbitBrowserActivity, erros fatais da camada Kotlin e encerramentos inesperados do processo WebView.',
      diagnosticNote:
          'A captura inclui o tipo de saída Android, thread e stack trace disponível. URLs completos de páginas visitadas não são incluídos.',
    ),
    _ReportArea(
      id: 'icons',
      title: 'Ícones e interface',
      subtitle: 'Escala SVG, dimensões e consistência visual.',
      icon: 'image-error',
      description:
          'Reúne medições do ecrã e relatos de escala visual para comparar o tamanho solicitado com o tamanho aplicado aos ícones.',
      diagnosticNote:
          'A escala do SVG deve respeitar o parâmetro size pedido pelo widget. Não deve existir um mínimo artificial de 24 dp.',
    ),
    _ReportArea(
      id: 'startup',
      title: 'Arranque e Flutter',
      subtitle: 'Exceções globais, inicialização e falhas não tratadas.',
      icon: 'warning',
      description:
          'Regista erros Flutter não tratados, falhas durante a inicialização e motivos de encerramento recuperados do Android.',
      diagnosticNote:
          'O relatório é recuperado no próximo arranque quando o Android ou o Flutter disponibilizam a causa do encerramento.',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _reportsFuture = DiagnosticsService.loadReports();
  }

  void _reload() {
    if (!mounted) return;
    setState(() => _reportsFuture = DiagnosticsService.loadReports());
  }

  Future<void> _clearAll() async {
    await DiagnosticsService.clearReports();
    if (mounted) _reload();
  }

  Future<void> _confirmClearAll() async {
    final confirmed = await _showConfirmSheet(
      context,
      title: 'Limpar relatórios?',
      message: 'Todos os relatórios guardados localmente serão removidos.',
      confirmLabel: 'Limpar relatórios',
    );
    if (confirmed) await _clearAll();
  }

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);

    return Scaffold(
      backgroundColor: pageBg(context),
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 7, 16, 12),
              child: Row(
                children: [
                  _ReportIconButton(icon: 'back', label: 'Voltar', onTap: () => Navigator.of(context).maybePop()),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Relatórios de erros',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: text, fontSize: 21, fontWeight: FontWeight.w700, letterSpacing: -.35),
                    ),
                  ),
                  _ReportIconButton(icon: 'refresh', label: 'Atualizar', onTap: _reload),
                  const SizedBox(width: 4),
                  _ReportIconButton(icon: 'trash', label: 'Limpar', onTap: _confirmClearAll),
                ],
              ),
            ),
          ),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: softColor(context),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: SafeArea(
                top: false,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 19, 16, 28),
                  children: [
                    Text('Diagnóstico por componente', style: TextStyle(color: text, fontSize: 16, fontWeight: FontWeight.w700)),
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
                          BrowseItSlideUpRoute<void>(builder: (_) => ErrorReportDetailScreen(area: area.id)),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    const SizedBox(height: 8),
                    FutureBuilder<List<DiagnosticReport>>(
                      future: _reportsFuture,
                      builder: (context, snapshot) {
                        final reports = snapshot.data ?? const <DiagnosticReport>[];
                        final crashes = reports.where((report) => report.isCrash).length;
                        return _ReportSurface(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                          child: Row(children: [
                            AppSvgIcon('history', color: muted, size: 22),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('Histórico local', style: TextStyle(color: text, fontSize: 14, fontWeight: FontWeight.w600)),
                                const SizedBox(height: 3),
                                Text('${reports.length} registos · $crashes crashes capturados', style: TextStyle(color: muted, fontSize: 12)),
                              ]),
                            ),
                            _ReportTextButton(label: 'Limpar', onTap: reports.isEmpty ? null : _confirmClearAll),
                          ]),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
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
    } catch (_) {}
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
    } catch (_) {}
  }

  Future<void> _clearArea() async {
    final confirmed = await _showConfirmSheet(
      context,
      title: 'Limpar ${_area.title}?',
      message: 'Os relatórios deste componente serão removidos deste dispositivo.',
      confirmLabel: 'Limpar',
    );
    if (!confirmed) return;
    try {
      await DiagnosticsService.clearReports(area: widget.area);
    } catch (_) {}
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);

    return Scaffold(
      backgroundColor: pageBg(context),
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 7, 14, 12),
              child: Row(children: [
                _ReportIconButton(icon: 'back', label: 'Voltar', onTap: () => Navigator.of(context).maybePop()),
                const SizedBox(width: 9),
                Expanded(child: Text(_area.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: text, fontSize: 19, fontWeight: FontWeight.w700))),
                _ReportIconButton(icon: 'refresh', label: 'Atualizar', onTap: _reload),
                const SizedBox(width: 3),
                _ReportIconButton(icon: 'trash', label: 'Limpar', onTap: _clearArea),
              ]),
            ),
          ),
          Expanded(
            child: Container(
              decoration: BoxDecoration(color: softColor(context), borderRadius: const BorderRadius.vertical(top: Radius.circular(24))),
              child: SafeArea(
                top: false,
                child: FutureBuilder<List<DiagnosticReport>>(
                  future: _reportsFuture,
                  builder: (context, snapshot) {
                    final reports = snapshot.data ?? const <DiagnosticReport>[];
                    final report = widget.startupReport ?? (reports.isEmpty ? null : reports.first);
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(15, 18, 15, 28),
                      children: [
                        if (widget.openedAfterCrash && report != null) ...[_CrashNotice(report: report), const SizedBox(height: 12)],
                        _ReportSurface(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              AppSvgIcon(_area.icon, color: accentColor(context), size: 22),
                              const SizedBox(width: 10),
                              Expanded(child: Text('O que é monitorizado', style: TextStyle(color: text, fontSize: 15, fontWeight: FontWeight.w700))),
                            ]),
                            const SizedBox(height: 9),
                            Text(_area.description, style: TextStyle(color: muted, fontSize: 13, height: 1.5)),
                            const SizedBox(height: 10),
                            Text(_area.diagnosticNote, style: TextStyle(color: text, fontSize: 12.5, height: 1.45)),
                          ]),
                        ),
                        const SizedBox(height: 14),
                        Row(children: [
                          Expanded(child: Text('Registo mais recente', style: TextStyle(color: text, fontSize: 15, fontWeight: FontWeight.w700))),
                          Text('${reports.length} registos', style: TextStyle(color: muted, fontSize: 11.5)),
                        ]),
                        const SizedBox(height: 9),
                        if (snapshot.connectionState == ConnectionState.waiting && report == null)
                          const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: BrowseItLoader(size: 24, strokeWidth: 2)))
                        else if (report == null)
                          _ReportSurface(child: Text('Ainda não foi registada uma falha neste componente. Quando ocorrer uma exceção, a mensagem e o contexto técnico disponíveis aparecerão aqui.', style: TextStyle(color: muted, fontSize: 12.5, height: 1.5)))
                        else
                          _ReportCard(report: report, onCopy: () => _copyReport(report)),
                        if (widget.area == 'icons') ...[
                          const SizedBox(height: 12),
                          _ReportTextButton(
                            label: _recording ? 'A guardar…' : 'Registar problema visual',
                            icon: 'warning',
                            expanded: true,
                            onTap: _recording ? null : _recordVisualReport,
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CrashRecoveryScreen extends StatelessWidget {
  const _CrashRecoveryScreen({required this.report, required this.onContinue});
  final DiagnosticReport report;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    final error = Theme.of(context).colorScheme.error;
    final area = _areaFor(report.area);

    return Scaffold(
      backgroundColor: pageBg(context),
      body: Column(children: [
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
            child: Row(children: [
              AppSvgIcon('warning', color: error, size: 24),
              const SizedBox(width: 11),
              Expanded(child: Text('Relatório de recuperação', style: TextStyle(color: text, fontSize: 20, fontWeight: FontWeight.w700))),
            ]),
          ),
        ),
        Expanded(
          child: Container(
            decoration: BoxDecoration(color: softColor(context), borderRadius: const BorderRadius.vertical(top: Radius.circular(24))),
            child: SafeArea(
              top: false,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: error.withOpacity(.09), borderRadius: BorderRadius.circular(16), border: Border.all(color: error.withOpacity(.38))),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('O BrowseIt terminou inesperadamente na sessão anterior.', style: TextStyle(color: error, fontSize: 15, fontWeight: FontWeight.w700, height: 1.35)),
                      const SizedBox(height: 8),
                      Text('O relatório foi recuperado antes de abrir o navegador. Esta tela está isolada dos componentes que falharam.', style: TextStyle(color: text, fontSize: 13, height: 1.45)),
                      const SizedBox(height: 7),
                      Text(report.timestamp.toLocal().toString(), style: TextStyle(color: muted, fontSize: 11.5)),
                    ]),
                  ),
                  const SizedBox(height: 13),
                  _ReportSurface(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        AppSvgIcon(area.icon, color: accentColor(context), size: 22),
                        const SizedBox(width: 10),
                        Expanded(child: Text(area.title, style: TextStyle(color: text, fontSize: 15, fontWeight: FontWeight.w700))),
                        Text('CRASH', style: TextStyle(color: error, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .6)),
                      ]),
                      const SizedBox(height: 13),
                      _LabelValue(label: 'Tipo', value: _safeText(report.errorType, 'UnknownError')),
                      const SizedBox(height: 10),
                      Text('Mensagem', style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      SelectableText(_safeText(report.message, 'A origem não foi disponibilizada pelo sistema.'), style: TextStyle(color: text, fontSize: 13, height: 1.45)),
                      if (report.metadata.isNotEmpty) ...[
                        const SizedBox(height: 13),
                        Text('Contexto técnico', style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 5),
                        SelectableText(_safeMetadata(report.metadata), style: TextStyle(color: text, fontSize: 11.5, height: 1.45)),
                      ],
                      if (report.stackTrace.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _StackTraceDisclosure(stackTrace: report.stackTrace),
                      ],
                    ]),
                  ),
                  const SizedBox(height: 18),
                  _ReportTextButton(label: 'Continuar para o BrowseIt', expanded: true, onTap: onContinue, primary: true),
                ],
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({required this.report, required this.onCopy});
  final DiagnosticReport report;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    final error = Theme.of(context).colorScheme.error;
    return _ReportSurface(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(_safeText(report.title, 'Erro registado'), style: TextStyle(color: text, fontSize: 14, fontWeight: FontWeight.w700))),
          const SizedBox(width: 8),
          Text(report.isCrash ? 'CRASH' : 'ERRO', style: TextStyle(color: report.isCrash ? error : muted, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .5)),
        ]),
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
          _StackTraceDisclosure(stackTrace: report.stackTrace),
        ],
        const SizedBox(height: 12),
        Align(alignment: Alignment.centerRight, child: _ReportTextButton(label: 'Copiar relatório', icon: 'copy', onTap: onCopy)),
      ]),
    );
  }
}

class _StackTraceDisclosure extends StatefulWidget {
  const _StackTraceDisclosure({required this.stackTrace});
  final String stackTrace;
  @override
  State<_StackTraceDisclosure> createState() => _StackTraceDisclosureState();
}

class _StackTraceDisclosureState extends State<_StackTraceDisclosure> {
  bool _expanded = false;
  @override
  Widget build(BuildContext context) {
    final muted = mutedText(context);
    final trace = widget.stackTrace.length > 24000 ? widget.stackTrace.substring(0, 24000) : widget.stackTrace;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _expanded = !_expanded),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Expanded(child: Text('Stack trace completo', style: TextStyle(color: mainText(context), fontSize: 12, fontWeight: FontWeight.w600))),
            AnimatedRotation(turns: _expanded ? .5 : 0, duration: const Duration(milliseconds: 180), child: AppSvgIcon('chevron-down', size: 18, color: muted)),
          ]),
        ),
      ),
      AnimatedCrossFade(
        duration: const Duration(milliseconds: 220),
        sizeCurve: Curves.easeOutCubic,
        crossFadeState: _expanded ? CrossFadeState.showFirst : CrossFadeState.showSecond,
        firstChild: Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 7),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: softColor(context), borderRadius: BorderRadius.circular(10), border: Border.all(color: lineColor(context).withOpacity(.45))),
          child: SelectableText(trace, style: TextStyle(color: muted, fontSize: 10, height: 1.35, fontFamily: 'monospace')),
        ),
        secondChild: const SizedBox(width: double.infinity, height: 0),
      ),
    ]);
  }
}

class _CrashNotice extends StatelessWidget {
  const _CrashNotice({required this.report});
  final DiagnosticReport report;

  @override
  Widget build(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: error.withOpacity(.09), border: Border.all(color: error.withOpacity(.35)), borderRadius: BorderRadius.circular(15)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AppSvgIcon('warning', color: error, size: 22),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('O BrowseIt terminou inesperadamente na sessão anterior.', style: TextStyle(color: error, fontSize: 13, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('Este relatório foi recuperado no arranque.', style: TextStyle(color: mainText(context), fontSize: 12, height: 1.4)),
          const SizedBox(height: 6),
          Text(report.timestamp.toLocal().toString(), style: TextStyle(color: mutedText(context), fontSize: 10.5)),
        ])),
      ]),
    );
  }
}

class _AreaTile extends StatelessWidget {
  const _AreaTile({required this.area, required this.onTap});
  final _ReportArea area;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(color: panelColor(context), borderRadius: BorderRadius.circular(15), border: Border.all(color: lineColor(context).withOpacity(.45))),
        child: Row(children: [
          Container(width: 40, height: 40, alignment: Alignment.center, decoration: BoxDecoration(color: pillColor(context), borderRadius: BorderRadius.circular(13)), child: AppSvgIcon(area.icon, color: mainText(context), size: 22)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(area.title, style: TextStyle(color: mainText(context), fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 3),
            Text(area.subtitle, style: TextStyle(color: mutedText(context), fontSize: 11.5, height: 1.35)),
          ])),
          const SizedBox(width: 8),
          AppSvgIcon('chevron-right', color: mutedText(context), size: 18),
        ]),
      ),
    );
  }
}

class _ReportSurface extends StatelessWidget {
  const _ReportSurface({required this.child, this.padding = const EdgeInsets.all(15)});
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(color: panelColor(context), borderRadius: BorderRadius.circular(15), border: Border.all(color: lineColor(context).withOpacity(.42))),
        child: child,
      );
}

class _LabelValue extends StatelessWidget {
  const _LabelValue({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 74, child: Text(label, style: TextStyle(color: mutedText(context), fontSize: 11, fontWeight: FontWeight.w600))),
        Expanded(child: SelectableText(value, style: TextStyle(color: mainText(context), fontSize: 11.5))),
      ]);
}

class _ReportIconButton extends StatelessWidget {
  const _ReportIconButton({required this.icon, required this.label, required this.onTap});
  final String icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(width: 40, height: 40, alignment: Alignment.center, decoration: BoxDecoration(color: settingsCardColor(context), shape: BoxShape.circle), child: AppSvgIcon(icon, color: mainText(context), size: 20)),
        ),
      );
}

class _ReportTextButton extends StatelessWidget {
  const _ReportTextButton({required this.label, required this.onTap, this.icon, this.expanded = false, this.primary = false});
  final String label;
  final VoidCallback? onTap;
  final String? icon;
  final bool expanded;
  final bool primary;
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final enabled = onTap != null;
    final bg = primary ? (isDark ? Colors.white : accentColor(context)) : pillColor(context);
    final fg = primary ? (isDark ? Colors.black : Colors.white) : mainText(context);
    final child = Container(
      height: 44,
      padding: EdgeInsets.symmetric(horizontal: expanded ? 16 : 13),
      alignment: Alignment.center,
      decoration: BoxDecoration(color: enabled ? bg : bg.withOpacity(.5), borderRadius: BorderRadius.circular(13)),
      child: Row(mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
        if (icon != null) ...[AppSvgIcon(icon!, size: 17, color: fg), const SizedBox(width: 8)],
        Text(label, style: TextStyle(color: fg.withOpacity(enabled ? 1 : .45), fontSize: 13, fontWeight: FontWeight.w600)),
      ]),
    );
    return GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: expanded ? SizedBox(width: double.infinity, child: child) : child);
  }
}

class _ReportArea {
  const _ReportArea({required this.id, required this.title, required this.subtitle, required this.icon, required this.description, required this.diagnosticNote});
  final String id;
  final String title;
  final String subtitle;
  final String icon;
  final String description;
  final String diagnosticNote;
}

_ReportArea _areaFor(String id) {
  const fallback = _ReportArea(id: 'startup', title: 'Arranque e Flutter', subtitle: '', icon: 'warning', description: 'Erros Flutter não tratados, falhas durante a inicialização e motivos de encerramento recuperados do Android.', diagnosticNote: 'O relatório é recuperado no próximo arranque quando o Android ou o Flutter disponibilizam a causa.');
  const areas = <String, _ReportArea>{
    'ai': _ReportArea(id: 'ai', title: 'BrowseIt AI', subtitle: '', icon: 'ai-models', description: 'Falhas do modelo local, memória, carregamento GGUF e inferência.', diagnosticNote: 'O texto das perguntas não é guardado no relatório.'),
    'browser': _ReportArea(id: 'browser', title: 'Browser Kotlin', subtitle: '', icon: 'browser', description: 'Falhas da Activity nativa, WebView e processo de renderização.', diagnosticNote: 'URLs completos de páginas visitadas não são incluídos.'),
    'icons': _ReportArea(id: 'icons', title: 'Ícones e interface', subtitle: '', icon: 'image-error', description: 'Medições de escala visual e dimensões dos ícones.', diagnosticNote: 'Os ícones devem respeitar o tamanho solicitado.'),
    'startup': fallback,
  };
  return areas[id] ?? fallback;
}

Future<bool> _showConfirmSheet(BuildContext context, {required String title, required String message, required String confirmLabel}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: popupSurfaceColor(context),
    barrierColor: Colors.black.withOpacity(.38),
    useSafeArea: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (sheetContext) => Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 36, height: 4, decoration: BoxDecoration(color: mutedText(sheetContext).withOpacity(.35), borderRadius: BorderRadius.circular(99))),
        const SizedBox(height: 16),
        Text(title, style: TextStyle(color: mainText(sheetContext), fontSize: 17, fontWeight: FontWeight.w700)),
        const SizedBox(height: 7),
        Text(message, textAlign: TextAlign.center, style: TextStyle(color: mutedText(sheetContext), fontSize: 13, height: 1.4)),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: _ReportTextButton(label: 'Cancelar', onTap: () => Navigator.pop(sheetContext, false))),
          const SizedBox(width: 10),
          Expanded(child: _ReportTextButton(label: confirmLabel, primary: true, onTap: () => Navigator.pop(sheetContext, true))),
        ]),
      ]),
    ),
  );
  return result == true;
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
