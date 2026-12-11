import 'package:flutter/material.dart';

/// Transição vertical curta. A página que fica por baixo recua e reduz
/// ligeiramente a escala enquanto a nova rota sobe, criando profundidade.
class BrowseItSlideUpRoute<T> extends PageRouteBuilder<T> {
  BrowseItSlideUpRoute({
    required WidgetBuilder builder,
    RouteSettings? settings,
  }) : super(
          settings: settings,
          pageBuilder: (context, animation, secondaryAnimation) => builder(context),
          transitionDuration: const Duration(milliseconds: 330),
          reverseTransitionDuration: const Duration(milliseconds: 280),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final incoming = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            );
            final outgoing = CurvedAnimation(
              parent: secondaryAnimation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            );

            return AnimatedBuilder(
              animation: secondaryAnimation,
              child: FadeTransition(
                opacity: incoming,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, .075),
                    end: Offset.zero,
                  ).animate(incoming),
                  child: child,
                ),
              ),
              builder: (context, animatedChild) {
                final progress = outgoing.value;
                return Transform.translate(
                  offset: Offset(0, -7 * progress),
                  child: Transform.scale(
                    alignment: Alignment.topCenter,
                    scale: 1 - (.018 * progress),
                    child: animatedChild,
                  ),
                );
              },
            );
          },
        );
}
