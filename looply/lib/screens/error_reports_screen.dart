import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../services/diagnostics_service.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';

class StartupCrashGate extends StatefulWidget {
  const StartupCrashGate({super.key, required this.child, this.report});

  final Widget child;
  final DiagnosticReport? report;

  @override
  State<StartupCrashGate> createState() => _StartupCrashGateState();
}

class _StartupCrashGateState extends State<StartupCrashGate> {
  bool _opened = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_opened || widget.report == null) return;
    _opened = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => ErrorReportDetailScreen(
            area: widget.report!.area,
            startupReport: widget.report,
            openedAfterCrash: true,
          ),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class ErrorReportsScreen extends StatelessWidget {
  const ErrorReportsScreen({super.key});

  static const List<_ReportArea> _areas = <_ReportArea>[
    _ReportArea(
      id: 'ai',
      title: 'BrowseIt AI',
      subtitle: 'Modelo local, memória, inferência e respostas.',
      icon: 'ai-models',
    ),
    _ReportArea(
      id: 'browser',
      title: 'Browser Kotlin',
      subtitle: 'Activity nativa, WebView e processo de renderização.',
      icon: 'browser',
    ),
    _ReportArea(
      id: 'icons',
      title: 'Ícones e interface',
      subtitle: 'Escala SVG, dimensões e consistência visual.',
      icon: 'theme',
    ),
    _ReportArea(
      id: 'startup',
      title: 'Arranque e Flutter',
      subtitle: 'Exceções globais, inicialização e falhas não tratadas.',
      icon: 'warning',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    final bg = pageBg(context);
    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
              child: Row(
                children: <Widget>[
                  _HeaderIconButton(
                    icon: 'back',
                    tooltip: 'Voltar',
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Relatórios de erros',
                      style: TextStyle(color: text, fontSize: 21, fontWeight: FontWeight.w700),
                    ),
                  ),
                  _HeaderIconButton(
                    icon: 'refresh',
                    tooltip: 'Atualizar relatórios',
                    onTap: () => Navigator.of(context).pushReplacement(
                      MaterialPageRoute<void>(builder: (_) => const ErrorReportsScreen()),
                    ),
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
                  const SizedBox(height: 16),
                  for (final area in _areas) ...[
                    _ReportAreaTile(
                      area: area,
                      onTap: () => Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) => ErrorReportDetailScreen(area: area.id),
                        ),
                      ),
                    ),
                    const SizedBox(height: 9),
                  ],
                  const SizedBox(height: 10),
                  FutureBuilder<List<DiagnosticReport>>(
                    future: DiagnosticsService.loadReports(),
                    builder: (context, snapshot) {
                      final reports = snapshot.data ?? const <DiagnosticReport>[];
                      final crashes = reports.where((r) => r.isCrash).toList(growable: false);
                      return Container(
                        padding: const EdgeInsets.all(15),
                        decoration: BoxDecoration(
                          color: settingsCardColor(context),
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(color: lineColor(context).withOpacity(.55)),
                        ),
                        child: Row(
                          children: <Widget>[
                            AppSvgIcon('history', size: 21, color: muted),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text('Histórico local', style: TextStyle(color: text, fontSize: 14, fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 3),
                                  Text('${reports.length} registos · ${crashes.length} crashes capturados', style: TextStyle(color: muted, fontSize: 12)),
                                ],
                              ),
                            ),
                            TextButton(
                              onPressed: reports.isEmpty
                                  ? null
                                  : () async {
                                      await DiagnosticsService.clearReports();
                                      if (context.mounted) {
                                        Navigator.of(context).pushReplacement(
                                          MaterialPageRoute<void>(builder: (_) => const ErrorReportsScreen()),
                                        );
                                      }
                                    },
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
    setState(() => _reportsFuture = DiagnosticsService.loadReports(area: widget.area));
  }

  Future<void> _recordVisualReport() async {
    if (_recording) return;
    setState(() => _recording = true);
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
        'iconSizingRule': 'AppSvgIcon deve respeitar o tamanho solicitado sem impor mínimo de 24 dp.',
      },
    );
    if (!mounted) return;
    setState(() => _recording = false);
    _reload();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Relatório visual guardado no dispositivo.')),
    );
  }

  Future<void> _copyReport(DiagnosticReport report) async {
    final text = <String>[
      'BrowseIt — ${_area.title}',
      'Data: ${report.timestamp.toLocal()}',
      'Tipo: ${report.errorType}',
      'Mensagem: ${report.message}',
      if (report.metadata.isNotEmpty) 'Contexto: ${report.metadata}',
      if (report.stackTrace.isNotEmpty) '',
      if (report.stackTrace.isNotEmpty) 'Stack trace:',
      if (report.stackTrace.isNotEmpty) report.stackTrace,
    ].join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Relatório copiado.')));
  }

  Future<void> _clearArea() async {
    await DiagnosticsService.clearReports(area: widget.area);
    if (!mounted) return;
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    final bg = pageBg(context);
    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(17, 10, 17, 15),
              child: Row(
                children: <Widget>[
                  _HeaderIconButton(icon: 'back', tooltip: 'Voltar', onTap: () => Navigator.of(context).maybePop()),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      _area.title,
                      style: TextStyle(color: text, fontSize: 20, fontWeight: FontWeight.w700),
                    ),
                  ),
                  _HeaderIconButton(icon: 'refresh', tooltip: 'Atualizar', onTap: _reload),
                  _HeaderIconButton(icon: 'trash', tooltip: 'Limpar relatório', onTap: _clearArea),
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
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                    children: <Widget>[
                      if (widget.openedAfterCrash && report != null)
                        _CrashNotice(report: report),
                      Container(
                        padding: const EdgeInsets.all(15),
                        decoration: BoxDecoration(
                          color: settingsCardColor(context),
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                AppSvgIcon(_area.icon, size: 23, color: accentColor(context)),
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
                      if (snapshot.connectionState == ConnectionState.waiting)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: Center(child: CircularProgressIndicator(color: accentColor(context), strokeWidth: 2)),
                        )
                      else if (report == null)
                        _EmptyReportArea(area: widget.area)
                      else
                        _ReportDetailsCard(report: report, onCopy: () => _copyReport(report)),
                      if (widget.area == 'icons') ...[
                        const SizedBox(height: 13),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _recording ? null : _recordVisualReport,
                            icon: const AppSvgIcon('warning', size: 18),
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

class _ReportDetailsCard extends StatelessWidget {
  const _ReportDetailsCard({required this.report, required this.onCopy});
  final DiagnosticReport report;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: settingsCardColor(context),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: lineColor(context).withOpacity(.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: Text(report.title, style: TextStyle(color: text, fontSize: 14, fontWeight: FontWeight.w700))),
              const SizedBox(width: 8),
              Text(report.isCrash ? 'CRASH' : 'ERRO', style: TextStyle(color: report.isCrash ? const Color(0xFFD65A50) : muted, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .6)),
            ],
          ),
          const SizedBox(height: 5),
          Text(report.timestamp.toLocal().toString(), style: TextStyle(color: muted, fontSize: 11)),
          const SizedBox(height: 12),
          _KeyValue(label: 'Tipo', value: report.errorType),
          const SizedBox(height: 8),
          Text('Mensagem', style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          SelectableText(report.message, style: TextStyle(color: text, fontSize: 13, height: 1.45)),
          if (report.metadata.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Contexto técnico', style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w600)),
            const SizedBox(height: 5),
            SelectableText(report.metadata.entries.map((e) => '${e.key}: ${e.value}').join('\n'), style: TextStyle(color: text, fontSize: 11.5, height: 1.45)),
          ],
          if (report.stackTrace.isNotEmpty) ...[
            const SizedBox(height: 12),
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: EdgeInsets.zero,
                title: Text('Stack trace completo', style: TextStyle(color: text, fontSize: 12, fontWeight: FontWeight.w600)),
                children: <Widget>[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: pageBg(context), borderRadius: BorderRadius.circular(9)),
                    child: SelectableText(report.stackTrace, style: TextStyle(color: muted, fontSize: 10.5, height: 1.35, fontFamily: 'monospace')),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: onCopy,
              icon: const AppSvgIcon('copy', size: 17),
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
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 13),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFD65A50).withOpacity(.10),
          border: Border.all(color: const Color(0xFFD65A50).withOpacity(.42)),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const AppSvgIcon('warning', size: 21, color: Color(0xFFD65A50)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text('O BrowseIt terminou inesperadamente na sessão anterior.', style: TextStyle(color: Color(0xFFD65A50), fontSize: 13, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text('Este relatório foi recuperado no arranque e identifica a origem provável do crash.', style: TextStyle(color: mainText(context), fontSize: 12, height: 1.4)),
                  const SizedBox(height: 6),
                  Text(report.timestamp.toLocal().toString(), style: TextStyle(color: mutedText(context), fontSize: 10.5)),
                ],
              ),
            ),
          ],
        ),
      );
}

class _EmptyReportArea extends StatelessWidget {
  const _EmptyReportArea({required this.area});
  final String area;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(14)),
        child: Text(
          area == 'icons'
              ? 'Não existem relatórios visuais guardados. Usa “Registar problema visual” enquanto a interface apresenta o tamanho incorreto.'
              : 'Ainda não foi registada uma falha neste componente. Quando ocorrer uma exceção, a mensagem e a pilha técnica aparecerão aqui.',
          style: TextStyle(color: mutedText(context), fontSize: 12.5, height: 1.5),
        ),
      );
}

class _ReportAreaTile extends StatelessWidget {
  const _ReportAreaTile({required this.area, required this.onTap});
  final _ReportArea area;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: settingsCardColor(context),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: <Widget>[
                SizedBox(width: 30, height: 30, child: Center(child: AppSvgIcon(area.icon, size: 22, color: accentColor(context)))),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(area.title, style: TextStyle(color: mainText(context), fontSize: 14, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 3),
                      Text(area.subtitle, style: TextStyle(color: mutedText(context), fontSize: 11.5, height: 1.35)),
                    ],
                  ),
                ),
                AppSvgIcon('chevron-right', size: 18, color: mutedText(context)),
              ],
            ),
          ),
        ),
      );
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({required this.icon, required this.tooltip, required this.onTap});
  final String icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        icon: AppSvgIcon(icon, size: 21, color: mainText(context)),
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints.tightFor(width: 38, height: 38),
        padding: EdgeInsets.zero,
      );
}

class _KeyValue extends StatelessWidget {
  const _KeyValue({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
        children: <Widget>[
          SizedBox(width: 75, child: Text(label, style: TextStyle(color: mutedText(context), fontSize: 11, fontWeight: FontWeight.w600))),
          Expanded(child: SelectableText(value, style: TextStyle(color: mainText(context), fontSize: 11.5))),
        ],
      );
}

class _ReportArea {
  const _ReportArea({required this.id, required this.title, required this.subtitle, required this.icon});
  final String id;
  final String title;
  final String subtitle;
  final String icon;
  String get description => switch (id) {
        'ai' => 'Regista falhas ao restaurar o modelo selecionado, consultar a memória disponível, carregar o ficheiro GGUF e receber tokens da inferência llama.cpp.',
        'browser' => 'Regista falhas da Activity OrbitBrowserActivity, erros fatais da camada Kotlin e encerramentos inesperados do processo WebView.',
        'icons' => 'Reúne medições do ecrã e relatos de escala visual para comparar o tamanho solicitado com o tamanho efetivamente aplicado aos SVGs.',
        _ => 'Regista erros Flutter não tratados, falhas durante a inicialização e motivos de encerramento recuperados do Android.',
      };
  String get diagnosticNote => switch (id) {
        'ai' => 'Privacidade: o texto das perguntas não é guardado no relatório. São registados o modelo ativo, a fase da execução e a exceção técnica.',
        'browser' => 'A captura inclui o tipo de saída Android, thread e stack trace disponível. URLs de páginas visitadas não são incluídos.',
        'icons' => 'A escala do SVG deve respeitar o parâmetro size pedido pelo widget. Não deve existir um mínimo artificial de 24 dp.',
        _ => 'O relatório aparece automaticamente no próximo arranque quando o Android ou o Flutter conseguem recuperar a causa do encerramento.',
      };
}

_ReportArea _areaFor(String id) {
  const areas = <String, _ReportArea>{
    'ai': _ReportArea(id: 'ai', title: 'BrowseIt AI', subtitle: '', icon: 'ai-models'),
    'browser': _ReportArea(id: 'browser', title: 'Browser Kotlin', subtitle: '', icon: 'browser'),
    'icons': _ReportArea(id: 'icons', title: 'Ícones e interface', subtitle: '', icon: 'theme'),
    'startup': _ReportArea(id: 'startup', title: 'Arranque e Flutter', subtitle: '', icon: 'warning'),
  };
  return areas[id] ?? areas['startup']!;
}
