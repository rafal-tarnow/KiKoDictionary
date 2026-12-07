import 'dart:ui';

import 'package:flutter/material.dart';

/// Rozmywa [child] (np. tłumaczenie zdania albo odpowiedź na fiszce), dopóki
/// [isHidden] == true. Stuknięcie w rozmytą treść wywołuje [onReveal].
///
/// Wspólne dla modułów My Sentences i Code Cards.
class BlurReveal extends StatelessWidget {
  static const double defaultSigma = 6;

  final Widget child;
  final bool isHidden;
  final VoidCallback onReveal;
  final double sigma;

  /// Opis dla czytników ekranu, gdy treść jest ukryta.
  final String semanticLabel;

  const BlurReveal({
    super.key,
    required this.child,
    required this.isHidden,
    required this.onReveal,
    this.sigma = defaultSigma,
    this.semanticLabel = "Hidden text. Tap to reveal.",
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: isHidden ? sigma : 0),
      duration: const Duration(milliseconds: 200),
      child: child,
      builder: (context, value, child) {
        if (value == 0) return child!;
        final blurred = ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: value, sigmaY: value, tileMode: TileMode.decal),
          child: child,
        );
        if (!isHidden) return blurred; // w trakcie animacji odkrywania
        return Semantics(
          button: true,
          label: semanticLabel,
          child: ExcludeSemantics(
            child: GestureDetector(onTap: onReveal, behavior: HitTestBehavior.opaque, child: blurred),
          ),
        );
      },
    );
  }
}
