import 'package:budget/lume/play_access.dart' show appearanceValue;
import 'package:budget/functions.dart';
import 'package:budget/lume/motion_preferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/globalSnackbar.dart';
import 'package:budget/widgets/navigationFramework.dart';
import 'package:budget/widgets/openSnackbar.dart';
import 'package:budget/widgets/tappable.dart';
import 'package:budget/widgets/textInput.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:budget/colors.dart';
import 'package:budget/widgets/textWidgets.dart';

Future<T?> openPopup<T extends Object?>(
  BuildContext? contextPassed, {
  IconData? icon,
  double? iconScale,
  String? title,
  String? subtitle,
  String? description,
  Widget? descriptionWidget,
  Widget? beforeDescriptionWidget,
  String? onSubmitLabel,
  String? onCancelLabel,
  String? onExtraLabel,
  String? onExtraLabel2,
  VoidCallback? onSubmit,
  VoidCallback? onCancel,
  Function(BuildContext context)? onCancelWithBoxContext,
  VoidCallback? onExtra,
  VoidCallback? onExtra2,
  bool barrierDismissible = true,
}) {
  final context = contextPassed ?? navigatorKey.currentContext;
  if (context == null) return Future.error(StateError('Sem contexto.'));
  minimizeKeyboard(context);
  return _showCentaventoPopup<T>(
    context,
    barrierDismissible: barrierDismissible,
    builder: (context) {
      final theme = Theme.of(context);
      final hasActions = onSubmitLabel != null ||
          onCancelLabel != null ||
          onExtraLabel != null;
      return SingleChildScrollView(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (icon != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Center(
                  child: Icon(icon,
                      size: 30 * (iconScale ?? 1),
                      color: theme.colorScheme.primary),
                ),
              ),
            if (title != null) _PopupTitle(title: title),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            if (beforeDescriptionWidget != null) beforeDescriptionWidget,
            if (description != null)
              Padding(
                padding:
                    EdgeInsets.only(bottom: descriptionWidget == null ? 0 : 10),
                child: Text(description, textAlign: TextAlign.center),
              ),
            if (descriptionWidget != null) descriptionWidget,
            if (hasActions)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: OverflowBar(
                  alignment: MainAxisAlignment.center,
                  spacing: 8,
                  overflowSpacing: 8,
                  overflowAlignment: OverflowBarAlignment.center,
                  children: [
                    if (onCancelLabel != null)
                      TextButton(
                        onPressed: () {
                          if (onCancel != null) onCancel();
                          if (onCancelWithBoxContext != null) {
                            onCancelWithBoxContext(context);
                          }
                        },
                        child: Text(onCancelLabel, textAlign: TextAlign.center),
                      ),
                    if (onExtraLabel != null)
                      OutlinedButton(
                        onPressed: onExtra,
                        child: Text(onExtraLabel, textAlign: TextAlign.center),
                      ),
                    if (onSubmitLabel != null)
                      FilledButton(
                        onPressed: onSubmit,
                        child: Text(onSubmitLabel, textAlign: TextAlign.center),
                      ),
                  ],
                ),
              ),
            if (onExtraLabel2 != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton(
                  onPressed: onExtra2,
                  child: Text(onExtraLabel2, textAlign: TextAlign.center),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _PopupTitle extends StatelessWidget {
  const _PopupTitle({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Semantics(
          namesRoute: true,
          child: Text(title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall),
        ),
      );
}

Future<T?> _showCentaventoPopup<T extends Object?>(
  BuildContext context, {
  required bool barrierDismissible,
  required WidgetBuilder builder,
  BorderRadius? borderRadius,
}) {
  final motion = CentaventoMotion.resolve(
    context,
    fallback: CentaventoTransition.scale,
    milliseconds: 200,
    overlay: true,
  );
  return showGeneralDialog<T>(
    context: context,
    useRootNavigator: false,
    barrierDismissible: barrierDismissible,
    barrierColor: Colors.black.withOpacity(.45),
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    transitionDuration: motion.duration,
    transitionBuilder: (_, animation, __, child) =>
        motion.build(animation, child),
    pageBuilder: (context, _, __) {
      final scheme = Theme.of(context).colorScheme;
      final radius = (appearanceValue(appStateSettings,'lumeRadius') as num?)?.toDouble() ?? 16;
      return PopScope(
        canPop: barrierDismissible,
        child: SafeArea(
          child: Dialog(
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            insetAnimationDuration: motion.duration,
            backgroundColor: scheme.surfaceContainerLow,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              side: BorderSide(color: scheme.outlineVariant),
              borderRadius: borderRadius ??
                  BorderRadius.circular(radius.clamp(0.0, 30.0)),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Builder(builder: builder),
            ),
          ),
        ),
      );
    },
  );
}

enum DeletePopupAction {
  Cancel,
  Delete,
  Extra,
}

enum RoutesToPopAfterDelete {
  None,
  One,
  All,
  PreventDelete,
}

Future<DeletePopupAction?> openDeletePopup(
  BuildContext context, {
  String? title,
  String? subtitle,
  String? description,
  String? extraLabel,
}) async {
  dynamic result = await openPopup(
    context,
    title: title,
    subtitle: subtitle,
    description: description,
    icon: appStateSettings["outlinedIcons"]
        ? Icons.delete_outlined
        : Icons.delete_rounded,
    onCancel: () {
      popRoute(context, DeletePopupAction.Cancel);
    },
    onCancelLabel: "cancel".tr(),
    onSubmit: () async {
      popRoute(context, DeletePopupAction.Delete);
    },
    onSubmitLabel: "delete".tr(),
    onExtraLabel2: extraLabel,
    onExtra2: () async {
      popRoute(context, DeletePopupAction.Extra);
    },
  );
  if (result is DeletePopupAction) return result;
  return null;
}

Future<T?> openPopupCustom<T extends Object?>(
  BuildContext context, {
  String? title,
  bool barrierDismissible = true,
  EdgeInsetsDirectional padding =
      const EdgeInsetsDirectional.symmetric(horizontal: 25, vertical: 20),
  BorderRadius? borderRadius,
  required Widget child,
}) {
  return _showCentaventoPopup<T>(
    context,
    barrierDismissible: barrierDismissible,
    borderRadius: borderRadius,
    builder: (context) => SingleChildScrollView(
      padding: padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null) _PopupTitle(title: title),
          child,
        ],
      ),
    ),
  );
}

Future<T?> openLoadingPopup<T extends Object?>(BuildContext context) =>
    _showCentaventoPopup<T>(
      context,
      barrierDismissible: false,
      builder: (_) => const Padding(
        padding: EdgeInsets.all(20),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: CircularProgressIndicator(),
        ),
      ),
    );

Future openLoadingPopupTryCatch(
  Future Function() function, {
  BuildContext? context,
  Function(dynamic error)? onError,
  Function(dynamic result)? onSuccess,
}) async {
  openLoadingPopup(context ?? navigatorKey.currentContext!);
  try {
    dynamic result = await function();
    popRoute(context ?? navigatorKey.currentContext!, result);
    if (onSuccess != null) onSuccess(result);
    return result;
  } catch (e) {
    debugPrint("Falha na operação: ${e.runtimeType}");
    popRoute(context ?? navigatorKey.currentContext!, null);
    if (onError != null)
      onError(e);
    else
      openSnackbar(
        SnackbarMessage(
          title: "an-error-occured".tr(),
          icon: appStateSettings["outlinedIcons"]
              ? Icons.warning_outlined
              : Icons.warning_rounded,
          description: e is StateError ? e.message : null,
        ),
      );
  }
  return null;
}

void discardChangesPopup(context,
    {previousObject,
    currentObject,
    Function? onDiscard,
    bool forceShow = false}) async {
  if (forceShow == false &&
      previousObject == currentObject &&
      previousObject != null &&
      currentObject != null) {
    popRoute(context);
    return;
  }
  if (forceShow == false && previousObject == null) {
    popRoute(context);
    return;
  }

  previousObject = previousObject?.copyWith(dateTimeModified: Value(null));

  if (forceShow == false &&
      previousObject != null &&
      currentObject != null &&
      previousObject.toString() == currentObject.toString()) {
    popRoute(context);
  } else {
    await openPopup(
      context,
      title: "discard-changes".tr(),
      description: "discard-changes-description".tr(),
      icon: appStateSettings["outlinedIcons"]
          ? Icons.warning_outlined
          : Icons.warning_rounded,
      onSubmitLabel: "discard".tr(),
      onSubmit: () async {
        if (onDiscard != null) await onDiscard();
        popRoute(context);
        popRoute(context);
      },
      onCancelLabel: "cancel".tr(),
      onCancel: () {
        popRoute(context);
      },
    );
  }
}

class CodeBlock extends StatelessWidget {
  const CodeBlock({
    required this.text,
    this.textAlign,
    this.fontSize,
    this.highlight = false,
    super.key,
  });
  final String text;
  final TextAlign? textAlign;
  final double? fontSize;
  final bool highlight;
  @override
  Widget build(BuildContext context) {
    return Tappable(
      borderRadius: 5,
      color: highlight
          ? Theme.of(context).colorScheme.errorContainer
          : Theme.of(context).colorScheme.secondaryContainer,
      onLongPress: () => copyToClipboard(text),
      child: Padding(
        padding: EdgeInsetsDirectional.all(10),
        child: TextFont(
          text: "",
          textAlign: textAlign ?? TextAlign.center,
          fontSize: fontSize ?? 15,
          softWrap: true,
          textColor: highlight
              ? Theme.of(context).colorScheme.onErrorContainer
              : Theme.of(context).colorScheme.onSecondaryContainer,
          richTextSpan: [
            TextSpan(
              text: text,
              style: TextStyle(
                fontSize: fontSize ?? 15,
                fontFamily: "Inconsolata",
                // fontFamilyFallback: <String>["monospace", "Courier"],
                color: getColor(context, "black"),
              ),
            ),
          ],
          maxLines: 100,
        ),
      ),
    );
  }
}
