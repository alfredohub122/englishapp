import 'package:animations/animations.dart' show standardEasing;
import 'package:flutter/material.dart';

/// Curva Material "standard" do pacote animations — suave e simétrica nos
/// dois sentidos (abrir e fechar), sem precisar de uma reverseCurve manual
/// ou de .flipped. É a mesma curva que o pacote usa internamente em
/// SharedAxisTransition/FadeThroughTransition, aqui aplicada sem o fade,
/// mantendo o efeito de parallax puro já existente.
///
/// Se o seu `animations` instalado não exportar `standardEasing` (nomes
/// variaram entre versões do pacote), troque a linha de import acima por:
///   import 'package:flutter/animation.dart';
/// e substitua `standardEasing` por `Curves.easeInOutCubicEmphasized` abaixo
/// — é a curva Material equivalente já embutida no Flutter.
const Curve _browseItPushCurve = standardEasing;

Widget _buildBrowseItPushTransition<T>(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) {
  // Mesma curva nos dois sentidos: por ser simétrica, não precisa de
  // reverseCurve distinta — abrir e fechar têm a mesma suavidade percebida.
  final incoming = CurvedAnimation(
    parent: animation,
    curve: _browseItPushCurve,
  );
  final outgoing = CurvedAnimation(
    parent: secondaryAnimation,
    curve: _browseItPushCurve,
  );
  final incomingSlide = Tween<Offset>(
    begin: const Offset(1, 0),
    end: Offset.zero,
  ).animate(incoming);

  // RepaintBoundary isola a árvore que está a animar (slide + translate) do
  // resto da composição, para que o Flutter não precise repintar camadas
  // vizinhas a cada frame da transição — reduz o risco de soluços/jank
  // percebidos durante o gesto de voltar.
  return RepaintBoundary(
    child: AnimatedBuilder(
      animation: outgoing,
      child: RepaintBoundary(
        child: SlideTransition(
          position: incomingSlide,
          child: child,
        ),
      ),
      builder: (context, animatedChild) {
        final width = MediaQuery.sizeOf(context).width;
        return ClipRect(
          child: Transform.translate(
            offset: Offset(-width * .30 * outgoing.value, 0),
            child: animatedChild,
          ),
        );
      },
    ),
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