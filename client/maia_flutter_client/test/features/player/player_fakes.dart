import 'dart:async';

import 'package:dio/dio.dart';
import 'package:maia_flutter_client/core/utils/list_reorder.dart';
import 'package:maia_flutter_client/features/player/background/background_playback.dart';
import 'package:maia_flutter_client/features/player/data/player_repository.dart';
import 'package:maia_flutter_client/features/player/data/player_settings.dart';
import 'package:maia_flutter_client/features/sentences/data/sentence_model.dart';

Sentence playerSentence(int id, {String? english, String target = 'en'}) => Sentence(
      id: id,
      originalText: 'Zdanie $id',
      translatedText: english ?? 'Sentence $id',
      sourceLanguage: 'pl',
      targetLanguage: target,
      createdAt: '2026-12-30T10:00:00Z',
    );

/// Lista i ustawienia Playera "na serwerze" w pamięci.
class FakePlayerRepository extends PlayerRepository {
  List<Sentence> items;

  /// Zdania, które można dodać (My Sentences).
  final List<Sentence> library;
  bool shouldFail = false;
  PlayerSettings settings = const PlayerSettings(pauseSeconds: 0);
  int settingsUpdates = 0;

  FakePlayerRepository([List<Sentence>? items, this.library = const []])
      : items = items ?? [],
        super(Dio());

  void _check() {
    if (!shouldFail) return;
    final options = RequestOptions(path: '/');
    throw DioException(
      requestOptions: options,
      type: DioExceptionType.badResponse,
      response: Response(requestOptions: options, statusCode: 500, data: {'detail': 'Boom'}),
    );
  }

  @override
  Future<({List<Sentence> sentences, PlayerSettings settings})> getPlayer() async {
    _check();
    return (sentences: List.of(items), settings: settings);
  }

  @override
  Future<void> updateSettings({required PlayerSettings from, required PlayerSettings to}) async {
    await Future<void>.delayed(Duration.zero); // odpowiedź przychodzi później niż kolejne kliknięcia
    _check();
    settingsUpdates++;
    settings = to;
  }

  @override
  Future<bool> add(int sentenceId) async {
    _check();
    if (items.any((s) => s.id == sentenceId)) return false;
    items.add(library.firstWhere((s) => s.id == sentenceId));
    return true;
  }

  @override
  Future<void> remove(int sentenceId) async {
    _check();
    items.removeWhere((s) => s.id == sentenceId);
  }

  @override
  Future<List<Sentence>> reorder(int sentenceId, {int? previousId, int? nextId}) async {
    _check();
    final from = items.indexWhere((s) => s.id == sentenceId);
    final rest = List.of(items)..removeAt(from);
    final to = previousId == null ? 0 : rest.indexWhere((s) => s.id == previousId) + 1;
    return items = reorderList(items, from, to)!.items;
  }
}

/// Zapisuje, co trafiłoby do powiadomienia na Androidzie.
class FakeBackgroundPlayback implements BackgroundPlayback {
  final List<String> updates = [];
  PlaybackControls? controls;
  bool isAllowed = true;

  @override
  Future<bool> start(PlaybackControls controls) async {
    this.controls = controls;
    return isAllowed;
  }

  @override
  void update(Sentence? sentence, {required bool isPlaying}) {
    final update = '${sentence?.id}:${isPlaying ? 'play' : 'pause'}';
    if (updates.lastOrNull != update) updates.add(update);
  }
}
