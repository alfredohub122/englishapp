import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/localization/app_localization.dart';
import '../../../shared/widgets/app_icon.dart';
import '../../../shared/widgets/category_pill.dart';
import '../../../shared/dialogs/app_dialog.dart';

class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({super.key});
  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  String _display = '0';
  String _expression = '';
  double? _stored;
  String? _operator;
  bool _newNumber = true;
  double _memory = 0;
  final List<String> _history = <String>[];

  void _press(String key) {
    setState(() {
      if (key == 'C') { _display = '0'; _expression = ''; _stored = null; _operator = null; _newNumber = true; return; }
      if (key == '⌫') { _display = _display.length > 1 ? _display.substring(0, _display.length - 1) : '0'; return; }
      if (key == '%') { final n = double.tryParse(_display) ?? 0; _display = _format(n / 100); _newNumber = true; return; }
      if (key == '.') { if (!_display.contains('.')) _display += '.'; _newNumber = false; return; }
      if (['+', '−', '×', '÷'].contains(key)) {
        _stored = double.tryParse(_display.replaceAll(',', '.')) ?? 0;
        _operator = key;
        _expression = '${_display} $key';
        _newNumber = true;
        return;
      }
      if (key == '=') {
        if (_operator == null || _stored == null) return;
        final right = double.tryParse(_display.replaceAll(',', '.')) ?? 0;
        final left = _stored!;
        final result = switch (_operator) { '+' => left + right, '−' => left - right, '×' => left * right, '÷' => right == 0 ? double.nan : left / right, _ => right };
        final line = '${_format(left)} ${_operator!} ${_format(right)}';
        if (result.isFinite) {
          _history.insert(0, '$line = ${_format(result)}');
          if (_history.length > 80) _history.removeLast();
          _expression = line;
          _display = _format(result);
        } else { _expression = line; _display = appText('error_label', context); }
        _stored = null; _operator = null; _newNumber = true; return;
      }
      if (key == 'MC') { _memory = 0; return; }
      if (key == 'M+') { _memory += double.tryParse(_display) ?? 0; return; }
      if (key == 'M−') { _memory -= double.tryParse(_display) ?? 0; return; }
      if (key == 'MR') { _display = _format(_memory); _newNumber = true; return; }
      if (_display == appText('error_label', context) || _newNumber) { _display = key; _newNumber = false; }
      else if (_display.length < 18) _display = _display == '0' ? key : '$_display$key';
    });
  }

  String _format(double value) {
    if (!value.isFinite) return appText('error_label', context);
    if (value == value.roundToDouble()) return value.toStringAsFixed(0);
    return value.toStringAsPrecision(10).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }

  Future<void> _openHistory() async {
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true, useSafeArea: true,
      backgroundColor: Colors.transparent, showDragHandle: false,
      sheetAnimationStyle: const AnimationStyle(duration: Duration(milliseconds: 330), reverseDuration: Duration(milliseconds: 240)),
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false, initialChildSize: .42, minChildSize: .28, maxChildSize: .92,
        builder: (context, controller) => BrowseItModalSurface(
          safeArea: false,
          backgroundColor: pageBg(context),
          child: SafeArea(
            top: false,
            child: Column(children: [
              const SizedBox(height: 10),
              Container(width: 34, height: 4, decoration: BoxDecoration(color: mutedText(context).withOpacity(.45), borderRadius: BorderRadius.circular(8))),
              Padding(padding: const EdgeInsets.fromLTRB(19, 15, 15, 10), child: Row(children: [Expanded(child: Text(appText('history', context), style: TextStyle(color: mainText(context), fontSize: 18, fontWeight: FontWeight.w700))), IconButton(onPressed: () { setState(_history.clear); Navigator.pop(sheetContext); }, icon: AppSvgIcon('trash', size: 24, color: mutedText(context)))])),
              Expanded(child: _history.isEmpty
                ? Center(child: Text(appText('no_calculations_yet', context), style: TextStyle(color: mutedText(context), fontSize: 13)))
                : ListView.separated(controller: controller, itemCount: _history.length, separatorBuilder: (_, __) => Divider(height: 1, color: lineColor(context).withOpacity(.25)), itemBuilder: (context, index) => ListTile(title: Text(_history[index].split(' = ').first, style: TextStyle(color: mutedText(context), fontSize: 13)), trailing: Text(_history[index].split(' = ').last, style: TextStyle(color: mainText(context), fontSize: 16, fontWeight: FontWeight.w700)), onTap: () { final result = _history[index].split(' = ').last; setState(() { _display = result; _expression = _history[index].split(' = ').first; _newNumber = true; }); Navigator.pop(sheetContext); }))),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const keys = <List<String>>[
      <String>['C', '%', '⌫', '÷'],
      <String>['7', '8', '9', '×'],
      <String>['4', '5', '6', '−'],
      <String>['1', '2', '3', '+'],
      <String>['00', '0', '.', '='],
    ];
    final text = mainText(context);
    final muted = mutedText(context);
    final bg = pageBg(context);
    final accent = accentColor(context);
    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(child: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(17, 9, 13, 8), child: Row(children: [
          Expanded(child: Text(appText('calculator', context), style: TextStyle(color: text, fontSize: 23, fontWeight: FontWeight.w700))),
          IconButton(tooltip: appText('history', context), onPressed: _openHistory, icon: AppSvgIcon('history', color: text, size: 23)),
          IconButton(tooltip: appText('close', context), onPressed: () => Navigator.of(context).maybePop(), icon: AppSvgIcon('close', color: text, size: 23)),
        ])),
        Expanded(
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            child: ColoredBox(
              color: softColor(context),
              child: Column(children: [
                Expanded(flex: 4, child: Padding(padding: const EdgeInsets.fromLTRB(24, 20, 24, 18), child: Column(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  if (_expression.isNotEmpty) Text(_expression, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: muted, fontSize: 21, fontWeight: FontWeight.w400)),
                  const SizedBox(height: 7),
                  FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: Text(_display, style: TextStyle(color: text, fontSize: 65, fontWeight: FontWeight.w600, letterSpacing: -1.5))),
                ]))),
                Container(height: 1, color: lineColor(context).withOpacity(.45)),
                SizedBox(height: 58, child: Row(children: [
                  for (final key in const ['MC', 'M+', 'M−', 'MR']) Expanded(child: TextButton(onPressed: () => _press(key), style: TextButton.styleFrom(foregroundColor: text, shape: const RoundedRectangleBorder()), child: Text(key.toLowerCase(), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500, color: muted)))),
                ])),
                Container(height: 1, color: lineColor(context).withOpacity(.45)),
                Expanded(flex: 5, child: Padding(padding: const EdgeInsets.fromLTRB(11, 10, 11, 13), child: LayoutBuilder(builder: (context, constraints) {
                  final cellHeight = (constraints.maxHeight - 16) / 5;
                  return Column(children: [for (final row in keys) Expanded(child: Row(children: [for (var i = 0; i < row.length; i++) Expanded(child: Center(child: _CalculatorKey(label: row[i], accent: ['C', '%', '⌫', '÷', '×', '−', '+', '='].contains(row[i]), highlighted: row[i] == '7', size: cellHeight.clamp(42.0, 76.0).toDouble(), onTap: () => _press(row[i]))))]))]);
                }))),
              ]),
            ),
          ),
        ),
      ])),
    );
  }
}

class _CalculatorKey extends StatelessWidget {
  const _CalculatorKey({required this.label, required this.accent, required this.highlighted, required this.size, required this.onTap});
  final String label; final bool accent; final bool highlighted; final double size; final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final active = accentColor(context);
    final foreground = accent ? active : mainText(context);
    return SizedBox(width: size, height: size, child: Material(color: highlighted ? active.withOpacity(.17) : Colors.transparent, shape: const CircleBorder(), clipBehavior: Clip.antiAlias, child: InkWell(onTap: onTap, customBorder: const CircleBorder(), child: Center(child: Text(label, style: TextStyle(color: foreground, fontSize: label.length > 1 ? 23 : 28, fontWeight: FontWeight.w400))))));
  }
}


String _unitCategoryText(String category, BuildContext context) => switch (category) {
  'Comprimento' => appText('unit_length', context),
  'Área' => appText('unit_area', context),
  'Massa' => appText('unit_mass', context),
  'Volume' => appText('unit_volume', context),
  'Tempo' => appText('unit_time', context),
  'Velocidade' => appText('unit_speed', context),
  'Dados' => appText('unit_data', context),
  'Pressão' => appText('unit_pressure', context),
  'Energia' => appText('unit_energy', context),
  'Potência' => appText('unit_power', context),
  'Frequência' => appText('unit_frequency', context),
  'Ângulo' => appText('unit_angle', context),
  'Temperatura' => appText('unit_temperature', context),
  _ => category,
};

class UnitConverterScreen extends StatefulWidget {
  const UnitConverterScreen({super.key});
  @override
  State<UnitConverterScreen> createState() => _UnitConverterScreenState();
}

class _UnitConverterScreenState extends State<UnitConverterScreen> {
  final TextEditingController _input = TextEditingController(text: '1');
  String _kind = 'Comprimento';
  String _from = 'm';
  String _to = 'km';

  static const Map<String, Map<String, double>> _factors = <String, Map<String, double>>{
    'Comprimento': {'mm': .001, 'cm': .01, 'm': 1, 'km': 1000, 'pol': .0254, 'ft': .3048, 'yd': .9144, 'mi': 1609.344},
    'Área': {'mm²': .000001, 'cm²': .0001, 'm²': 1, 'ha': 10000, 'km²': 1000000, 'ft²': .09290304, 'acre': 4046.8564224},
    'Massa': {'mg': .000001, 'g': .001, 'kg': 1, 't': 1000, 'oz': .028349523125, 'lb': .45359237},
    'Volume': {'ml': .001, 'l': 1, 'm³': 1000, 'gal': 3.785411784, 'cup': .2365882365, 'pt': .473176473},
    'Tempo': {'ms': .001, 's': 1, 'min': 60, 'h': 3600, 'dia': 86400, 'semana': 604800},
    'Velocidade': {'m/s': 1, 'km/h': .2777777778, 'mph': .44704, 'nó': .5144444444},
    'Dados': {'B': 1, 'KiB': 1024, 'MiB': 1048576, 'GiB': 1073741824, 'TiB': 1099511627776},
    'Pressão': {'Pa': 1, 'kPa': 1000, 'bar': 100000, 'atm': 101325, 'psi': 6894.757293},
    'Energia': {'J': 1, 'kJ': 1000, 'cal': 4.184, 'kcal': 4184, 'Wh': 3600, 'kWh': 3600000},
    'Potência': {'W': 1, 'kW': 1000, 'MW': 1000000, 'hp': 745.699872},
    'Frequência': {'Hz': 1, 'kHz': 1000, 'MHz': 1000000, 'GHz': 1000000000},
    'Ângulo': {'rad': 1, '°': 0.017453292519943295, 'grad': 0.015707963267948967},
  };
  static const List<String> _temperatureUnits = <String>['°C', '°F', 'K'];
  static const List<String> _categories = <String>[
    'Comprimento',
    'Área',
    'Massa',
    'Volume',
    'Tempo',
    'Velocidade',
    'Dados',
    'Pressão',
    'Energia',
    'Potência',
    'Frequência',
    'Ângulo',
    'Temperatura',
  ];

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  List<String> get _units => _kind == 'Temperatura' ? _temperatureUnits : _factors[_kind]!.keys.toList(growable: false);

  void _changeKind(String value) {
    setState(() {
      _kind = value;
      final units = _units;
      _from = units.first;
      _to = units.length > 1 ? units[1] : units.first;
    });
  }

  double _toBase(double value, String unit) {
    if (_kind != 'Temperatura') return value * _factors[_kind]![unit]!;
    return switch (unit) {
      '°F' => (value - 32) * 5 / 9,
      'K' => value - 273.15,
      _ => value,
    };
  }

  double _fromBase(double value, String unit) {
    if (_kind != 'Temperatura') return value / _factors[_kind]![unit]!;
    return switch (unit) {
      '°F' => value * 9 / 5 + 32,
      'K' => value + 273.15,
      _ => value,
    };
  }

  String _format(double value) {
    if (!value.isFinite) return '—';
    if (value.abs() >= 1e12 || (value != 0 && value.abs() < 1e-7)) return value.toStringAsPrecision(7);
    var result = value.toStringAsFixed(8);
    if (result.contains('.')) {
      result = result.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    }
    return result == '-0' ? '0' : result;
  }

  String get _result {
    final value = double.tryParse(_input.text.trim().replaceAll(',', '.'));
    if (value == null) return '—';
    return _format(_fromBase(_toBase(value, _from), _to));
  }

  void _swap() => setState(() {
        final old = _from;
        _from = _to;
        _to = old;
      });

  Future<void> _chooseUnit(String label, String selected, ValueChanged<String> onSelected) async {
    final units = _units;
    final result = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => BrowseItModalSheet(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * .78),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(padding: const EdgeInsets.fromLTRB(18, 3, 18, 8), child: Align(alignment: Alignment.centerLeft, child: Text('$label — $_kind', style: TextStyle(color: mainText(sheetContext), fontSize: 18, fontWeight: FontWeight.w700)))),
            Flexible(child: ListView.builder(shrinkWrap: true, itemCount: units.length, itemBuilder: (context, index) {
              final unit = units[index];
              final active = unit == selected;
              return ListTile(title: Text(unit, style: TextStyle(color: active ? accentColor(context) : mainText(context), fontWeight: active ? FontWeight.w700 : FontWeight.w500)), trailing: active ? AppSvgIcon('check', color: accentColor(context), size: 24) : null, onTap: () => Navigator.of(sheetContext).pop(unit));
            })),
            const SizedBox(height: 8),
          ]),
        ),
      ),
    );
    if (result != null && mounted) onSelected(result);
  }

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    final accent = accentColor(context);
    return _UtilityPage(
      title: appText('converter', context),
      icon: 'convert',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(appText('category', context), style: TextStyle(color: muted, fontSize: 12, fontWeight: FontWeight.w700)),
        const SizedBox(height: 9),
        SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
          for (final category in _categories)
            Padding(
              padding: const EdgeInsets.only(right: 5),
              child: BrowseItCategoryPill(
                label: _unitCategoryText(category, context),
                selected: _kind == category,
                onTap: () => _changeKind(category),
              ),
            ),
        ])),
        const SizedBox(height: 22),
        Text(appText('value', context), style: TextStyle(color: muted, fontSize: 12, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Container(padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11), decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(13)), child: TextField(controller: _input, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), onChanged: (_) => setState(() {}), style: TextStyle(color: text, fontSize: 28, fontWeight: FontWeight.w700), decoration: InputDecoration(border: InputBorder.none, hintText: appText('enter_value', context), hintStyle: TextStyle(color: muted), isDense: true, contentPadding: EdgeInsets.zero))),
        const SizedBox(height: 15),
        Row(children: [
          Expanded(child: _UnitCard(label: appText('from', context), value: _from, onTap: () => _chooseUnit(appText('convert_from', context), _from, (unit) => setState(() => _from = unit)))),
          const SizedBox(width: 9),
          Padding(padding: const EdgeInsets.only(top: 19), child: Material(color: pillColor(context), shape: const CircleBorder(), child: InkWell(customBorder: const CircleBorder(), onTap: _swap, child: SizedBox(width: 43, height: 43, child: Center(child: AppSvgIcon('transfer-horizontal', color: accent, size: 21)))))),
          const SizedBox(width: 9),
          Expanded(child: _UnitCard(label: appText('to', context), value: _to, onTap: () => _chooseUnit(appText('convert_to', context), _to, (unit) => setState(() => _to = unit)))),
        ]),
        const SizedBox(height: 20),
        Container(padding: const EdgeInsets.fromLTRB(17, 16, 17, 16), decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(14), border: Border.all(color: lineColor(context).withOpacity(.35))), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(appText('result', context), style: TextStyle(color: muted, fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [Expanded(child: Text(_result, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: text, fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -.5))), Text(_to, style: TextStyle(color: accent, fontSize: 16, fontWeight: FontWeight.w700))]),
          const SizedBox(height: 9),
          Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: _result == '—' ? null : () => Clipboard.setData(ClipboardData(text: _result)), icon: AppSvgIcon('copy', color: accent, size: 17), label: Text(appText('copy_result', context), style: TextStyle(color: accent, fontSize: 12)))),
        ])),
        const SizedBox(height: 10),
        Text(appText('auto_calculate', context), style: TextStyle(color: muted, fontSize: 11.5, height: 1.4)),
      ]),
    );
  }
}

class _UnitCard extends StatelessWidget {
  const _UnitCard({required this.label, required this.value, required this.onTap});
  final String label;
  final String value;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(label, style: TextStyle(color: mutedText(context), fontSize: 12, fontWeight: FontWeight.w700)),
    const SizedBox(height: 6),
    Material(color: settingsCardColor(context), borderRadius: BorderRadius.circular(12), child: InkWell(borderRadius: BorderRadius.circular(12), onTap: onTap, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 14), child: Row(children: [Expanded(child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(context), fontSize: 14, fontWeight: FontWeight.w700))), AppSvgIcon('chevron-down', color: mutedText(context), size: 17)])))),
  ]);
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
  Widget build(BuildContext context) => _UtilityPage(title: appText('stopwatch', context), icon: 'timer', child: Column(children: [
    const SizedBox(height: 40), Text(_time, style: TextStyle(color: mainText(context), fontSize: 47, fontWeight: FontWeight.w300)), const SizedBox(height: 34),
    Row(children: [Expanded(child: OutlinedButton(onPressed: _reset, child: Text(appText('reset', context)))), const SizedBox(width: 12), Expanded(child: FilledButton(onPressed: _toggle, child: Text(_watch.isRunning ? appText('pause', context) : appText('start', context))))]),
  ]));
}

class _UtilityPage extends StatelessWidget {
  const _UtilityPage({required this.title, required this.icon, required this.child});
  final String title, icon;
  final Widget child;
  @override
  Widget build(BuildContext context) => Scaffold(backgroundColor: pageBg(context), body: SafeArea(child: Column(children: [
    Padding(padding: const EdgeInsets.fromLTRB(18, 15, 18, 18), child: Row(children: [GestureDetector(onTap: () => Navigator.of(context).maybePop(), child: AppSvgIcon('back', color: mainText(context), size: 24)), const SizedBox(width: 14), Expanded(child: Text(title, style: TextStyle(color: mainText(context), fontSize: 25, fontWeight: FontWeight.w700))), AppSvgIcon(icon, color: mainText(context), size: 23)])),
    Expanded(
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: ColoredBox(
          color: softColor(context),
          child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(18, 16, 18, 28), child: child),
        ),
      ),
    ),
  ])));
}
