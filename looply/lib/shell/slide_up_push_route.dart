import 'package:flutter/material.dart';

/// Rota de navegação normal: usa a transição Material nativa da plataforma.
/// As animações especiais do browser (Container Transform) continuam no shell
/// e não dependem desta rota.
class BrowseItSlideUpRoute<T> extends MaterialPageRoute<T> {
  BrowseItSlideUpRoute({
    required WidgetBuilder builder,
    RouteSettings? settings,
  }) : super(builder: builder, settings: settings);
}
