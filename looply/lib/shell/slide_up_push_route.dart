import 'package:flutter/material.dart';

/// Transição vertical curta usada antes das alterações recentes.
/// A página anterior recua e reduz ligeiramente a escala enquanto a nova
/// superfície sobe, mantendo a curva suave da navegação original.
class BrowseItSlideUpRoute<T> extends PageRouteBuilder<T> {
  BrowseItSlideUpRoute({
    required WidgetBuilder builder,
    RouteSettings? settings,
  }) : super(
          settings: settings,
          pageBuilder: (context, animation, secondaryAnimation) => builder(context),
          transitionDuration: const Duration(milliseconds: 390),
          reverseTransitionDuration: const Duration(milliseconds: 340),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final incoming = CurvedAnimation(
              parent: animation,
              curve: Curves.easeInOutCubicEmphasized,
              reverseCurve: Curves.easeInOutCubicEmphasized,
            );
            final outgoing = CurvedAnimation(
              parent: secondaryAnimation,
              curve: Curves.easeInOutCubicEmphasized,
              reverseCurve: Curves.easeInOutCubicEmphasized,
            );

            return AnimatedBuilder(
              animation: secondaryAnimation,
              child: FadeTransition(
                opacity: incoming,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, .035),
                    end: Offset.zero,
                  ).animate(incoming),
                  child: child,
                ),
              ),
              builder: (context, animatedChild) {
                final progress = outgoing.value;
                return Transform.translate(
                  offset: Offset(0, -3 * progress),
                  child: Transform.scale(
                    alignment: Alignment.topCenter,
                    scale: 1 - (.008 * progress),
                    child: animatedChild,
                  ),
                );
              },
            );
          },
        );
}
