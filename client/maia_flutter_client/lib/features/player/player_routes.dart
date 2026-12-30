import 'package:go_router/go_router.dart';
import 'player_page.dart';

/// Trasa Playera (sekcja SENTENCES w Drawerze).
abstract final class PlayerRoutes {
  static const player = 'player';
  static const playerPath = '/player';

  static StatefulShellBranch branch() => StatefulShellBranch(
        routes: [GoRoute(path: playerPath, name: player, builder: (context, state) => const PlayerPage())],
      );
}
