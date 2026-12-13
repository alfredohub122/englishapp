import 'package:flutter/material.dart';

/// Usa a transição Material nativa do Android, sem uma animação personalizada.
class FadePageRoute<T> extends MaterialPageRoute<T> {
  FadePageRoute({required WidgetBuilder builder, RouteSettings? settings})
      : super(builder: builder, settings: settings);
}
