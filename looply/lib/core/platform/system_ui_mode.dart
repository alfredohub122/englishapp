import 'package:flutter/services.dart';

/// Mantém a status bar visível e a system navigation bar escondida.
Future<void> applyBrowseItSystemUiMode() async {
  await SystemChrome.setEnabledSystemUIMode(
    SystemUiMode.immersiveSticky,
    overlays: const <SystemUiOverlay>[SystemUiOverlay.top],
  );
}
