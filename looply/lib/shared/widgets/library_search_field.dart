import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'app_icon.dart';

/// Campo de pesquisa único da biblioteca. Mantém as mesmas dimensões,
/// cores, botão de voltar e limpeza em todas as secções do BrowseIt.
class LibrarySearchField extends StatelessWidget {
  const LibrarySearchField({
    super.key,
    required this.controller,
    required this.onBack,
    required this.hintText,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = true,
    this.height = 40,
  });

  final TextEditingController controller;
  final VoidCallback onBack;
  final String hintText;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  final double height;

  @override
  Widget build(BuildContext context) {
    final muted = mutedText(context);
    return Container(
      height: height,
      padding: const EdgeInsets.only(left: 2, right: 12),
      decoration: BoxDecoration(
        color: pillColor(context),
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: Row(
        children: [
          InkWell(
            onTap: onBack,
            borderRadius: BorderRadius.circular(999),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
              child: AppSvgIcon('back', color: muted, size: 21),
            ),
          ),
          const SizedBox(width: 3),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              autofocus: autofocus,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              textInputAction: TextInputAction.search,
              textAlignVertical: TextAlignVertical.center,
              style: TextStyle(color: mainText(context), fontSize: 14),
              cursorColor: accentColor(context),
              decoration: InputDecoration(
                hintText: hintText,
                hintStyle: TextStyle(color: muted, fontSize: 13.5),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) => value.text.isEmpty
                ? const SizedBox(width: 4)
                : InkWell(
                    onTap: controller.clear,
                    borderRadius: BorderRadius.circular(999),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: AppSvgIcon('close', color: muted, size: 17),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
