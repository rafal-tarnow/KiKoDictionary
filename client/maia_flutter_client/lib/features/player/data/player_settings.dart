import 'package:equatable/equatable.dart';

/// all = cała lista w kółko, one = jedno zdanie w kółko, off = lista raz do końca.
enum PlayerRepeat {
  all,
  one,
  off;

  PlayerRepeat get next => values[(index + 1) % values.length];
}

/// Ustawienia Playera, zapisane na serwerze razem z listą (wspólne dla urządzeń użytkownika).
class PlayerSettings extends Equatable {
  static const pauseOptions = [0, 1, 2, 3, 5];
  static const speedOptions = [50, 60, 70, 80, 90, 100, 120, 150];

  // Cisza "Auto" = czas czytania × 1.2 + 1 s: tyle, żeby zdążyć zacząć i powtórzyć zdanie trochę wolniej
  static const _autoPauseFactor = 1.2;
  static const _autoPauseMargin = Duration(seconds: 1);

  /// Gdy nie udało się zmierzyć czytania (np. błąd głosu).
  static const _autoPauseFallback = Duration(seconds: 2);

  /// Pomiar bywa zawyżony, np. gdy komputer zasnął w trakcie zdania.
  static const _autoPauseLimit = Duration(minutes: 1);

  final PlayerRepeat repeat;

  /// Cisza po każdym zdaniu (czas na powtórzenie na głos).
  final int pauseSeconds;

  /// Cisza dobierana do każdego zdania zamiast stałej [pauseSeconds].
  final bool isPauseAuto;

  /// Tempo czytania w procentach (100 = zwykłe).
  final int speedPercent;

  const PlayerSettings({
    this.repeat = PlayerRepeat.all,
    this.pauseSeconds = 2,
    this.isPauseAuto = false,
    this.speedPercent = 100,
  });

  factory PlayerSettings.fromJson(Map<String, dynamic> json) => PlayerSettings(
        repeat: PlayerRepeat.values.asNameMap()[json['repeat']] ?? PlayerRepeat.all,
        pauseSeconds: json['pause_seconds'] as int,
        isPauseAuto: json['pause_auto'] == true, // starszy serwer nie zna tego pola
        speedPercent: json['speed_percent'] as int,
      );

  Map<String, dynamic> toJson() => {
        'repeat': repeat.name,
        'pause_seconds': pauseSeconds,
        'pause_auto': isPauseAuto,
        'speed_percent': speedPercent,
      };

  /// Cisza po zdaniu czytanym przez [readingTime] (`null` = nie wiadomo, ile trwało).
  Duration pauseAfter(Duration? readingTime) {
    if (!isPauseAuto) return Duration(seconds: pauseSeconds);
    if (readingTime == null) return _autoPauseFallback;
    final pause = readingTime * _autoPauseFactor + _autoPauseMargin;
    return pause < _autoPauseLimit ? pause : _autoPauseLimit;
  }

  PlayerSettings copyWith({PlayerRepeat? repeat, int? pauseSeconds, bool? isPauseAuto, int? speedPercent}) =>
      PlayerSettings(
        repeat: repeat ?? this.repeat,
        pauseSeconds: pauseSeconds ?? this.pauseSeconds,
        isPauseAuto: isPauseAuto ?? this.isPauseAuto,
        speedPercent: speedPercent ?? this.speedPercent,
      );

  @override
  List<Object?> get props => [repeat, pauseSeconds, isPauseAuto, speedPercent];
}
