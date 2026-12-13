import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../widgets/browseit_snackbar.dart';
import '../auth_service.dart';
import '../localization.dart';
import '../theme.dart';
import '../widgets/material_symbols.dart';
import '../widgets/looply_loader.dart';

import 'package:flutter/material.dart' as flutter_material show SnackBar;
enum _AuthBusy { none, email, google }

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _ownerSetupCodeController = TextEditingController();
  final FocusNode _nameFocus = FocusNode();
  final FocusNode _emailFocus = FocusNode();
  final FocusNode _passwordFocus = FocusNode();
  final FocusNode _ownerCodeFocus = FocusNode();
  _AuthBusy _busy = _AuthBusy.none;
  bool _obscurePassword = true;
  bool _registerMode = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _ownerSetupCodeController.dispose();
    _nameFocus.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _ownerCodeFocus.dispose();
    super.dispose();
  }

  Future<void> _googleSignIn() async {
    setState(() => _busy = _AuthBusy.google);
    try {
      await authController.signInWithGoogle();
      if (!mounted) return;
      if (authController.value != null) Navigator.of(context).pop();
    } on PlatformException catch (error) {
      if (mounted) _showMessage(_googleErrorMessage(error));
    } catch (error) {
      if (mounted) {
        _showMessage(
          error.toString().replaceFirst('Bad state: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = _AuthBusy.none);
    }
  }

  String _googleErrorMessage(PlatformException error) {
    if (error.code == 'google_web_client_id_missing') {
      return 'Falta criar um OAuth Client ID do tipo Web no Google Cloud e colocá-lo em BROWSEIT_GOOGLE_WEB_CLIENT_ID. O Client ID Android sozinho não emite o ID token destinado ao Worker.';
    }
    if (error.code == 'google_cancelled') {
      return 'O início de sessão Google foi cancelado.';
    }
    final message = error.message?.toLowerCase() ?? '';
    if (message.contains('developer_error') || message.contains('10')) {
      return 'Configuração OAuth Android incompleta: confirma o package com.looply.browser.app e a SHA-1 do certificado usado para assinar esta build.';
    }
    return error.message ?? 'O início de sessão Google falhou.';
  }

  Future<void> _emailSignIn() async {
    if (_busy != _AuthBusy.none) return;
    setState(() => _busy = _AuthBusy.email);
    try {
      if (_registerMode) {
        await authController.registerWithEmail(
          displayName: _nameController.text,
          email: _emailController.text,
          password: _passwordController.text,
          ownerSetupCode: _ownerSetupCodeController.text,
        );
      } else {
        await authController.signInWithEmail(
          _emailController.text,
          _passwordController.text,
        );
      }
      if (mounted && authController.value != null) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      _showMessage(error.toString().replaceFirst('Bad state: ', '').replaceFirst('Invalid argument(s): ', ''));
    } finally {
      if (mounted) setState(() => _busy = _AuthBusy.none);
    }
  }

  void _toggleRegisterMode() {
    if (_busy != _AuthBusy.none) return;
    setState(() => _registerMode = !_registerMode);
  }

  void _showMessage(String message) {
    showBrowseItSnackbar(context, 
      flutter_material.SnackBar(content: Text(message)),
    );
  }

  /// Campo neutro: mantém o fundo do app sem linhas azuis ao receber foco.
  Widget _dashedField({
    required FocusNode focusNode,
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    Widget? suffixIcon,
    bool obscureText = false,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
    List<String>? autofillHints,
    ValueChanged<String>? onSubmitted,
  }) {
    final base = lineColor(context);
    final textColor = mainText(context);
    final muted = mutedText(context);
    final enabled = _busy == _AuthBusy.none;

    return AnimatedBuilder(
      animation: focusNode,
      builder: (context, child) => AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: pillColor(context),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: base.withOpacity(focusNode.hasFocus && enabled ? .95 : .62),
            width: focusNode.hasFocus && enabled ? 1.15 : .9,
          ),
        ),
        child: child,
      ),
      child: Theme(
        data: Theme.of(context).copyWith(
          textSelectionTheme: TextSelectionThemeData(
            cursorColor: muted,
            selectionColor: muted.withOpacity(.22),
            selectionHandleColor: muted,
          ),
        ),
        child: TextField(
          controller: controller,
          focusNode: focusNode,
          enabled: enabled,
          obscureText: obscureText,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          autofillHints: autofillHints,
          onSubmitted: onSubmitted,
          cursorColor: muted,
          style: TextStyle(color: textColor, fontSize: 14),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: muted.withOpacity(.85), fontSize: 14),
            prefixIcon: AppMaterialIcon(icon, size: 20, color: muted),
            suffixIcon: suffixIcon,
            filled: false,
            isCollapsed: false,
            contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 17),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            errorBorder: InputBorder.none,
            focusedErrorBorder: InputBorder.none,
            disabledBorder: InputBorder.none,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = mainText(context);
    final muted = mutedText(context);
    final accent = accentColor(context);
    final anyBusy = _busy != _AuthBusy.none;
    final emailBusy = _busy == _AuthBusy.email;
    final googleBusy = _busy == _AuthBusy.google;

    return Scaffold(
      backgroundColor: pageBg(context),
      appBar: AppBar(
        toolbarHeight: 62,
        automaticallyImplyLeading: false,
        backgroundColor: pageBg(context),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleSpacing: 0,
        centerTitle: false,
        title: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Título verdadeiramente centrado, independente do botão fechar.
              Text(
                appText('auth_title'),
                style: TextStyle(
                  color: text,
                  fontSize: 26,
                  fontWeight: FontWeight.w500,
                  letterSpacing: -.2,
                  height: 1.15,
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: AppBackButton(
                  tooltip: appText('back'),
                  onPressed: () => Navigator.of(context).maybePop(),
                  color: text,
                  buttonSize: 40,
                  size: 21,
                ),
              ),
            ],
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: AutofillGroup(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 82,
                        height: 82,
                        decoration: BoxDecoration(
                          color: pillColor(context),
                          shape: BoxShape.circle,
                        ),
                        padding: const EdgeInsets.all(7),
                        child: ClipOval(
                          child: Image.asset(
                            'assets/images/looply_icon.png',
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      appText('welcome'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: text,
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      appText('sign_in_intro'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: muted, fontSize: 13, height: 1.45),
                    ),
                    const SizedBox(height: 30),
                    if (_registerMode) ...[
                      _dashedField(
                        controller: _nameController,
                        focusNode: _nameFocus,
                        hint: 'Nome completo',
                        icon: AppIcons.person,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.name],
                        onSubmitted: (_) => _emailFocus.requestFocus(),
                      ),
                      const SizedBox(height: 13),
                    ],
                    _dashedField(
                      controller: _emailController,
                      focusNode: _emailFocus,
                      hint: appText('email'),
                      icon: AppIcons.envelopeSimple,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.username, AutofillHints.email],
                      onSubmitted: (_) => _passwordFocus.requestFocus(),
                    ),
                    const SizedBox(height: 13),
                    _dashedField(
                      controller: _passwordController,
                      focusNode: _passwordFocus,
                      hint: _registerMode ? 'Palavra-passe (mínimo 10 caracteres)' : appText('password'),
                      icon: AppIcons.lockSimple,
                      obscureText: _obscurePassword,
                      textInputAction: _registerMode ? TextInputAction.next : TextInputAction.done,
                      autofillHints: _registerMode
                          ? const [AutofillHints.newPassword]
                          : const [AutofillHints.password],
                      onSubmitted: (_) {
                        if (_registerMode) {
                          _ownerCodeFocus.requestFocus();
                        } else if (!anyBusy) {
                          _emailSignIn();
                        }
                      },
                      suffixIcon: IconButton(
                        tooltip: _obscurePassword
                            ? appText('show_password')
                            : appText('hide_password'),
                        onPressed: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                        icon: AppMaterialIcon(
                          _obscurePassword
                              ? AppIcons.eye
                              : AppIcons.eyeSlash,
                          size: 20,
                          color: muted,
                        ),
                      ),
                    ),
                    if (_registerMode) ...[
                      const SizedBox(height: 13),
                      _dashedField(
                        controller: _ownerSetupCodeController,
                        focusNode: _ownerCodeFocus,
                        hint: 'Código do primeiro administrador (opcional)',
                        icon: AppIcons.key,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) { if (!anyBusy) _emailSignIn(); },
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'A conta principal é ativada automaticamente pelo Google. Para ativá-la por email é necessário o código inicial; as restantes contas são registadas como autores.',
                        style: TextStyle(color: muted, fontSize: 11.5, height: 1.35),
                      ),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        onPressed: anyBusy ? null : _emailSignIn,
                        style: FilledButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: accent.withOpacity(.45),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                        child: emailBusy
                            ? const BrowseItLoader(size: 21, strokeWidth: 2)
                            : Text(
                                _registerMode ? 'Criar conta' : 'Entrar',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 9),
                    Center(
                      child: TextButton(
                        onPressed: anyBusy ? null : _toggleRegisterMode,
                        child: Text(
                          _registerMode ? 'Já tens uma conta? Entrar' : 'Não tens uma conta? Criar conta',
                          style: TextStyle(color: accent, fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(child: Divider(color: lineColor(context))),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 13),
                          child: Text(
                            'ou',
                            style: TextStyle(color: muted, fontSize: 12),
                          ),
                        ),
                        Expanded(child: Divider(color: lineColor(context))),
                      ],
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 52,
                      child: OutlinedButton(
                        onPressed: anyBusy ? null : _googleSignIn,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: text,
                          side: BorderSide(color: lineColor(context)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        child: googleBusy
                            ? const Center(child: BrowseItLoader(size: 27, strokeWidth: 2.2))
                            // Estado normal: logo + texto.
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  SvgPicture.asset(
                                    'assets/icons/svg/ai-models/google.svg',
                                    width: 18,
                                    height: 18,
                                    fit: BoxFit.contain,
                                  ),
                                  const SizedBox(width: 10),
                                  Text(appText('continue_google')),
                                ],
                              ),
                      ),
                    ),
                    // auth_info removido a pedido.
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
