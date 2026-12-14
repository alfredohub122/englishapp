import 'package:flutter/material.dart';

import '../auth_service.dart';
import '../cloud_sync.dart';
import '../theme.dart';
import '../widgets/app_svg_icon.dart';
import '../widgets/looply_loader.dart';
import '../shell/slide_up_push_route.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  late Future<Map<String, dynamic>> _future = BrowseItCloudSync.myAccountProfile();
  final TextEditingController _legalName = TextEditingController();
  final TextEditingController _birthDate = TextEditingController();
  final TextEditingController _bio = TextEditingController();
  bool _loadedFields = false;
  bool _saving = false;
  bool _syncing = false;
  bool _signingOut = false;
  bool _syncDone = false;

  void _reload() {
    setState(() {
      _loadedFields = false;
      _future = BrowseItCloudSync.myAccountProfile();
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await BrowseItCloudSync.updateAccountProfile(
        legalName: _legalName.text.trim(),
        dateOfBirth: _birthDate.text.trim(),
        bio: _bio.text.trim(),
      );
      BrowseItCloudSync.scheduleAppBackup();
      await BrowseItCloudSync.syncAppBackup();
      if (!mounted) return;
      _reload();
      _notice('Dados da conta atualizados.');
    } catch (error) {
      if (mounted) _notice(error.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _sync() async {
    if (_syncing) return;
    setState(() { _syncing = true; _syncDone = false; });
    try {
      await BrowseItCloudSync.syncAppBackup();
      if (!mounted) return;
      setState(() => _syncDone = true);
      _notice('Os dados desta conta foram sincronizados.');
    } catch (error) {
      if (mounted) _notice('Falha na sincronização: ${error.toString().replaceFirst('Bad state: ', '')}');
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<void> _signOut() async {
    if (_signingOut) return;
    setState(() => _signingOut = true);
    try {
      await authController.signOut();
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (error) {
      if (mounted) _notice('Não foi possível terminar sessão: $error');
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  void _notice(String message) {
    if (!mounted) return;
    // Mensagem simples, sem modal ou AlertDialog.
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;
    late OverlayEntry entry;
    entry = OverlayEntry(builder: (_) => Positioned(
      left: 20, right: 20, bottom: 34,
      child: IgnorePointer(child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(16), border: Border.all(color: lineColor(context).withOpacity(.55))),
          child: Text(message, textAlign: TextAlign.center, style: TextStyle(color: mainText(context), fontSize: 12.5, fontWeight: FontWeight.w600)),
        ),
      ),
    ));
    overlay.insert(entry);
    Future<void>.delayed(const Duration(seconds: 2), () { if (entry.mounted) entry.remove(); });
  }

  @override
  void dispose() {
    _legalName.dispose();
    _birthDate.dispose();
    _bio.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = authController.value;
    final bg = pageBg(context);
    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 18, 12),
          child: Row(children: [
            GestureDetector(onTap: () => Navigator.of(context).maybePop(), child: SizedBox(width: 42, height: 42, child: Center(child: AppSvgIcon('back', color: mainText(context), size: 24)))),
            const SizedBox(width: 8),
            Expanded(child: Text('Conta', style: TextStyle(color: mainText(context), fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -.3))),
            GestureDetector(onTap: _reload, child: Padding(padding: const EdgeInsets.all(8), child: AppSvgIcon('refresh', size: 22, color: mutedText(context)))),
          ]),
        ),
        Expanded(child: FutureBuilder<Map<String, dynamic>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) return const Center(child: BrowseItLoader(size: 28));
            if (snapshot.hasError) return _AccountError(message: snapshot.error.toString(), onRetry: _reload);
            final profile = snapshot.data ?? <String, dynamic>{};
            if (!_loadedFields) {
              _legalName.text = profile['legalName']?.toString() ?? '';
              _birthDate.text = profile['dateOfBirth']?.toString() ?? '';
              _bio.text = profile['bio']?.toString() ?? '';
              _loadedFields = true;
            }
            final photo = profile['photoUrl']?.toString() ?? user?.photoUrl;
            final name = (profile['displayName']?.toString().trim().isNotEmpty ?? false)
                ? profile['displayName'].toString() : (user?.displayName?.trim().isNotEmpty == true ? user!.displayName! : 'Conta BrowseIt');
            final verification = profile['verificationStatus']?.toString() ?? 'incomplete';
            final monetizationFuture = BrowseItCloudSync.myMonetization();
            return ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 34),
              children: [
                Container(
                  padding: const EdgeInsets.all(17),
                  decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(22)),
                  child: Row(children: [
                    ClipOval(child: SizedBox(width: 76, height: 76, child: photo != null && photo.isNotEmpty
                        ? Image.network(photo, fit: BoxFit.cover, errorBuilder: (_, __, ___) => _avatarFallback())
                        : _avatarFallback())),
                    const SizedBox(width: 15),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(context), fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -.4)),
                      const SizedBox(height: 4),
                      Text(user?.email ?? profile['email']?.toString() ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: mutedText(context), fontSize: 12)),
                      const SizedBox(height: 8),
                      _VerificationStatus(status: verification),
                    ])),
                  ]),
                ),
                const SizedBox(height: 22),
                Text('Dados da conta', style: TextStyle(color: mainText(context), fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                _AccountInput(label: 'Nome completo', hint: 'Nome legal completo', controller: _legalName),
                const SizedBox(height: 10),
                _AccountInput(label: 'Data de nascimento', hint: 'AAAA-MM-DD', controller: _birthDate, keyboardType: TextInputType.datetime),
                const SizedBox(height: 10),
                _AccountInput(label: 'Biografia', hint: 'Escreve uma breve apresentação', controller: _bio, maxLines: 3),
                const SizedBox(height: 9),
                Text('Os dados pessoais ficam privados. O envio dos dados permite solicitar verificação, mas não significa que a identidade já esteja verificada.', style: TextStyle(color: mutedText(context), fontSize: 11.5, height: 1.45)),
                const SizedBox(height: 13),
                _AccountAction(label: _saving ? 'A guardar…' : 'Guardar dados', icon: 'check-circle', onTap: _saving ? null : _save, primary: true),
                const SizedBox(height: 22),
                Text('Conta e privacidade', style: TextStyle(color: mainText(context), fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 9),
                _AccountAction(label: 'Notificações', icon: 'mail', onTap: () => Navigator.of(context).push<void>(BrowseItSlideUpRoute<void>(builder: (_) => const NotificationsScreen()))),
                const SizedBox(height: 9),
                _AccountAction(label: _syncing ? 'A sincronizar…' : (_syncDone ? 'Sincronizado' : 'Sincronizar dados da conta'), icon: 'refresh', onTap: _syncing ? null : _sync),
                FutureBuilder<Map<String, dynamic>>(
                  future: monetizationFuture,
                  builder: (context, monetizationSnapshot) {
                    final enabled = monetizationSnapshot.data?['enabled'] == true;
                    if (!enabled) return const SizedBox.shrink();
                    return Padding(padding: const EdgeInsets.only(top: 16), child: Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(16)), child: Row(children: [AppSvgIcon('wallet', color: const Color(0xFF61BD7A), size: 22), const SizedBox(width: 10), Expanded(child: Text('A tua conta está habilitada para monetização.', style: TextStyle(color: mainText(context), fontSize: 12.5, fontWeight: FontWeight.w600)))])));
                  },
                ),
                const SizedBox(height: 22),
                GestureDetector(onTap: _signingOut ? null : _signOut, child: Container(height: 52, alignment: Alignment.center, decoration: BoxDecoration(border: Border.all(color: const Color(0x66D75A5A)), borderRadius: BorderRadius.circular(16)), child: Text(_signingOut ? 'A terminar sessão…' : 'Terminar sessão', style: const TextStyle(color: Color(0xFFE67878), fontSize: 13.5, fontWeight: FontWeight.w800)))),
              ],
            );
          },
        )),
      ])),
    );
  }

  Widget _avatarFallback() => Container(color: pillColor(context), alignment: Alignment.center, child: AppSvgIcon('profile-bold', color: mutedText(context), size: 43));
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late Future<List<Map<String, dynamic>>> _future = BrowseItCloudSync.fetchNotifications();
  bool _unreadOnly = false;
  final Set<String> _expanded = <String>{};
  bool _markingAll = false;
  void _reload() => setState(() => _future = BrowseItCloudSync.fetchNotifications());

  Future<void> _openMessage(Map<String, dynamic> item) async {
    final id = item['id']?.toString() ?? '';
    if (id.isEmpty) return;
    if (item['read_at'] == null) {
      try { await BrowseItCloudSync.markNotificationRead(id); } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      if (_expanded.contains(id)) { _expanded.remove(id); } else { _expanded.add(id); }
      _future = BrowseItCloudSync.fetchNotifications();
    });
  }

  Future<void> _markAll() async {
    if (_markingAll) return;
    setState(() => _markingAll = true);
    try { await BrowseItCloudSync.markAllNotificationsRead(); _reload(); }
    catch (error) { if (mounted) _notice(error.toString()); }
    finally { if (mounted) setState(() => _markingAll = false); }
  }

  void _notice(String message) {
    if (!mounted) return;
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;
    late OverlayEntry entry;
    entry = OverlayEntry(builder: (_) => Positioned(left: 20, right: 20, bottom: 28, child: IgnorePointer(child: Container(padding: const EdgeInsets.all(13), decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(15)), child: Text(message, textAlign: TextAlign.center, style: TextStyle(color: mainText(context), fontSize: 12))))));
    overlay.insert(entry);
    Future<void>.delayed(const Duration(seconds: 2), () { if (entry.mounted) entry.remove(); });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: pageBg(context),
    body: SafeArea(child: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(12, 8, 16, 12), child: Row(children: [
        GestureDetector(onTap: () => Navigator.of(context).maybePop(), child: SizedBox(width: 42, height: 42, child: Center(child: AppSvgIcon('back', color: mainText(context), size: 24)))),
        const SizedBox(width: 8),
        Expanded(child: Text('Notificações', style: TextStyle(color: mainText(context), fontSize: 20, fontWeight: FontWeight.w800))),
        GestureDetector(onTap: _markingAll ? null : _markAll, child: Padding(padding: const EdgeInsets.all(8), child: Text('Ler tudo', style: TextStyle(color: accentColor(context), fontSize: 12, fontWeight: FontWeight.w800)))),
      ])),
      Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: _NotificationPills(selected: _unreadOnly, onChanged: (value) => setState(() => _unreadOnly = value))),
      Expanded(child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) return const Center(child: BrowseItLoader(size: 27));
          if (snapshot.hasError) return Center(child: Text('Não foi possível carregar as notificações.', style: TextStyle(color: mutedText(context))));
          final all = snapshot.data ?? const <Map<String, dynamic>>[];
          final rows = _unreadOnly ? all.where((item) => item['read_at'] == null).toList() : all;
          if (rows.isEmpty) return Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [AppSvgIcon('mail', color: mutedText(context), size: 34), const SizedBox(height: 12), Text('A caixa está vazia', style: TextStyle(color: mainText(context), fontWeight: FontWeight.w800)), const SizedBox(height: 5), Text('As mensagens enviadas pela administração aparecem aqui.', textAlign: TextAlign.center, style: TextStyle(color: mutedText(context), fontSize: 12))])));
          return ListView.separated(padding: const EdgeInsets.fromLTRB(14, 0, 14, 25), itemCount: rows.length, separatorBuilder: (_, __) => const SizedBox(height: 8), itemBuilder: (context, index) {
            final item = rows[index];
            final id = item['id']?.toString() ?? '';
            final unread = item['read_at'] == null;
            final expanded = _expanded.contains(id);
            final created = item['created_at'] is num ? DateTime.fromMillisecondsSinceEpoch((item['created_at'] as num).toInt() * 1000) : null;
            return GestureDetector(onTap: () => _openMessage(item), child: AnimatedContainer(duration: const Duration(milliseconds: 160), padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(17), border: Border.all(color: unread ? accentColor(context).withOpacity(.4) : lineColor(context).withOpacity(.5))), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [Container(width: 40, height: 40, decoration: BoxDecoration(color: pillColor(context), shape: BoxShape.circle), child: Center(child: AppSvgIcon('mail', color: unread ? accentColor(context) : mutedText(context), size: 20))), const SizedBox(width: 11), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(item['title']?.toString() ?? 'Mensagem BrowseIt', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: mainText(context), fontSize: 13.5, fontWeight: unread ? FontWeight.w800 : FontWeight.w600)), const SizedBox(height: 4), Text('${item['sender'] ?? 'BrowseIt'} · ${item['category'] ?? 'Geral'} · ${created == null ? 'Recentemente' : _relative(created)}', style: TextStyle(color: mutedText(context), fontSize: 10.5))])), if (unread) Container(width: 8, height: 8, decoration: BoxDecoration(color: accentColor(context), shape: BoxShape.circle))]),
              if (expanded) ...[const SizedBox(height: 12), Container(height: 1, color: lineColor(context).withOpacity(.5)), const SizedBox(height: 11), Text(item['body']?.toString() ?? '', style: TextStyle(color: mainText(context), fontSize: 13, height: 1.5))],
            ])));
          });
        },
      )),
    ])),
  );

  String _relative(DateTime date) {
    final d = DateTime.now().difference(date.toLocal());
    if (d.inMinutes < 1) return 'Agora';
    if (d.inHours < 1) return 'há ${d.inMinutes} min';
    if (d.inDays < 1) return 'há ${d.inHours} h';
    if (d.inDays < 7) return 'há ${d.inDays} d';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}';
  }
}

class _NotificationPills extends StatelessWidget {
  const _NotificationPills({required this.selected, required this.onChanged});
  final bool selected;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.all(4), decoration: BoxDecoration(color: pillColor(context), borderRadius: BorderRadius.circular(99)), child: Row(children: [
    Expanded(child: _pill(context, 'Todas', false)),
    Expanded(child: _pill(context, 'Não lidas', true)),
  ]));
  Widget _pill(BuildContext context, String label, bool value) => GestureDetector(onTap: () => onChanged(value), child: AnimatedContainer(duration: const Duration(milliseconds: 180), height: 38, alignment: Alignment.center, decoration: BoxDecoration(color: selected == value ? settingsCardColor(context) : Colors.transparent, borderRadius: BorderRadius.circular(99)), child: Text(label, style: TextStyle(color: selected == value ? mainText(context) : mutedText(context), fontSize: 12, fontWeight: FontWeight.w700))));
}

class _AccountInput extends StatelessWidget {
  const _AccountInput({required this.label, required this.hint, required this.controller, this.maxLines = 1, this.keyboardType});
  final String label, hint;
  final TextEditingController controller;
  final int maxLines;
  final TextInputType? keyboardType;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Padding(padding: const EdgeInsets.only(left: 3, bottom: 6), child: Text(label, style: TextStyle(color: mutedText(context), fontSize: 11.5, fontWeight: FontWeight.w700))),
    Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), decoration: BoxDecoration(color: settingsCardColor(context), borderRadius: BorderRadius.circular(15), border: Border.all(color: lineColor(context).withOpacity(.55))), child: TextField(controller: controller, maxLines: maxLines, keyboardType: keyboardType, style: TextStyle(color: mainText(context), fontSize: 13), decoration: InputDecoration(hintText: hint, hintStyle: TextStyle(color: mutedText(context), fontSize: 12), border: InputBorder.none, isDense: true))),
  ]);
}

class _AccountAction extends StatelessWidget {
  const _AccountAction({required this.label, required this.icon, required this.onTap, this.primary = false});
  final String label, icon;
  final VoidCallback? onTap;
  final bool primary;
  @override
  Widget build(BuildContext context) => GestureDetector(onTap: onTap, child: Container(height: 51, padding: const EdgeInsets.symmetric(horizontal: 16), decoration: BoxDecoration(color: primary ? mainText(context) : settingsCardColor(context), borderRadius: BorderRadius.circular(99), border: primary ? null : Border.all(color: lineColor(context).withOpacity(.45))), child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [AppSvgIcon(icon, size: 20, color: primary ? pageBg(context) : mainText(context)), const SizedBox(width: 9), Text(label, style: TextStyle(color: primary ? pageBg(context) : mainText(context), fontSize: 12.5, fontWeight: FontWeight.w800))])));
}

class _VerificationStatus extends StatelessWidget {
  const _VerificationStatus({required this.status});
  final String status;
  @override
  Widget build(BuildContext context) {
    final verified = status == 'verified';
    final submitted = status == 'submitted';
    final label = verified ? 'Conta verificada' : submitted ? 'Verificação em análise' : status == 'rejected' ? 'Verificação recusada' : 'Verificação incompleta';
    final color = verified ? const Color(0xFF55B978) : submitted ? const Color(0xFFE2A94B) : mutedText(context);
    return Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), decoration: BoxDecoration(color: color.withOpacity(.12), borderRadius: BorderRadius.circular(99)), child: Text(label, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800)));
  }
}

class _AccountError extends StatelessWidget {
  const _AccountError({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [Text('Não foi possível carregar a conta.', style: TextStyle(color: mainText(context), fontWeight: FontWeight.w800)), const SizedBox(height: 6), Text(message, textAlign: TextAlign.center, style: TextStyle(color: mutedText(context), fontSize: 11)), const SizedBox(height: 14), GestureDetector(onTap: onRetry, child: Text('Tentar novamente', style: TextStyle(color: accentColor(context), fontWeight: FontWeight.w800)))])));
}
