import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/empty_state.dart';
import '../sentences/sentences_routes.dart';
import 'presentation/player_controller.dart';
import 'presentation/widgets/now_playing_panel.dart';
import 'presentation/widgets/player_tile.dart';

/// Player: zdania czytane po angielsku jedno po drugim.
/// Zdania dodaje się z menu "⋮" w My Sentences i w trybie nauki, a usuwa tylko tutaj.
class PlayerPage extends ConsumerWidget {
  const PlayerPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isLoading = ref.watch(playerControllerProvider.select((s) => s.isLoading));

    // Własny ScaffoldMessenger: komunikaty tej strony nie przechodzą na inne
    return ScaffoldMessenger(
      child: AppScaffold(
        title: "Player",
        actions: [
          IconButton(
            tooltip: "Refresh",
            onPressed: isLoading ? null : ref.read(playerControllerProvider.notifier).load,
            icon: isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black54),
                  )
                : const Icon(Icons.refresh),
          ),
        ],
        body: const _PlayerBody(),
      ),
    );
  }
}

class _PlayerBody extends ConsumerWidget {
  const _PlayerBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(playerControllerProvider);
    final controller = ref.read(playerControllerProvider.notifier);

    if (state.sentences.isEmpty) {
      if (state.loadError != null) {
        return EmptyState(
          icon: Icons.cloud_off,
          title: "Could not load the player.",
          message: state.loadError!,
          action: FilledButton.icon(
            onPressed: controller.load,
            icon: const Icon(Icons.refresh),
            label: const Text("TRY AGAIN"),
          ),
        );
      }
      if (state.isLoading) return const Center(child: CircularProgressIndicator());
      return EmptyState(
        icon: Icons.queue_music,
        title: "The player is empty.",
        message: "Open the ⋮ menu of a sentence and choose \"Add to player\".",
        action: FilledButton.icon(
          onPressed: () => context.goNamed(SentencesRoutes.mySentences),
          icon: const Icon(Icons.book),
          label: const Text("MY SENTENCES"),
        ),
      );
    }

    void showError(bool success, String message) {
      if (success || !context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: Colors.red, behavior: SnackBarBehavior.floating),
      );
    }

    return Column(
      children: [
        const NowPlayingPanel(),
        if (state.loadError != null)
          Container(
            width: double.infinity,
            color: Colors.red.shade100,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(state.loadError!, style: TextStyle(color: Colors.red.shade900)),
          ),
        Expanded(
          child: ReorderableListView.builder(
            padding: const EdgeInsets.all(8),
            buildDefaultDragHandles: false,
            itemCount: state.sentences.length,
            proxyDecorator: (child, index, animation) =>
                Material(elevation: 6, color: Colors.transparent, child: child),
            onReorderItem: (oldIndex, newIndex) async =>
                showError(await controller.reorder(oldIndex, newIndex), "Failed to move the sentence."),
            itemBuilder: (context, index) {
              final sentence = state.sentences[index];
              final isCurrent = sentence.id == state.currentId;
              return ReorderableDelayedDragStartListener(
                key: ValueKey(sentence.id),
                index: index,
                child: PlayerTile(
                  sentence: sentence,
                  index: index,
                  isCurrent: isCurrent,
                  isPlaying: isCurrent && state.isPlaying,
                  onTap: isCurrent && state.isPlaying
                      ? controller.pause
                      : () => controller.playSentence(sentence.id),
                  onRemove: () async =>
                      showError(await controller.remove(sentence.id), "Failed to remove the sentence."),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
