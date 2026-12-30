import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_error_handler.dart';
import '../../sentences/data/sentence_model.dart';
import 'player_controller.dart';

const addToPlayerLabel = "Add to player";
const addToPlayerIcon = Icons.playlist_add;

/// "Add to player" z menu zdania (lista i tryb nauki). Usuwa się tylko na stronie Playera.
Future<void> addToPlayer(BuildContext context, Sentence sentence) async {
  // Pobrane przed await: kafelek albo ekran nauki mógł w tym czasie zniknąć
  final messenger = ScaffoldMessenger.of(context);
  final player = ProviderScope.containerOf(context, listen: false).read(playerControllerProvider.notifier);

  String message;
  Color? color;
  try {
    message = switch (await player.add(sentence)) {
      PlayerAddResult.added => "Added to the player.",
      PlayerAddResult.alreadyAdded => "This sentence is already in the player.",
    };
  } catch (e) {
    message = ApiErrorHandler.getErrorMessage(e);
    color = Colors.red;
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
}
