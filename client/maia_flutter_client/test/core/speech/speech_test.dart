import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_flutter_client/core/speech/speech_controller.dart';
import 'package:maia_flutter_client/core/speech/speech_engine.dart';

import 'fake_speech_engine.dart';

void main() {
  group('splitForSpeech', () {
    test('krótki tekst zostaje w całości', () {
      expect(splitForSpeech('  How are\n you?  '), ['How are you?']);
      expect(splitForSpeech('   '), isEmpty);
    });

    test('długi tekst dzieli się na granicy zdań, bez gubienia słów', () {
      final text = List.generate(12, (i) => 'This is sentence number $i, and it is quite long.').join(' ');
      final parts = splitForSpeech(text);

      expect(parts.length, greaterThan(1));
      expect(parts.every((p) => p.length <= 160 && p.endsWith('.')), isTrue);
      expect(parts.join(' '), text);
    });

    test('bez kropek dzieli na przecinkach, potem spacjach, a w ostateczności w środku słowa', () {
      expect(splitForSpeech('aaa bbb, ccc ddd', maxLength: 12), ['aaa bbb,', 'ccc ddd']);
      expect(splitForSpeech('aaa bbb ccc', maxLength: 8), ['aaa bbb', 'ccc']);
      expect(splitForSpeech('abcdefgh', maxLength: 5), ['abcde', 'fgh']);
    });
  });

  test('matchLocale: preferowana odmiana, inna odmiana, zapis z Androida, brak języka', () {
    expect(matchLocale(['pl-PL', 'en-AU', 'en-US'], 'en', 'en-US'), 'en-US');
    expect(matchLocale(['pl_PL', 'en_AU', 'en_US'], 'en', 'en-US'), 'en_US');
    expect(matchLocale(['pl-PL', 'en-GB'], 'en', 'en-US'), 'en-GB');
    expect(matchLocale(['pl-PL', 'es-ES'], 'en', 'en-US'), isNull);
  });

  group('SpeechController', () {
    late FakeSpeechEngine engine;
    late ProviderContainer container;
    late SpeechController speech;
    final a = Object(), b = Object();

    setUp(() {
      engine = FakeSpeechEngine();
      container = ProviderContainer(overrides: [speechEngineProvider.overrideWithValue(engine)]);
      speech = container.read(speechControllerProvider.notifier);
    });
    tearDown(() => container.dispose());

    test('długi tekst gra część po części, a na końcu jest cisza', () async {
      final playing = speech.play(a, '${'a' * 150}. ${'b' * 150}.', 'en');
      await pumpEventQueue();
      expect(engine.spoken, hasLength(1));
      engine.finish();
      await pumpEventQueue();
      expect(engine.spoken, hasLength(2));
      expect(container.read(speechControllerProvider), a);
      engine.finish();
      expect(await playing, SpeechResult.ok);
      expect(container.read(speechControllerProvider), isNull);
    });

    test('podaje łączny czas czytania wszystkich części, ale nie po przerwaniu', () async {
      final times = <Duration>[];
      final playing = speech.play(a, '${'a' * 150}. ${'b' * 150}.', 'en', onFinished: times.add);
      await pumpEventQueue();
      engine.finish(const Duration(seconds: 3));
      await pumpEventQueue();
      expect(times, isEmpty);
      engine.finish(const Duration(seconds: 2));
      await playing;
      expect(times, [const Duration(seconds: 5)]);

      speech.play(a, 'Hello', 'en', onFinished: times.add);
      await pumpEventQueue();
      await speech.stop(a);
      await pumpEventQueue();
      expect(times, hasLength(1));
    });

    test('nowy tekst przerywa poprzedni razem z jego dalszymi częściami', () async {
      final first = speech.play(a, '${'a' * 150}. ${'b' * 150}.', 'en');
      await pumpEventQueue();
      final second = speech.play(b, 'Hello', 'en');
      expect(await first, SpeechResult.ok);
      await pumpEventQueue();
      expect(engine.spoken.last, 'Hello');
      expect(engine.spoken, hasLength(2));
      expect(container.read(speechControllerProvider), b);
      engine.finish();
      await second;
    });

    test('szybkie klikanie różnych zdań: gra tylko ostatnie', () async {
      final all = [for (final text in ['1', '2', '3']) speech.play(Object(), text, 'en')];
      await pumpEventQueue();
      expect(engine.spoken, ['3']);
      engine.finish();
      expect(await Future.wait(all), everyElement(SpeechResult.ok));
      expect(container.read(speechControllerProvider), isNull);
    });

    test('stop ucisza tylko własny tekst', () async {
      speech.play(a, 'Hello', 'en');
      await pumpEventQueue();
      await speech.stop(b);
      expect(engine.isSpeaking, isTrue);
      await speech.stop(a);
      expect(engine.isSpeaking, isFalse);
      expect(container.read(speechControllerProvider), isNull);
    });

    test('brak głosu i błąd odtwarzania nie zostawiają przycisku w stanie "gra"', () async {
      expect(await speech.play(a, 'Привіт', 'uk'), SpeechResult.noVoice);
      expect(engine.spoken, isEmpty);
      engine.failSpeaking = true;
      expect(await speech.play(a, 'Hello', 'en'), SpeechResult.failed);
      expect(container.read(speechControllerProvider), isNull);
    });
  });

  group('DeviceSpeechEngine (Android)', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('flutter_tts');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late List<MethodCall> calls;

    Future<void> event(String name, [Object? argument]) => messenger.handlePlatformMessage(
        'flutter_tts', const StandardMethodCodec().encodeMethodCall(MethodCall(name, argument)), (_) {});

    setUp(() {
      calls = [];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'setLanguage') return (call.arguments as String).startsWith('uk') ? 0 : 1;
        return 1;
      });
    });
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('język: preferowana odmiana i informacja o braku głosu', () async {
      final engine = DeviceSpeechEngine();
      expect(await engine.setLanguage('en'), isTrue);
      expect(calls.last.arguments, 'en-US');
      expect(await engine.setLanguage('en', preferredLocale: 'en-GB'), isTrue);
      expect(calls.last.arguments, 'en-GB');
      expect(await engine.setLanguage('uk'), isFalse);
    });

    test('czas czytania liczy się od startu głosu, a nie od polecenia', () async {
      final speaking = DeviceSpeechEngine().speak('Hello');
      await Future<void>.delayed(const Duration(milliseconds: 400));
      await event('speak.onStart');
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await event('speak.onComplete');
      expect((await speaking).inMilliseconds, inInclusiveRange(80, 350));
    });

    test('speak czeka na koniec czytania, stop na faktyczną ciszę', () async {
      final engine = DeviceSpeechEngine();
      var done = false;
      Future<void> speaking = engine.speak('Hello').then((_) => done = true);
      await event('speak.onStart');
      await pumpEventQueue();
      expect(done, isFalse);
      await event('speak.onComplete');
      await speaking;

      speaking = engine.speak('Hello');
      await event('speak.onStart');
      var stopped = false;
      final stopping = engine.stop().then((_) => stopped = true);
      await pumpEventQueue();
      expect(calls.last.method, 'stop');
      expect(stopped, isFalse);
      await event('speak.onCancel');
      await Future.wait([stopping, speaking]);
    });

    test('tempo: ustawiane tylko przy zmianie, w jednostkach danej platformy', () async {
      final engine = DeviceSpeechEngine();
      Future<void> speak(double speed) async {
        final speaking = engine.speak('Hello', speed: speed);
        await pumpEventQueue();
        await event('speak.onStart');
        await event('speak.onComplete');
        await speaking;
      }

      await speak(1);
      await speak(0.8);
      await speak(0.8);
      await speak(1); // głośnik przy zdaniu po Playerze
      expect(calls.where((c) => c.method == 'setSpeechRate').map((c) => c.arguments), [0.4, 0.5]);

      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      expect(DeviceSpeechEngine.platformRate(1), 0.5);
      expect(DeviceSpeechEngine.platformRate(0.5), 0);
    });

    test('zajęty silnik (Windows): próba jest ponawiana', () async {
      var busy = true;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (!busy) return 1;
        busy = false;
        return 0;
      });
      final speaking = DeviceSpeechEngine().speak('Hello');
      await Future<void>.delayed(const Duration(milliseconds: 150));
      await event('speak.onStart');
      await event('speak.onComplete');
      await speaking;
      expect(calls.where((c) => c.method == 'speak'), hasLength(2));
    });

    test('błąd silnika trafia do wywołującego, przerwanie w przeglądarce nie jest błędem', () async {
      final engine = DeviceSpeechEngine();
      final failing = expectLater(engine.speak('Hello'), throwsStateError);
      await pumpEventQueue();
      await event('speak.onError', 'synthesis-failed');
      await failing;

      final interrupted = engine.speak('Hello');
      await event('speak.onStart');
      await event('speak.onError', 'interrupted');
      await interrupted;
    });
  });
}
