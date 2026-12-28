import 'play_access.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:flutter/material.dart';

enum CentaventoTransition {
  rise,
  slide,
  fade,
  scale,
  depth,
  drift,
  spring,
  curtain,
  none
}

class CentaventoMotion {
  const CentaventoMotion(this.style, this.duration);

  final CentaventoTransition style;
  final Duration duration;

  static bool reducedBySystem(BuildContext context) =>
      (MediaQuery.maybeOf(context)?.disableAnimations ?? false) ||
      appStateSettings['batterySaver'] == true;

  static bool effectsEnabled(BuildContext context) =>
      !reducedBySystem(context) &&
      appStateSettings['appAnimations'] == AppAnimations.all.index &&
      appStateSettings['lumeDecorativeMotion'] != false;

  static CentaventoMotion resolve(
    BuildContext context, {
    String? preference,
    required CentaventoTransition fallback,
    required int milliseconds,
    bool overlay = false,
  }) {
    final key = overlay ? 'lumePanelTransition' : preference;
    final requested = appStateSettings[key];
    final saved =
        playAccess.plan.fullStyle || requested == 'none' ? requested : null;
    var style = CentaventoTransition.values
            .where((value) => value.name == saved)
            .firstOrNull ??
        fallback;
    final mode = appStateSettings['appAnimations'];
    if (reducedBySystem(context) ||
        mode == AppAnimations.disabled.index ||
        (overlay && appStateSettings['lumeOverlayMotion'] == false) ||
        style == CentaventoTransition.none) {
      return const CentaventoMotion(CentaventoTransition.none, Duration.zero);
    }
    if (mode == AppAnimations.minimal.index) style = CentaventoTransition.fade;
    final speed = switch (playAccess.plan.fullStyle
        ? appStateSettings['lumeMotionSpeed']
        : null) {
      'fast' => .68,
      'slow' => 1.35,
      _ => 1.0,
    };
    return CentaventoMotion(
      style,
      Duration(
        milliseconds: (milliseconds *
                speed *
                (mode == AppAnimations.minimal.index ? .72 : 1))
            .round(),
      ),
    );
  }

  Widget build(
    Animation<double> progress,
    Widget child, {
    double direction = 1,
  }) {
    if (style == CentaventoTransition.none || duration == Duration.zero) {
      return child;
    }
    final eased = progress.drive(CurveTween(curve: Curves.easeOutCubic));
    final faded = FadeTransition(opacity: eased, child: child);
    return switch (style) {
      CentaventoTransition.rise => SlideTransition(
          position: eased
              .drive(Tween(begin: const Offset(0, .035), end: Offset.zero)),
          child: faded,
        ),
      CentaventoTransition.slide => SlideTransition(
          position: eased.drive(
              Tween(begin: Offset(.10 * direction, 0), end: Offset.zero)),
          child: faded,
        ),
      CentaventoTransition.scale => ScaleTransition(
          scale: eased.drive(Tween(begin: .97, end: 1.0)),
          child: faded,
        ),
      CentaventoTransition.depth => ScaleTransition(
          scale: eased.drive(Tween(begin: 1.065, end: 1.0)), child: faded),
      CentaventoTransition.drift => SlideTransition(
          position: eased.drive(
              Tween(begin: Offset(.065 * direction, .035), end: Offset.zero)),
          child: ScaleTransition(
              scale: eased.drive(Tween(begin: .94, end: 1.0)), child: faded)),
      CentaventoTransition.spring => ScaleTransition(
          alignment: Alignment.bottomCenter,
          scale: progress
              .drive(CurveTween(curve: Curves.easeOutBack))
              .drive(Tween(begin: .935, end: 1.0)),
          child: faded),
      CentaventoTransition.curtain => ClipRect(
          child: ScaleTransition(
              alignment: Alignment.topCenter,
              scale: eased.drive(Tween(begin: .96, end: 1.0)),
              child: SlideTransition(
                  position: eased.drive(
                      Tween(begin: const Offset(0, -.105), end: Offset.zero)),
                  child: faded))),
      _ => faded,
    };
  }
}
