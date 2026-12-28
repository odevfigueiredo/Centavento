import 'package:budget/lume/play_access.dart' show appearanceValue;
import 'package:budget/functions.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/framework/popupFramework.dart';
import 'package:budget/widgets/util/contextMenu.dart';
import 'package:budget/widgets/util/onAppResume.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:budget/colors.dart';

FocusNode? _currentTextInputFocus;
bool shouldAutoRefocus = false;

void minimizeKeyboard(BuildContext context) {
  FocusNode? currentFocus = WidgetsBinding.instance.focusManager.primaryFocus;
  currentFocus?.unfocus();
  Future.delayed(Duration(milliseconds: 10), () {
    shouldAutoRefocus = false;
  });
}

class ResumeTextFieldFocus extends StatelessWidget {
  const ResumeTextFieldFocus({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (getPlatform(ignoreEmulation: true) == PlatformOS.isAndroid) {
      return Focus(
        onFocusChange: (value) {
          if (value == false &&
              appLifecycleState == AppLifecycleState.resumed) {
            Future.delayed(const Duration(milliseconds: 50), () {
              if (context.mounted) {
                _currentTextInputFocus = FocusScope.of(context).focusedChild;
              }
            });
          } else if (value == true &&
              appLifecycleState == AppLifecycleState.resumed) {
            _currentTextInputFocus = FocusScope.of(context).focusedChild;
          }

          Future.delayed(Duration(milliseconds: value ? 5 : 0), () {
            shouldAutoRefocus = true;
          });
        },
        child: OnAppResume(
          onAppResume: () {
            if (shouldAutoRefocus && _currentTextInputFocus != null) {
              _currentTextInputFocus?.unfocus();
              // 30 milliseconds seems optimal
              // Especially when app is resuming back from an inactive state (notification panel opened and then closed)
              Future.delayed(Duration(milliseconds: 30), () {
                _currentTextInputFocus?.requestFocus();
                shouldAutoRefocus = true;
              });
            }
          },
          child: child,
        ),
      );
    } else {
      return child;
    }
  }
}

class TextInput extends StatelessWidget {
  final String labelText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;
  final bool obscureText;
  final IconData? icon;
  final EdgeInsetsDirectional padding;
  final bool autoFocus;
  final VoidCallback? onEditingComplete;
  final String? initialValue;
  final TextEditingController? controller;
  final bool? showCursor;
  final bool readOnly;
  final int? minLines;
  final int? maxLines;
  final bool numbersOnly;
  final String? prefix;
  final String? suffix;
  final double paddingRight;
  final FocusNode? focusNode;
  final ScrollController? scrollController;
  final bool? bubbly;
  final Color? backgroundColor;
  final TextInputType? keyboardType;
  final double? fontSize;
  final FontWeight fontWeight;
  final double? topContentPadding;
  final TextCapitalization? textCapitalization;
  final BorderRadius? borderRadius;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final TextAlign textAlign;
  final bool autocorrect;
  final int? maxLength;
  final bool handleOnTapOutside;

  const TextInput({
    Key? key,
    required this.labelText,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.obscureText = false,
    this.icon,
    this.padding = const EdgeInsetsDirectional.only(start: 18.0, end: 18),
    this.autoFocus = false,
    this.onEditingComplete,
    this.initialValue,
    this.controller,
    this.showCursor,
    this.readOnly = false,
    this.minLines = 1,
    this.maxLines = 1,
    this.numbersOnly = false,
    this.prefix,
    this.suffix,
    this.paddingRight = 12,
    this.focusNode,
    this.scrollController,
    this.bubbly = true,
    this.backgroundColor,
    this.keyboardType,
    this.fontSize,
    this.fontWeight = FontWeight.normal,
    this.topContentPadding,
    this.textCapitalization,
    this.borderRadius,
    this.textInputAction,
    this.inputFormatters,
    this.textAlign = TextAlign.start,
    this.autocorrect = true,
    this.maxLength,
    this.handleOnTapOutside = true,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final inline = bubbly == false;
    final compact = appearanceValue(appStateSettings,'lumeCompact') == true;
    final radius = borderRadius ?? centaventoInputRadius(context);
    final fill = backgroundColor ??
        (inline ? Colors.transparent : scheme.surfaceContainerLow);
    final focus = readableForeground(scheme.primary, scheme.surface, 3);
    InputBorder border(Color color, double width) {
      final side = BorderSide(color: color, width: width);
      return inline
          ? UnderlineInputBorder(borderSide: side, borderRadius: radius)
          : OutlineInputBorder(borderSide: side, borderRadius: radius);
    }

    return ResumeTextFieldFocus(
      child: Padding(
        padding: padding,
        child: TextFormField(
          contextMenuBuilder: contextMenuBuilder,
          onTapOutside: handleOnTapOutside
              ? (_) => handleOnTapOutsideTextInput(context)
              : null,
          scrollController: scrollController,
          maxLength: maxLength,
          inputFormatters: inputFormatters,
          textInputAction: textInputAction,
          textCapitalization:
              textCapitalization ?? TextCapitalization.sentences,
          textAlignVertical: TextAlignVertical.center,
          enableIMEPersonalizedLearning: !appStateSettings['incognitoKeyboard'],
          scrollPadding: const EdgeInsets.only(bottom: 80),
          focusNode: focusNode,
          keyboardType: keyboardType ??
              (numbersOnly ? TextInputType.number : TextInputType.text),
          maxLines: maxLines,
          minLines: minLines,
          onTap: onTap,
          showCursor: showCursor,
          readOnly: readOnly,
          controller: controller,
          initialValue: initialValue,
          autofocus: autoFocus,
          onEditingComplete: onEditingComplete,
          textAlign: textAlign,
          autocorrect: autocorrect,
          style: theme.textTheme.bodyLarge?.copyWith(
            fontSize: fontSize ?? (inline ? 18 : 15),
            fontWeight: fontWeight,
            color: scheme.onSurface,
          ),
          cursorColor: focus,
          decoration: InputDecoration(
            counterText: '',
            hintText: labelText,
            alignLabelWithHint: true,
            prefix: prefix == null ? null : Text(prefix!),
            suffix: suffix == null ? null : Text(suffix!),
            prefixIcon:
                icon == null ? null : Icon(icon, size: inline ? 23 : 20),
            prefixIconConstraints:
                const BoxConstraints(minWidth: 44, minHeight: 40),
            contentPadding: EdgeInsetsDirectional.fromSTEB(
              inline ? 10 : 16,
              topContentPadding ?? (compact ? 11 : 14),
              paddingRight,
              compact ? 11 : 14,
            ),
            filled: true,
            fillColor: fill,
            isDense: true,
            border: border(scheme.outlineVariant, 1),
            enabledBorder: border(scheme.outlineVariant, 1),
            focusedBorder: border(focus, 2),
          ),
          obscureText: obscureText,
          onChanged: onChanged,
          onFieldSubmitted: onSubmitted,
        ),
      ),
    );
  }
}

BorderRadius centaventoInputRadius(BuildContext context) {
  final border = Theme.of(context).inputDecorationTheme.border;
  return border is OutlineInputBorder
      ? border.borderRadius
      : BorderRadius.circular(12);
}

InputDecoration centaventoSearchDecoration(
  String label, {
  VoidCallback? onClear,
  String? clearLabel,
}) {
  return InputDecoration(
    prefixIcon: const Icon(Icons.search_rounded, size: 21),
    labelText: label,
    isDense: true,
    suffixIcon: onClear == null
        ? null
        : IconButton(
            onPressed: onClear,
            tooltip: clearLabel,
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
  );
}

void handleOnTapOutsideTextInput(BuildContext context) {
  Widget? popupFramework =
      context.findAncestorWidgetOfExactType<PopupFramework>();
  TextInput? textInput = context.findAncestorWidgetOfExactType<TextInput>();
  if (popupFramework == null && textInput == null) minimizeKeyboard(context);
}
