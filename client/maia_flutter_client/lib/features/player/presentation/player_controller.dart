import 'dart:async';
import 'dart:math';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_languages.dart';
import '../../../core/network/api_error_handler.dart';
import '../../../core/speech/speech_controller.dart';
import '../../../core/utils/list_reorder.dart';
import '../../auth/presentation/controllers/auth_controller.dart';
import '../../sentences/data/sentence_model.dart';
import '../background/background_playback.dart';
import '../data/player_repository.dart';
import '../data/player_settings.dart';

class PlayerState extends Equatable {
  final List<Sentence> sentences;
  final bool isLoading;

  /// Błąd listy (serwer).
  final String? loadError;

  final int? currentId;

  /// Także w ciszy między zdaniami.
  final bool isPlaying;

  /// Dlaczego odtwarzanie samo się zatrzymało (np. brak głosu).
  final String? playbackError;
  final PlayerSettings settings;

  const PlayerState({
    this.sentences = const [],
    this.isLoading = false,
    this.loadError,
    this.currentId,
    this.isPlaying = false,
    this.playbackError,
    this.settings = const PlayerSettings(),
  });

  int get currentIndex => sentences.indexWhere((s) => s.id == currentId);

  Sentence? get current => currentIndex == -1 ? null : sentences[currentIndex];

  bool get canPlay => sentences.any((s) => s.hasEnglishText);

  /// Błędy znikają przy każdej zmianie, która ich nie podaje.
  PlayerState copyWith({
    List<Sentence>? sentences,
    bool? isLoading,
    String? loadError,
    int? Function()? currentId,
    bool? isPlaying,
    String? playbackError,
    PlayerSettings? settings,
  }) =>
      PlayerState(
        sentences: sentences ?? this.sentences,
        isLoading: isLoading ?? this.isLoading,
        loadError: loadError,
        currentId: currentId == null ? this.currentId : currentId(),
        isPlaying: isPlaying ?? this.isPlaying,
        playbackError: playbackError,
        settings: settings ?? this.settings,
      );

  @override
  List<Object?> get props => [sentences, isLoading, loadError, currentId, isPlaying, playbackError, settings];
}

enum PlayerAddResult { added, alreadyAdded }

/// Odtwarzacz zdań. Żyje niezależnie od ekranów, więc gra dalej po przejściu do innej sekcji.
class PlayerController extends Notifier<PlayerState> implements PlaybackControls {
  /// Po tylu błędach pod rząd odtwarzanie się zatrzymuje (pojedynczy błąd głosu je tylko pomija).
  static const _maxFailures = 3;

  late SpeechController _speech;
  late BackgroundPlayback _background;

  /// Numer bieżącego odtwarzania - przerwana pętla po nim poznaje, że ma się skończyć.
  int _run = 0;
  int _loadRequest = 0;
  Timer? _pauseTimer;

  /// Ustawienia, które ma serwer. Bieżące ([PlayerState.settings]) wyprzedzają je w czasie zapisu.
  PlayerSettings _savedSettings = const PlayerSettings();
  bool _isSavingSettings = false;

  /// Rośnie przy każdej zmianie i zapisie - lista pobrana w międzyczasie ma już stare ustawienia.
  int _settingsVersion = 0;

  /// Rośnie przy wylogowaniu.
  int _session = 0;

  PlayerRepository get _repository => ref.read(playerRepositoryProvider);

  @override
  PlayerState build() {
    _speech = ref.watch(speechControllerProvider.notifier);
    _background = ref.watch(backgroundPlaybackProvider);
    final isLoggedIn = ref.watch(authControllerProvider.select((s) => s.isAuthenticated));

    // Głośnik przy zdaniu wstrzymuje Player, także w ciszy między zdaniami
    ref.listen(speechControllerProvider, (_, owner) {
      if (owner != null && !identical(owner, this)) pause();
    });
    ref.onDispose(() {
      // Wylogowanie: lista należała do poprzedniego użytkownika
      _cancelRun();
      _loadRequest++;
      _session++;
      _isSavingSettings = false;
      _savedSettings = const PlayerSettings();
      final speech = _speech, background = _background;
      Future.microtask(() {
        speech.stop(this);
        background.update(null, isPlaying: false);
      });
    });

    if (!isLoggedIn) return const PlayerState();
    Future.microtask(load);
    return const PlayerState(isLoading: true);
  }

  void _emit(PlayerState next) {
    state = next;
    _background.update(next.current, isPlaying: next.isPlaying);
  }

  // ================= Lista =================

  Future<void> load() async {
    final request = ++_loadRequest;
    final settingsVersion = _settingsVersion;
    _emit(state.copyWith(isLoading: true, playbackError: state.playbackError));
    try {
      final player = await _repository.getPlayer();
      if (request != _loadRequest) return;
      if (!_isSavingSettings && settingsVersion == _settingsVersion) {
        _savedSettings = player.settings;
        _emitSettings(player.settings);
      }
      _setSentences(player.sentences);
    } catch (e) {
      if (request != _loadRequest) return;
      _emit(state.copyWith(isLoading: false, loadError: ApiErrorHandler.getErrorMessage(e)));
    }
  }

  /// Wyjątek przy błędzie serwera (komunikat pokazuje ekran, z którego dodano zdanie).
  Future<PlayerAddResult> add(Sentence sentence) async {
    final added = await _repository.add(sentence.id);
    unawaited(load());
    return added ? PlayerAddResult.added : PlayerAddResult.alreadyAdded;
  }

  /// Zwraca `false`, gdy serwer odmówił - zdanie wraca wtedy na listę.
  Future<bool> remove(int sentenceId) async {
    final previous = state.sentences;
    forget(sentenceId);
    try {
      await _repository.remove(sentenceId);
      return true;
    } catch (_) {
      _setSentences(previous);
      return false;
    }
  }

  /// Zdanie zniknęło (usunięte z Playera albo z "My Sentences").
  void forget(int sentenceId) {
    if (state.sentences.every((s) => s.id != sentenceId)) return;
    _setSentences(state.sentences.where((s) => s.id != sentenceId).toList());
  }

  /// Zdanie poprawione w innym miejscu aplikacji.
  void applyEdit(Sentence sentence) {
    if (state.sentences.every((s) => s.id != sentence.id)) return;
    _setSentences([for (final s in state.sentences) s.id == sentence.id ? sentence : s]);
  }

  /// Indeksy z `ReorderableListView.onReorderItem`. `false` = nie udało się zapisać, kolejność wraca.
  Future<bool> reorder(int oldIndex, int newIndex) async {
    final result = reorderList(state.sentences, oldIndex, newIndex);
    if (result == null) return true;
    final previous = state.sentences;
    _setSentences(result.items);
    try {
      await _repository.reorder(result.moved.id, previousId: result.previous?.id, nextId: result.next?.id);
      return true;
    } catch (_) {
      _setSentences(previous);
      return false;
    }
  }

  void _setSentences(List<Sentence> sentences) {
    final previous = state;
    var currentId = previous.currentId;
    if (sentences.every((s) => s.id != currentId)) {
      // Bieżące zdanie zniknęło: jego miejsce zajmuje najbliższe następne, które zostało
      final ids = sentences.map((s) => s.id).toSet();
      final following = previous.sentences.skip(max(0, previous.currentIndex)).where((s) => ids.contains(s.id));
      currentId = following.firstOrNull?.id ?? sentences.firstOrNull?.id;
    }
    _emit(previous.copyWith(
      sentences: sentences,
      isLoading: false,
      currentId: () => currentId,
      playbackError: previous.playbackError,
    ));
    if (previous.isPlaying && currentId != previous.currentId) {
      state.canPlay ? _startPlaying() : pause();
    }
  }

  // ================= Odtwarzanie =================

  @override
  Future<void> play() async {
    if (state.isPlaying || !state.canPlay) return;
    _startPlaying();
  }

  Future<void> playSentence(int sentenceId) async {
    if (state.sentences.every((s) => s.id != sentenceId || !s.hasEnglishText)) return;
    _emit(state.copyWith(currentId: () => sentenceId));
    _startPlaying();
  }

  /// Wznowienie czyta bieżące zdanie od początku.
  @override
  Future<void> pause() => _stopPlaying();

  @override
  Future<void> next() => _skip(1);

  @override
  Future<void> previous() => _skip(-1);

  Future<void> _skip(int step) async {
    final target = _neighbour(step);
    if (target == null) return;
    _emit(state.copyWith(currentId: () => target.id));
    if (state.isPlaying) _startPlaying();
  }

  /// Najbliższe zdanie z tekstem do przeczytania; za końcem listy znowu początek.
  Sentence? _neighbour(int step) {
    final count = state.sentences.length;
    final start = max(0, state.currentIndex);
    for (var i = 1; i <= count; i++) {
      final sentence = state.sentences[(start + i * step) % count];
      if (sentence.hasEnglishText) return sentence;
    }
    return null;
  }

  void _cancelRun() {
    _run++;
    _pauseTimer?.cancel();
  }

  Future<void> _stopPlaying({String? error}) async {
    if (!state.isPlaying) return;
    _cancelRun();
    _emit(state.copyWith(isPlaying: false, playbackError: error));
    await _speech.stop(this);
  }

  void _startPlaying() {
    _cancelRun();
    _emit(state.copyWith(isPlaying: true));
    unawaited(_playLoop(_run));
  }

  Future<void> _playLoop(int run) async {
    final isAllowed = await _background.start(this);
    if (run != _run) return;
    if (!isAllowed) return _stopPlaying(error: "Another app is using the sound right now.");

    var failures = 0;
    while (true) {
      final sentence = state.current;
      Duration? readingTime;
      if (sentence != null && sentence.hasEnglishText) {
        final result = await _speech.play(
          this,
          sentence.englishText,
          sentence.englishTextLanguage,
          speed: state.settings.speedPercent / 100,
          onFinished: (time) => readingTime = time,
        );
        if (run != _run) return;
        if (result == SpeechResult.noVoice) {
          final language = AppLanguages.getName(sentence.englishTextLanguage);
          return _stopPlaying(error: "This device has no voice for $language.");
        }
        failures = result == SpeechResult.failed ? failures + 1 : 0;
        if (failures == _maxFailures) return _stopPlaying(error: "Could not play the pronunciation.");
      }

      final next = _nextAfterCurrent();
      if (next == null) return _finish();
      await _silence(state.settings.pauseAfter(readingTime));
      if (run != _run) return;
      // Ustawienia i lista mogły się zmienić w czasie ciszy
      final following = _nextAfterCurrent();
      if (following == null) return _finish();
      if (following.id != state.currentId) _emit(state.copyWith(currentId: () => following.id));
    }
  }

  Sentence? _nextAfterCurrent() {
    final current = state.current;
    switch (state.settings.repeat) {
      case PlayerRepeat.one when current != null && current.hasEnglishText:
        return current;
      case PlayerRepeat.off:
        return state.sentences.skip(state.currentIndex + 1).where((s) => s.hasEnglishText).firstOrNull;
      case PlayerRepeat.one || PlayerRepeat.all:
        return _neighbour(1);
    }
  }

  /// Koniec listy bez powtarzania: następne "play" zacznie od początku.
  void _finish() {
    _cancelRun();
    _emit(state.copyWith(isPlaying: false, currentId: () => state.sentences.firstOrNull?.id));
  }

  Future<void> _silence(Duration duration) {
    // Zakończenie przez _cancelRun zostawia tę pętlę uśpioną na zawsze - nic więcej nie robi
    final done = Completer<void>();
    _pauseTimer = Timer(duration, done.complete);
    return done.future;
  }

  // ================= Ustawienia =================

  // Zmiana widoczna od razu; metody zwracają komunikat błędu, gdy serwer jej nie zapisał (wtedy znika).

  Future<String?> cycleRepeat() => _changeSettings(state.settings.copyWith(repeat: state.settings.repeat.next));

  Future<String?> setPause(int seconds) =>
      _changeSettings(state.settings.copyWith(pauseSeconds: seconds, isPauseAuto: false));

  /// Cisza tym dłuższa, im dłużej trwało zdanie.
  Future<String?> setAutoPause() => _changeSettings(state.settings.copyWith(isPauseAuto: true));

  /// Działa od następnego zdania (także przy powtórzeniu tego samego).
  Future<String?> setSpeed(int percent) => _changeSettings(state.settings.copyWith(speedPercent: percent));

  void _emitSettings(PlayerSettings settings) {
    _emit(state.copyWith(settings: settings, loadError: state.loadError, playbackError: state.playbackError));
  }

  Future<String?> _changeSettings(PlayerSettings settings) async {
    _settingsVersion++;
    _emitSettings(settings);
    if (_isSavingSettings) return null; // trwający zapis wyśle po sobie także tę zmianę

    final session = _session;
    _isSavingSettings = true;
    try {
      while (state.settings != _savedSettings) {
        final target = state.settings;
        await _repository.updateSettings(from: _savedSettings, to: target);
        if (session != _session) return null;
        _savedSettings = target;
      }
      return null;
    } catch (e) {
      if (session != _session) return null;
      _emitSettings(_savedSettings);
      return ApiErrorHandler.getErrorMessage(e);
    } finally {
      if (session == _session) {
        _isSavingSettings = false;
        _settingsVersion++;
      }
    }
  }
}

final playerControllerProvider = NotifierProvider<PlayerController, PlayerState>(PlayerController.new);
