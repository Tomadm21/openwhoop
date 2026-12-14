import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'theme.dart';

/// Use the iOS popup spring while preserving sheets whose contents size
/// themselves (meal entry, pairing, keyboard forms and exercise lists).
Future<T?> showHealthSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool isDismissible = true,
  bool enableDrag = true,
  bool useSafeArea = false,
  bool? showDragHandle,
  Color? backgroundColor,
  ShapeBorder? shape,
  AnimationStyle? sheetAnimationStyle,
}) {
  final motionAllowed = Motion.enabled(context);
  if (Theme.of(context).platform != TargetPlatform.iOS) {
    return showModalBottomSheet<T>(
      context: context,
      builder: builder,
      isScrollControlled: isScrollControlled,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      useSafeArea: useSafeArea,
      showDragHandle: showDragHandle,
      backgroundColor: backgroundColor,
      shape: shape,
      sheetAnimationStyle: motionAllowed
          ? sheetAnimationStyle
          : AnimationStyle.noAnimation,
    );
  }
  final navigator = Navigator.of(context);
  final themes = InheritedTheme.capture(from: context, to: navigator.context);
  final route = _HealthPopup<T>(
    motionAllowed: motionAllowed,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: CupertinoDynamicColor.resolve(
      kCupertinoModalBarrierColor,
      context,
    ),
    barrierDismissible: isDismissible,
    semanticsDismissible: isDismissible,
    builder: (context) => themes.wrap(
      SafeArea(
        bottom: false,
        child: FractionallySizedBox(
          widthFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight:
                  MediaQuery.sizeOf(context).height *
                  (isScrollControlled ? 1 : .65),
            ),
            child: BottomSheet(
              animationController:
                  (ModalRoute.of(context)! as _HealthPopup<T>).dragController,
              enableDrag: enableDrag,
              showDragHandle: enableDrag && (showDragHandle ?? true),
              backgroundColor: backgroundColor ?? P.of(context).card,
              shape:
                  shape ??
                  const RoundedSuperellipseBorder(
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(28),
                    ),
                  ),
              clipBehavior: Clip.antiAlias,
              elevation: 0,
              onClosing: () {
                if (ModalRoute.of(context)?.isCurrent ?? false) {
                  Navigator.of(context).maybePop();
                }
              },
              builder: builder,
            ),
          ),
        ),
      ),
    ),
  );
  return navigator.push(route);
}

class _HealthPopup<T> extends CupertinoModalPopupRoute<T> {
  _HealthPopup({
    required this.motionAllowed,
    required super.builder,
    required super.barrierLabel,
    required super.barrierColor,
    required super.barrierDismissible,
    required super.semanticsDismissible,
  });
  final bool motionAllowed;
  AnimationController? get dragController => controller;

  @override
  Simulation createSimulation({required bool forward}) {
    if (motionAllowed) return super.createSimulation(forward: forward);
    final end = forward ? 1.0 : 0.0;
    return ScrollSpringSimulation(
      SpringDescription.withDurationAndBounce(),
      end,
      end,
      0,
    );
  }
}

/// Keep existing cancellation and result contracts when selecting the
/// platform alert transition. Reduced Motion also applies to alert routes.
Future<T?> showHealthDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  AnimationStyle? animationStyle,
}) {
  if (!Motion.enabled(context)) {
    return showDialog<T>(
      context: context,
      builder: builder,
      barrierDismissible: barrierDismissible,
      animationStyle: AnimationStyle.noAnimation,
    );
  }
  return showAdaptiveDialog<T>(
    context: context,
    builder: builder,
    barrierDismissible: barrierDismissible,
    animationStyle: animationStyle,
  );
}

/// Choice dialogs keep their original values, focus order and disabled actions.
Widget healthOptions(
  BuildContext context, {
  Key? key,
  required Widget title,
  required List<SimpleDialogOption> children,
}) {
  if (Theme.of(context).platform != TargetPlatform.iOS) {
    return SimpleDialog(key: key, title: title, children: children);
  }
  return CupertinoAlertDialog(
    key: key,
    title: title,
    actions: [
      for (final option in children)
        CupertinoDialogAction(
          onPressed: option.onPressed,
          child: option.child ?? const SizedBox.shrink(),
        ),
      CupertinoDialogAction(
        onPressed: () => Navigator.pop(context),
        child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
      ),
    ],
  );
}
