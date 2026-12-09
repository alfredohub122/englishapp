import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';

class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({super.key});
  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  String _display = '0';
  double? _stored;
  String? _operator;
  bool _newNumber = true;
  void _press(String key) {
    setState(() {
      if (key == 'AC') { _display = '0'; _stored = null; _operator = null; _newNumber = true; return; }
      if (key == '⌫') { _display = _display.length > 1 ? _display.substring(0, _display.length - 1) : '0'; return; }
      if (key == '.') { if (!_display.contains('.')) _display += '.'; return; }
      if (['+', '−', '×', '÷'].contains(key)) { _stored = double.tryParse(_display) ?? 0; _operator = key; _newNumber = true; return; }
      if (key == '=') {
        final right = double.tryParse(_display) ?? 0;
        final left = _stored ?? right;
        final result = switch (_operator) { '+' => left + right, '−' => left - right, '×' => left * right, '÷' => right == 0 ? double.nan : left / right, _ => right };
        _display = result.isFinite ? (result == result.roundToDouble() ? result.toStringAsFixed(0) : result.toStringAsPrecision(8)) : 'Erro';
        _stored = null; _operator = null; _newNumber = true; return;
      }
      if (_display == 'Erro' || _newNumber) { _display = key; _newNumber = false; }
      else if (_display.length < 16) _display = _display == '0' ? key : '$_display$key';
    });
  }
  @override
  Widget build(BuildContext context) {
    const rows = <List<String>>[
      <String>['AC', '⌫', '÷', '×'],
      <String>['7', '8', '9', '−'],
      <String>['4', '5', '6', '+'],
      <String>['1', '2', '3', '='],
      <String>['0', '.'],
    ];
    return _UtilityPage(
      title: 'Calculadora',
      icon: 'calculator',
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(18, 28, 18, 24),
            alignment: Alignment.centerRight,
            decoration: BoxDecoration(
              color: settingsCardColor(context),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              _display,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: mainText(context), fontSize: 38, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 16),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Row(
                children: [
                  for (final key in row)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: SizedBox(
                          height: 62,
                          child: FilledButton.tonal(
                            onPressed: () => _press(key),
                            style: FilledButton.styleFrom(
                              backgroundColor: ['+', '−', '×', '÷', '='].contains(key)
                                  ? accentColor(context).withOpacity(.22)
                                  : settingsCardColor(context),
                              foregroundColor: mainText(context),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                            ),
                            child: Text(key, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w600)),
                          ),
                        ),
                      ),
                    ),
                  if (row.length == 2) const Spacer(),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class UnitConverterScreen extends StatefulWidget {
  const UnitConverterScreen({super.key});
  @override
  State<UnitConverterScreen> createState() => _UnitConverterScreenState();
}

class _UnitConverterScreenState extends State<UnitConverterScreen> {
  final _input = TextEditingController(text: '1');
  String _kind = 'Comprimento';
  String _from = 'm';
  String _to = 'km';
  static const Map<String, Map<String, double>> _factors = {
    'Comprimento': {'mm': .001, 'cm': .01, 'm': 1, 'km': 1000},
    'Massa': {'mg': .000001, 'g': .001, 'kg': 1, 't': 1000},
    'Volume': {'ml': .001, 'l': 1, 'm³': 1000},
    'Tempo': {'s': 1, 'min': 60, 'h': 3600, 'dia': 86400},
  };
  @override
  void dispose() { _input.dispose(); super.dispose(); }
  void _changeKind(String? value) { if (value == null) return; setState(() { _kind = value; final units = _factors[value]!.keys.toList(); _from = units.first; _to = units.length > 1 ? units[1] : units.first; }); }
  String get _result {
    final input = double.tryParse(_input.text.replaceAll(',', '.'));
    if (input == null) return '—';
    final factors = _factors[_kind]!;
    final value = input * factors[_from]! / factors[_to]!;
    final formatted = value.toStringAsPrecision(8);
    return formatted.contains('.') ? formatted.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '') : formatted;
  }
  @override
  Widget build(BuildContext context) => _UtilityPage(title: 'Conversor', icon: 'sliders-horizontal', child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    DropdownButtonFormField<String>(value: _kind, decoration: const InputDecoration(labelText: 'Tipo de conversão'), items: _factors.keys.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: _changeKind),
    const SizedBox(height: 14), TextField(controller: _input, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Valor', border: OutlineInputBorder())),
    const SizedBox(height: 14), Row(children: [Expanded(child: DropdownButtonFormField<String>(value: _from, decoration: const InputDecoration(labelText: 'De'), items: _factors[_kind]!.keys.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) => setState(() => _from = v ?? _from))), const SizedBox(width: 10), Expanded(child: DropdownButtonFormField<String>(value: _to, decoration: const InputDecoration(labelText: 'Para'), items: _factors[_kind]!.keys.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) => setState(() => _to = v ?? _to))) ]),
    const SizedBox(height: 20), Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(14)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Resultado', style: TextStyle(color: mutedText(context), fontSize: 13)), const SizedBox(height: 8), Text('$_result $_to', style: TextStyle(color: mainText(context), fontSize: 27, fontWeight: FontWeight.w700))]))
  ]));
}

class StopwatchScreen extends StatefulWidget {
  const StopwatchScreen({super.key});
  @override
  State<StopwatchScreen> createState() => _StopwatchScreenState();
}

class _StopwatchScreenState extends State<StopwatchScreen> {
  final Stopwatch _watch = Stopwatch();
  Timer? _timer;
  @override
  void dispose() { _timer?.cancel(); super.dispose(); }
  void _toggle() { setState(() { if (_watch.isRunning) { _watch.stop(); _timer?.cancel(); } else { _watch.start(); _timer = Timer.periodic(const Duration(milliseconds: 40), (_) { if (mounted) setState(() {}); }); } }); }
  void _reset() { setState(() { _watch.reset(); _watch.stop(); _timer?.cancel(); }); }
  String get _time { final d = _watch.elapsed; return '${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}.${(d.inMilliseconds % 1000 ~/ 10).toString().padLeft(2, '0')}'; }
  @override
  Widget build(BuildContext context) => _UtilityPage(title: 'Cronómetro', icon: 'timer', child: Column(children: [
    const SizedBox(height: 40), Text(_time, style: TextStyle(color: mainText(context), fontSize: 47, fontWeight: FontWeight.w300)), const SizedBox(height: 34),
    Row(children: [Expanded(child: OutlinedButton(onPressed: _reset, child: const Text('Reiniciar'))), const SizedBox(width: 12), Expanded(child: FilledButton(onPressed: _toggle, child: Text(_watch.isRunning ? 'Pausar' : 'Iniciar')))]),
  ]));
}

class _UtilityPage extends StatelessWidget {
  const _UtilityPage({required this.title, required this.icon, required this.child});
  final String title, icon;
  final Widget child;
  @override
  Widget build(BuildContext context) => Scaffold(backgroundColor: pageBg(context), body: SafeArea(child: Column(children: [
    Padding(padding: const EdgeInsets.fromLTRB(18, 15, 18, 18), child: Row(children: [GestureDetector(onTap: () => Navigator.of(context).maybePop(), child: AppSvgIcon('back', color: mainText(context), size: 24)), const SizedBox(width: 14), Expanded(child: Text(title, style: TextStyle(color: mainText(context), fontSize: 25, fontWeight: FontWeight.w700))), AppSvgIcon(icon, color: mainText(context), size: 23)])),
    Expanded(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(18, 8, 18, 28), child: child)),
  ])));
}
