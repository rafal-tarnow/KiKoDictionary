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

  final PlayerRepeat repeat;

  /// Cisza po każdym zdaniu (czas na powtórzenie na głos).
  final int pauseSeconds;

  /// Tempo czytania w procentach (100 = zwykłe).
  final int speedPercent;

  const PlayerSettings({this.repeat = PlayerRepeat.all, this.pauseSeconds = 2, this.speedPercent = 100});

  factory PlayerSettings.fromJson(Map<String, dynamic> json) => PlayerSettings(
        repeat: PlayerRepeat.values.asNameMap()[json['repeat']] ?? PlayerRepeat.all,
        pauseSeconds: json['pause_seconds'] as int,
        speedPercent: json['speed_percent'] as int,
      );

  Map<String, dynamic> toJson() => {
        'repeat': repeat.name,
        'pause_seconds': pauseSeconds,
        'speed_percent': speedPercent,
      };

  PlayerSettings copyWith({PlayerRepeat? repeat, int? pauseSeconds, int? speedPercent}) => PlayerSettings(
        repeat: repeat ?? this.repeat,
        pauseSeconds: pauseSeconds ?? this.pauseSeconds,
        speedPercent: speedPercent ?? this.speedPercent,
      );

  @override
  List<Object?> get props => [repeat, pauseSeconds, speedPercent];
}
