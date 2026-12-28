import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../shared/widgets/app_snackbar.dart';
import '../data/auth_service.dart';
import '../../../core/localization/app_localization.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_bar_surface.dart';
import '../../../shared/widgets/material_symbols.dart';
import '../../../shared/widgets/app_loader.dart';

import 'package:flutter/material.dart' as flutter_material show SnackBar;
enum _AuthBusy { none, email, google }

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final FocusNode _emailFocus = FocusNode();
  final FocusNode _passwordFocus = FocusNode();
  _AuthBusy _busy = _AuthBusy.none;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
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
    } catch (_) {
      if (mounted) {
        _showMessage(
          appText('google_signin_failed', context),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = _AuthBusy.none);
    }
  }

  String _googleErrorMessage(PlatformException error) {
    if (error.code == 'google_web_client_id_missing') {
      return appText('google_web_client_missing', context);
    }
    if (error.code == 'google_cancelled') {
      return appText('google_cancelled_message', context);
    }
    final message = error.message?.toLowerCase() ?? '';
    if (message.contains('developer_error') || message.contains('10')) {
      return appText('google_oauth_setup_error', context);
    }
    return error.message ?? appText('google_signin_failed', context);
  }

  Future<void> _emailSignIn() async {
    setState(() => _busy = _AuthBusy.email);
    try {
      await authController.signInWithEmail(
        _emailController.text,
        _passwordController.text,
      );
      if (mounted && authController.value != null) {
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (!mounted) return;
      _showMessage(
        error is StateError
            ? appText('email_login_disabled', context)
            : error.toString().replaceFirst('Invalid argument(s): ', ''),
      );
    } finally {
      if (mounted) setState(() => _busy = _AuthBusy.none);
    }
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
          enabled: true,
          readOnly: !enabled,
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
      extendBodyBehindAppBar: false,
      backgroundColor: pageBg(context),
      appBar: AppBar(
        flexibleSpace: const FrostedAppBarBackground(),
        forceMaterialTransparency: true,
        toolbarHeight: 62,
        automaticallyImplyLeading: false,
        backgroundColor: Colors.transparent,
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
                appText('auth_title', context),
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
                  tooltip: appText('back', context),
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
      body: FrostedAppBarBody(
            toolbarHeight: 62,
            bottomHeight: 0,
            child: SafeArea(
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
                            'assets/branding/app_icon.png',
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      appText('welcome', context),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: text,
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      appText('sign_in_intro', context),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: muted, fontSize: 13, height: 1.45),
                    ),
                    const SizedBox(height: 30),
                    _dashedField(
                      controller: _emailController,
                      focusNode: _emailFocus,
                      hint: appText('email', context),
                      icon: AppIcons.envelopeSimple,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [
                        AutofillHints.username,
                        AutofillHints.email,
                      ],
                      onSubmitted: (_) => _passwordFocus.requestFocus(),
                    ),
                    const SizedBox(height: 13),
                    _dashedField(
                      controller: _passwordController,
                      focusNode: _passwordFocus,
                      hint: appText('password', context),
                      icon: AppIcons.lockSimple,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.password],
                      onSubmitted: (_) {
                        if (!anyBusy) _emailSignIn();
                      },
                      suffixIcon: IconButton(
                        tooltip: _obscurePassword
                            ? appText('show_password', context)
                            : appText('hide_password', context),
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
                                appText('sign_in', context),
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        Expanded(child: Divider(color: lineColor(context))),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 13),
                          child: Text(
                            appText('or', context),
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
                                    'assets/icons/svg/brands/ai_models/google.svg',
                                    width: 18,
                                    height: 18,
                                    fit: BoxFit.contain,
                                  ),
                                  const SizedBox(width: 10),
                                  Text(appText('continue_google', context)),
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
      )
          ),
    );
  }
}
