import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/diagnostics/diagnostics_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/localization/app_localization.dart';
import '../../../shared/dialogs/app_dialog.dart';
import '../../../shared/widgets/app_icon.dart';
import '../../../shared/widgets/app_loader.dart';
import '../../../app/navigation/page_transitions.dart';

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

  static List<_ReportArea> _areas(BuildContext context) => <_ReportArea>[
    _ReportArea(
      id: 'ai',
      title: 'BrowseIt AI',
      subtitle: appText('error_component_ai_subtitle', context),
      icon: 'ai-models',
      description: appText('error_component_ai_description', context),
      diagnosticNote: appText('error_component_ai_note', context),
    ),
    _ReportArea(
      id: 'browser',
      title: 'Browser Kotlin',
      subtitle: appText('error_component_browser_subtitle', context),
      icon: 'browser',
      description: appText('error_component_browser_description', context),
      diagnosticNote: appText('error_component_browser_note', context),
    ),
    _ReportArea(
      id: 'icons',
      title: appText('error_component_icons_title', context),
      subtitle: appText('error_component_icons_subtitle', context),
      icon: 'image-error',
      description: appText('error_component_icons_description', context),
      diagnosticNote: appText('error_component_icons_note', context),
    ),
    _ReportArea(
      id: 'startup',
      title: appText('error_component_startup_title', context),
      subtitle: appText('error_component_startup_subtitle', context),
      icon: 'warning',
      description: appText('error_component_startup_description', context),
      diagnosticNote: appText('error_component_startup_note', context),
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
      title: appText('clear_reports_question', context),
      message: appText('all_reports_removed', context),
      confirmLabel: appText('clear_reports_action', context),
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
                  _ReportIconButton(icon: 'back', label: appText('back', context), onTap: () => Navigator.of(context).maybePop()),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      appText('error_reports_title', context),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: text, fontSize: 21, fontWeight: FontWeight.w700, letterSpacing: -.35),
                    ),
                  ),
                  _ReportIconButton(icon: 'refresh', label: appText('refresh', context), onTap: _reload),
                  const SizedBox(width: 4),
                  _ReportIconButton(icon: 'trash', label: appText('clear', context), onTap: _confirmClearAll),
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
                    Text(appText('component_diagnostics', context), style: TextStyle(color: text, fontSize: 16, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 5),
                    Text(
                      appText('diagnostics_description', context),
                      style: TextStyle(color: muted, fontSize: 13, height: 1.45),
                    ),
                    const SizedBox(height: 15),
                    for (final area in _areas(context)) ...[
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
                                Text(appText('local_history', context), style: TextStyle(color: text, fontSize: 14, fontWeight: FontWeight.w600)),
                                const SizedBox(height: 3),
                                Text(appText('records_crashes_count', context).replaceAll('{records}', reports.length.toString()).replaceAll('{crashes}', crashes.toString()), style: TextStyle(color: muted, fontSize: 12)),
                              ]),
                            ),
                            _ReportTextButton(label: appText('clear', context), onTap: reports.isEmpty ? null : _confirmClearAll),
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
        title: appText('icon_report_manual_title', context),
        message: appText('icon_report_inconsistency', context),
        errorType: 'UI_SIZE_REPORT',
        metadata: <String, Object?>{
          'screenWidthDp': media.size.width,
          'screenHeightDp': media.size.height,
          'devicePixelRatio': media.devicePixelRatio,
          'theme': Theme.of(context).brightness.name,
          'iconSizingRule': appText('icon_report_size_rule', context),
        },
      );
    } catch (_) {}
    if (!mounted) return;
    setState(() => _recording = false);
    _reload();
  }

  Future<void> _copyReport(DiagnosticReport report) async {
    final area = _areaFor(widget.area, context);
    final text = <String>[
      'BrowseIt — ${area.title}',
      '${appText('date_label', context)}: ${report.timestamp.toLocal()}',
      '${appText('type_label', context)}: ${report.errorType}',
      '${appText('message_label', context)}: ${report.message}',
      if (report.metadata.isNotEmpty) '${appText('context_technical', context)}: ${_safeMetadata(report.metadata)}',
      if (report.stackTrace.isNotEmpty) '',
      if (report.stackTrace.isNotEmpty) '${appText('full_stack_trace', context)}:',
      if (report.stackTrace.isNotEmpty) report.stackTrace,
    ].join('\n');
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } catch (_) {}
  }

  Future<void> _clearArea() async {
    final confirmed = await _showConfirmSheet(
      context,
      title: appText('clear_component_question', context).replaceAll('{component}', _areaFor(widget.area, context).title),
      message: appText('component_reports_removed', context),
      confirmLabel: appText('clear', context),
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
    final area = _areaFor(widget.area, context);

    return Scaffold(
      backgroundColor: pageBg(context),
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 7, 14, 12),
              child: Row(children: [
                _ReportIconButton(icon: 'back', label: appText('back', context), onTap: () => Navigator.of(context).maybePop()),
                const SizedBox(width: 9),
                Expanded(child: Text(area.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: text, fontSize: 19, fontWeight: FontWeight.w700))),
                _ReportIconButton(icon: 'refresh', label: appText('refresh', context), onTap: _reload),
                const SizedBox(width: 3),
                _ReportIconButton(icon: 'trash', label: appText('clear', context), onTap: _clearArea),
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
                              AppSvgIcon(area.icon, color: accentColor(context), size: 22),
                              const SizedBox(width: 10),
                              Expanded(child: Text(appText('what_is_monitored', context), style: TextStyle(color: text, fontSize: 15, fontWeight: FontWeight.w700))),
                            ]),
                            const SizedBox(height: 9),
                            Text(area.description, style: TextStyle(color: muted, fontSize: 13, height: 1.5)),
                            const SizedBox(height: 10),
                            Text(area.diagnosticNote, style: TextStyle(color: text, fontSize: 12.5, height: 1.45)),
                          ]),
                        ),
                        const SizedBox(height: 14),
                        Row(children: [
                          Expanded(child: Text(appText('latest_record', context), style: TextStyle(color: text, fontSize: 15, fontWeight: FontWeight.w700))),
                          Text(appText('reports_count', context).replaceAll('{count}', reports.length.toString()), style: TextStyle(color: muted, fontSize: 11.5)),
                        ]),
                        const SizedBox(height: 9),
                        if (snapshot.connectionState == ConnectionState.waiting && report == null)
                          const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: BrowseItLoader(size: 24, strokeWidth: 2)))
                        else if (report == null)
                          _ReportSurface(child: Text(appText('no_component_failure', context), style: TextStyle(color: muted, fontSize: 12.5, height: 1.5)))
                        else
                          _ReportCard(report: report, onCopy: () => _copyReport(report)),
                        if (widget.area == 'icons') ...[
                          const SizedBox(height: 12),
                          _ReportTextButton(
                            label: _recording ? appText('saving', context) : appText('record_visual_issue', context),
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
    final area = _areaFor(report.area, context);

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
              Expanded(child: Text(appText('recovery_report', context), style: TextStyle(color: text, fontSize: 20, fontWeight: FontWeight.w700))),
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
                      Text(appText('app_unexpected_exit', context), style: TextStyle(color: error, fontSize: 15, fontWeight: FontWeight.w700, height: 1.35)),
                      const SizedBox(height: 8),
                      Text(appText('recovery_explanation', context), style: TextStyle(color: text, fontSize: 13, height: 1.45)),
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
                        Text(appText('crash_label', context), style: TextStyle(color: error, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .6)),
                      ]),
                      const SizedBox(height: 13),
                      _LabelValue(label: appText('type_label', context), value: _safeText(report.errorType, 'UnknownError')),
                      const SizedBox(height: 10),
                      Text(appText('message_label', context), style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      SelectableText(_safeText(report.message, appText('origin_unavailable', context)), style: TextStyle(color: text, fontSize: 13, height: 1.45)),
                      if (report.metadata.isNotEmpty) ...[
                        const SizedBox(height: 13),
                        Text(appText('context_technical', context), style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w600)),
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
                  _ReportTextButton(label: appText('continue_to_app', context), expanded: true, onTap: onContinue, primary: true),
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
          Expanded(child: Text(_safeText(report.title, appText('error_recorded', context)), style: TextStyle(color: text, fontSize: 14, fontWeight: FontWeight.w700))),
          const SizedBox(width: 8),
          Text(report.isCrash ? appText('crash_label', context) : appText('error_label', context), style: TextStyle(color: report.isCrash ? error : muted, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .5)),
        ]),
        const SizedBox(height: 5),
        Text(report.timestamp.toLocal().toString(), style: TextStyle(color: muted, fontSize: 11)),
        const SizedBox(height: 12),
        _LabelValue(label: appText('type_label', context), value: _safeText(report.errorType, 'UnknownError')),
        const SizedBox(height: 9),
        Text(appText('message_label', context), style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        SelectableText(_safeText(report.message, appText('no_message_available', context)), style: TextStyle(color: text, fontSize: 13, height: 1.45)),
        if (report.metadata.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(appText('context_technical', context), style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w600)),
          const SizedBox(height: 5),
          SelectableText(_safeMetadata(report.metadata), style: TextStyle(color: text, fontSize: 11.5, height: 1.45)),
        ],
        if (report.stackTrace.isNotEmpty) ...[
          const SizedBox(height: 11),
          _StackTraceDisclosure(stackTrace: report.stackTrace),
        ],
        const SizedBox(height: 12),
        Align(alignment: Alignment.centerRight, child: _ReportTextButton(label: appText('copy_report_action', context), icon: 'copy', onTap: onCopy)),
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
            Expanded(child: Text(appText('full_stack_trace', context), style: TextStyle(color: mainText(context), fontSize: 12, fontWeight: FontWeight.w600))),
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
          Text(appText('app_unexpected_exit', context), style: TextStyle(color: error, fontSize: 13, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(appText('report_recovered_startup', context), style: TextStyle(color: mainText(context), fontSize: 12, height: 1.4)),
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

_ReportArea _areaFor(String id, BuildContext context) {
  final areas = <String, _ReportArea>{
    'ai': _ReportArea(
      id: 'ai', title: 'BrowseIt AI', icon: 'ai-models',
      subtitle: appText('error_component_ai_subtitle', context),
      description: appText('error_component_ai_description', context),
      diagnosticNote: appText('error_component_ai_note', context),
    ),
    'browser': _ReportArea(
      id: 'browser', title: 'Browser Kotlin', icon: 'browser',
      subtitle: appText('error_component_browser_subtitle', context),
      description: appText('error_component_browser_description', context),
      diagnosticNote: appText('error_component_browser_note', context),
    ),
    'icons': _ReportArea(
      id: 'icons', title: appText('error_component_icons_title', context), icon: 'image-error',
      subtitle: appText('error_component_icons_subtitle', context),
      description: appText('error_component_icons_description', context),
      diagnosticNote: appText('error_component_icons_note', context),
    ),
    'startup': _ReportArea(
      id: 'startup', title: appText('error_component_startup_title', context), icon: 'warning',
      subtitle: appText('error_component_startup_subtitle', context),
      description: appText('error_component_startup_description', context),
      diagnosticNote: appText('error_component_startup_note', context),
    ),
  };
  return areas[id] ?? areas['startup']!;
}

Future<bool> _showConfirmSheet(BuildContext context, {required String title, required String message, required String confirmLabel}) async {
  final result = await showLooplyDialog<bool>(
    context: context,
    title: title,
    content: Text(message, style: TextStyle(color: mutedText(context), fontSize: 13, height: 1.45)),
    actions: <LooplyDialogAction<bool>>[
      LooplyDialogAction<bool>(label: appText('cancel', context), value: false),
      LooplyDialogAction<bool>(label: confirmLabel, value: true, isPrimary: true),
    ],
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
    return 'Report metadata unavailable.';
  }
}
