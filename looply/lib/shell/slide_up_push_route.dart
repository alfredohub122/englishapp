import 'package:animations/animations.dart'
    show SharedAxisTransition, SharedAxisTransitionType;
import 'package:flutter/material.dart';

Widget _buildBrowseItPushTransition(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child, {
  SharedAxisTransitionType transitionType =
      SharedAxisTransitionType.scaled,
  Color? fillColor,
}) {
  return RepaintBoundary(
    child: SharedAxisTransition(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      transitionType: transitionType,
      fillColor: fillColor,
      child: child,
    ),
  );
}

/// Transição padrão das rotas do BrowseIt com Shared Axis no eixo Z.
/// Utiliza o zoom in/out e fade já implementados pelo pacote animations.
class BrowseItPushPageTransitionsBuilder extends PageTransitionsBuilder {
  const BrowseItPushPageTransitionsBuilder({
    this.transitionType = SharedAxisTransitionType.scaled,
    this.fillColor,
  });

  final SharedAxisTransitionType transitionType;
  final Color? fillColor;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return _buildBrowseItPushTransition(
      context,
      animation,
      secondaryAnimation,
      child,
      transitionType: transitionType,
      fillColor: fillColor,
    );
  }
}

/// Mantém compatibilidade com as telas existentes.
/// A animação Container Transform da grelha de separadores
/// continua independente desta transição.
class BrowseItSlideUpRoute<T> extends PageRouteBuilder<T> {
  BrowseItSlideUpRoute({
    required WidgetBuilder builder,
    RouteSettings? settings,
    SharedAxisTransitionType transitionType =
        SharedAxisTransitionType.scaled,
    Color? fillColor,
    Duration transitionDuration = const Duration(milliseconds: 300),
    Duration reverseTransitionDuration = const Duration(milliseconds: 300),
  }) : super(
          settings: settings,
          pageBuilder: (context, animation, secondaryAnimation) =>
              builder(context),
          transitionDuration: transitionDuration,
          reverseTransitionDuration: reverseTransitionDuration,
          transitionsBuilder: (context, animation, secondaryAnimation, child) =>
              _buildBrowseItPushTransition(
            context,
            animation,
            secondaryAnimation,
            child,
            transitionType: transitionType,
            fillColor: fillColor,
          ),
        );
}