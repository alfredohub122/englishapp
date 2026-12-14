import 'dart:async';
import 'dart:convert';
import 'package:currency_picker/currency_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/looply_loader.dart';

class CurrencyExchangeScreen extends StatefulWidget {
  const CurrencyExchangeScreen({super.key});
  @override
  State<CurrencyExchangeScreen> createState() => _CurrencyExchangeScreenState();
}

class _CurrencyExchangeScreenState extends State<CurrencyExchangeScreen> {
  final TextEditingController _amount = TextEditingController(text: '1');
  String _from = 'USD';
  String _to = 'AOA';
  double? _rate;
  String? _rateDate;
  String? _error;
  bool _loading = true;
  Timer? _debounce;

  @override
  void initState() { super.initState(); _loadRate(); }
  @override
  void dispose() { _debounce?.cancel(); _amount.dispose(); super.dispose(); }

  double? get _amountValue => double.tryParse(_amount.text.trim().replaceAll(',', '.'));
  String get _result {
    final amount = _amountValue;
    if (amount == null || _rate == null) return '—';
    return (amount * _rate!).toStringAsFixed(_to == 'JPY' || _to == 'KRW' ? 0 : 2);
  }

  Future<void> _loadRate() async {
    if (_from == _to) { setState(() { _rate = 1; _rateDate = DateTime.now().toIso8601String().substring(0, 10); _loading = false; _error = null; }); return; }
    setState(() { _loading = true; _error = null; });
    try {
      final uri = Uri.https('api.frankfurter.dev', '/v2/rate/${_from.toLowerCase()}/${_to.toLowerCase()}');
      final response = await http.get(uri, headers: const {'Accept':'application/json'}).timeout(const Duration(seconds: 12));
      final data = jsonDecode(response.body);
      if (response.statusCode != 200 || data is! Map || data['rate'] is! num) {
        throw StateError(data is Map ? (data['message']?.toString() ?? 'Cotação indisponível para este par.') : 'Cotação indisponível.');
      }
      if (!mounted) return;
      setState(() { _rate = (data['rate'] as num).toDouble(); _rateDate = data['date']?.toString(); _loading = false; });
    } catch (error) {
      if (!mounted) return;
      setState(() { _error = error.toString().replaceFirst('Bad state: ', ''); _loading = false; _rate = null; });
    }
  }

  Future<void> _chooseCurrency({required bool source}) async {
    showCurrencyPicker(
      context: context,
      showFlag: true,
      showCurrencyName: true,
      showCurrencyCode: true,
      showSearchField: true,
      favorite: const ['AOA','USD','EUR','GBP','ZAR','BRL'],
      onSelect: (Currency currency) {
        setState(() { if (source) _from = currency.code; else _to = currency.code; });
        unawaited(_loadRate());
      },
      theme: CurrencyPickerThemeData(
        backgroundColor: settingsCardColor(context),
        titleTextStyle: TextStyle(color: mainText(context), fontSize: 17, fontWeight: FontWeight.w700),
        subtitleTextStyle: TextStyle(color: mutedText(context), fontSize: 13),
        bottomSheetHeight: MediaQuery.sizeOf(context).height * .72,
        inputDecoration: InputDecoration(
          hintText: 'Pesquisar moeda',
          prefixIcon: const Icon(Icons.search),
          filled: true,
          fillColor: pillColor(context),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = mainText(context), muted = mutedText(context), accent = accentColor(context);
    return Scaffold(
      backgroundColor: pageBg(context),
      appBar: AppBar(title: const Text('Câmbio')),
      body: ListView(padding: const EdgeInsets.fromLTRB(18, 14, 18, 28), children: [
        Text('Valor a converter', style: TextStyle(color: muted, fontSize: 12, fontWeight: FontWeight.w700)),
        const SizedBox(height: 9),
        Container(
          decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(999)),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
          child: TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9,.]'))],
            onChanged: (_) => setState(() {}),
            style: TextStyle(color: text, fontSize: 28, fontWeight: FontWeight.w800),
            decoration: InputDecoration(hintText: '0,00', border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, isDense: true, contentPadding: const EdgeInsets.symmetric(vertical: 13), hintStyle: TextStyle(color: muted)),
          ),
        ),
        const SizedBox(height: 20),
        Row(children: [
          Expanded(child: _CurrencyButton(label: 'De', code: _from, onTap: () => _chooseCurrency(source: true))),
          const SizedBox(width: 9),
          Padding(padding: const EdgeInsets.only(top: 18), child: Material(color: pillColor(context), shape: const CircleBorder(), child: InkWell(customBorder: const CircleBorder(), onTap: () { setState(() { final v=_from;_from=_to;_to=v; }); unawaited(_loadRate()); }, child: SizedBox(width: 44,height:44,child: Center(child: AppSvgIcon('transfer-horizontal',size:21,color:accent)))))),
          const SizedBox(width: 9),
          Expanded(child: _CurrencyButton(label: 'Para', code: _to, onTap: () => _chooseCurrency(source: false))),
        ]),
        const SizedBox(height: 22),
        Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(24)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Resultado estimado', style: TextStyle(color: muted, fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 9),
          if (_loading) const BrowseItLoader(size: 22, strokeWidth: 2)
          else Text(_result, style: TextStyle(color: text, fontSize: 32, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(_to, style: TextStyle(color: accent, fontWeight: FontWeight.w700)),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(color: Color(0xFFE36B6B), fontSize: 12))),
          if (_rate != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text('1 $_from = ${_rate!.toStringAsFixed(6)} $_to · referência de ${_rateDate ?? 'data não indicada'}', style: TextStyle(color: muted, fontSize: 11.5, height: 1.4))),
          Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: _loading ? null : _loadRate, icon: const Icon(Icons.refresh, size: 17), label: const Text('Atualizar cotação'))),
        ])),
        const SizedBox(height: 12),
        Text('Cotações de referência diárias. Não são cotações em tempo real nem garantem o valor praticado por bancos, casas de câmbio ou serviços de transferência.', style: TextStyle(color: muted, fontSize: 11.5, height: 1.4)),
      ]),
    );
  }
}

class _CurrencyButton extends StatelessWidget {
  const _CurrencyButton({required this.label, required this.code, required this.onTap});
  final String label, code; final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(label, style: TextStyle(color: mutedText(context), fontSize: 12, fontWeight: FontWeight.w700)),
    const SizedBox(height: 7),
    Material(color: settingsCardColor(context), borderRadius: BorderRadius.circular(999), child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(999), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 15), child: Row(children: [Expanded(child: Text(code, style: TextStyle(color: mainText(context), fontWeight: FontWeight.w800, fontSize: 15))), AppSvgIcon('chevron-down', color: mutedText(context), size: 16)])))),
  ]);
}
