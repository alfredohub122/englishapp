import 'package:flutter/material.dart';

/// Curva idêntica à cubic-bezier(0.32, 0.72, 0, 1) do protótipo HTML.
const Curve _browseItPushCurve = Cubic(.32, .72, 0, 1);

Widget _buildBrowseItPushTransition<T>(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) {
  final incoming = CurvedAnimation(
    parent: animation,
    curve: _browseItPushCurve,
    reverseCurve: _browseItPushCurve,
  );
  final outgoing = CurvedAnimation(
    parent: secondaryAnimation,
    curve: _browseItPushCurve,
    reverseCurve: _browseItPushCurve,
  );
  final incomingSlide = Tween<Offset>(
    begin: const Offset(1, 0),
    end: Offset.zero,
  ).animate(incoming);

  return AnimatedBuilder(
    animation: outgoing,
    child: SlideTransition(
      position: incomingSlide,
      child: child,
    ),
    builder: (context, animatedChild) {
      final width = MediaQuery.of(context).size.width;
      return ClipRect(
        child: Transform.translate(
          offset: Offset(-width * .30 * outgoing.value, 0),
          child: animatedChild,
        ),
      );
    },
  );
}

/// Transição padrão para as rotas Material do BrowseIt.
/// A rota anterior recua 30% enquanto a nova página entra pela direita.
class BrowseItPushPageTransitionsBuilder extends PageTransitionsBuilder {
  const BrowseItPushPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return _buildBrowseItPushTransition<T>(
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }
}

/// Mantém o nome usado pelas telas existentes, mas agora usa o push horizontal
/// parallax. A animação manual de Container Transform da grelha de separadores
/// não depende desta classe e permanece intocada.
class BrowseItSlideUpRoute<T> extends PageRouteBuilder<T> {
  BrowseItSlideUpRoute({
    required WidgetBuilder builder,
    RouteSettings? settings,
  }) : super(
          settings: settings,
          pageBuilder: (context, animation, secondaryAnimation) => builder(context),
          transitionDuration: const Duration(milliseconds: 420),
          reverseTransitionDuration: const Duration(milliseconds: 420),
          transitionsBuilder: (context, animation, secondaryAnimation, child) =>
              _buildBrowseItPushTransition<T>(
            context,
            animation,
            secondaryAnimation,
            child,
          ),
        );
}
