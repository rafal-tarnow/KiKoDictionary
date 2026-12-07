import 'package:flutter/material.dart';
import '../data/models/deck.dart';
import '../data/models/review.dart';
import '../domain/action_result.dart';

/// Wspólne elementy prezentacji modułu Code Cards (kolory, komunikaty).
abstract final class CodeCardsUi {
  /// Paleta kolorów talii (Material). Pierwszy = domyślny (deepPurple, jak w całej aplikacji).
  static const List<String> palette = [
    '#673AB7', // deepPurple
    '#3F51B5', // indigo
    '#2196F3', // blue
    '#009688', // teal
    '#4CAF50', // green
    '#FF9800', // orange
    '#F44336', // red
    '#E91E63', // pink
    '#795548', // brown
    '#607D8B', // blueGrey
  ];

  static String get defaultColor => palette.first;

  static Color parseHex(String hex) {
    final value = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
    return value == null ? Colors.deepPurple : Color(0xFF000000 | value);
  }

  static Color ratingColor(ReviewRating rating) {
    return switch (rating) {
      ReviewRating.again => Colors.red.shade600,
      ReviewRating.hard => Colors.orange.shade800,
      ReviewRating.good => Colors.green.shade700,
      ReviewRating.easy => Colors.blue.shade700,
    };
  }

  /// Pokazuje komunikat tylko przy błędzie (sukces jest widoczny od razu na liście).
  static void showFailure(BuildContext context, ActionResult result) {
    if (!context.mounted) return;
    showFailureOn(ScaffoldMessenger.of(context), result);
  }

  /// Wariant dla akcji, po których strona może już nie istnieć (messenger pobrany wcześniej).
  static void showFailureOn(ScaffoldMessengerState messenger, ActionResult result) {
    if (result case ActionFailure(:final message)) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  static void showInfo(BuildContext context, String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating));
  }
}

extension DeckColorX on Deck {
  Color get displayColor => CodeCardsUi.parseHex(color);
}
