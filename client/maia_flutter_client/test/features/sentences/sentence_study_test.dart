import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:maia_flutter_client/core/routing/app_router.dart';
import 'package:maia_flutter_client/core/spaced_repetition/review_models.dart';
import 'package:maia_flutter_client/core/speech/speech_engine.dart';
import 'package:maia_flutter_client/features/auth/presentation/controllers/auth_controller.dart';
import 'package:maia_flutter_client/features/player/background/background_playback.dart';
import 'package:maia_flutter_client/features/player/data/player_repository.dart';
import 'package:maia_flutter_client/features/sentences/data/sentence_model.dart';
import 'package:maia_flutter_client/features/sentences/data/sentence_review_models.dart';
import 'package:maia_flutter_client/features/sentences/data/sentence_update_model.dart';
import 'package:maia_flutter_client/features/sentences/data/sentences_repository.dart';
import 'package:maia_flutter_client/features/user/presentation/controllers/user_controller.dart';
import 'package:maia_flutter_client/main.dart';
import '../../core/routing/routing_fakes.dart';
import '../../core/speech/fake_speech_engine.dart';
import '../player/player_fakes.dart';

const _preview = IntervalPreview({
  ReviewRating.again: Duration(minutes: 10),
  ReviewRating.hard: Duration(hours: 12),
  ReviewRating.good: Duration(days: 1),
  ReviewRating.easy: Duration(days: 4),
});

Sentence _sentence(
  int id, {
  String? original,
  String? translated,
  String source = 'pl',
  String target = 'en',
  DateTime? dueAt,
}) =>
    Sentence(
      id: id,
      originalText: original ?? 'Zdanie $id',
      translatedText: translated ?? 'Sentence $id',
      sourceLanguage: source,
      targetLanguage: target,
      createdAt: '2026-12-27T10:00:00Z',
      position: id * 1000.0,
      dueAt: dueAt,
    );

/// Mały "serwer" w pamięci: zaległe przed nowymi, ocena ustawia termin w przyszłości.
class _FakeSentencesRepository extends SentencesRepository {
  final List<Sentence> items;
  final List<({int id, ReviewRating rating})> reviews = [];
  bool failReview = false;

  _FakeSentencesRepository(this.items) : super(Dio());

  Iterable<Sentence> get _due => items.where((s) => s.dueAt != null && !s.dueAt!.isAfter(DateTime.now()));

  Iterable<Sentence> get _new => items.where((s) => s.isNew);

  Sentence _store(Sentence sentence) {
    items[items.indexWhere((s) => s.id == sentence.id)] = sentence;
    return sentence;
  }

  @override
  Future<SentencesResponse> getSentences({required int page, int perPage = 10}) async =>
      SentencesResponse(List.of(items), 1);

  @override
  Future<SentenceReviewStats> getReviewStats() async {
    final future = items.map((s) => s.dueAt).nonNulls.where((d) => d.isAfter(DateTime.now())).toList()..sort();
    return SentenceReviewStats(
      total: items.length,
      dueCount: _due.length,
      newCount: _new.length,
      nextDueAt: future.firstOrNull,
    );
  }

  @override
  Future<List<SentenceReviewItem>> getReviewBatch({int limit = 20}) async => [
        for (final sentence in [..._due, ..._new].take(limit))
          SentenceReviewItem(sentence: sentence, nextIntervals: _preview),
      ];

  @override
  Future<SentenceReviewItem> reviewSentence(int id, ReviewRating rating) async {
    if (failReview) throw DioException(requestOptions: RequestOptions(), type: DioExceptionType.connectionError);
    reviews.add((id: id, rating: rating));
    final old = items.firstWhere((s) => s.id == id);
    // 5 minut zapasu, żeby opis terminu ("in 1d") nie zależał od czasu trwania testu
    final dueAt = DateTime.now().add(_preview[rating]! + const Duration(minutes: 5));
    final updated = _sentence(id, original: old.originalText, translated: old.translatedText, dueAt: dueAt);
    return SentenceReviewItem(sentence: _store(updated), nextIntervals: _preview);
  }

  @override
  Future<Sentence> resetProgress(int id) async => _store(_sentence(id));

  @override
  Future<Sentence> updateSentence({required int id, required SentenceUpdate data}) async {
    final old = items.firstWhere((s) => s.id == id);
    return _store(_sentence(id, original: data.originalText, translated: data.translatedText, dueAt: old.dueAt));
  }
}

void main() {
  late GoRouter router;
  late FakeSpeechEngine speech;
  late FakePlayerRepository player;

  String location() => router.routerDelegate.currentConfiguration.uri.toString();

  Future<_FakeSentencesRepository> pumpApp(
    WidgetTester tester,
    List<Sentence> sentences, {
    String path = '/sentences',
    double width = 400,
  }) async {
    tester.view.physicalSize = Size(width * 3, 800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final repo = _FakeSentencesRepository(sentences);
    speech = FakeSpeechEngine();
    player = FakePlayerRepository([], repo.items);
    final container = ProviderContainer(overrides: [
      authControllerProvider.overrideWith((ref) => FakeAuthController(loggedIn: true)),
      userControllerProvider.overrideWith((ref) => FakeUserController(testUser())),
      sentencesRepositoryProvider.overrideWithValue(repo),
      speechEngineProvider.overrideWithValue(speech),
      playerRepositoryProvider.overrideWithValue(player),
      backgroundPlaybackProvider.overrideWithValue(FakeBackgroundPlayback()),
    ]);
    addTearDown(container.dispose);
    router = container.read(appRouterProvider);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const MyApp()));
    router.go(path);
    await tester.pumpAndSettle();
    return repo;
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  test('JSON: termin z serwera (UTC) i brak postępu w odpowiedzi społeczności', () {
    final json = {
      'id': 1,
      'original_text': 'Pies',
      'translated_text': 'Dog',
      'source_language': 'pl',
      'target_language': 'en',
      'created_at': '2026-12-27T10:00:00',
    };

    expect(Sentence.fromJson(json).isNew, isTrue);
    final reviewed = Sentence.fromJson({...json, 'due_at': '2026-12-28T12:00:00Z', 'lapses': 2});
    expect(reviewed.dueAt, DateTime.utc(2026, 12, 28, 12));
    expect(reviewed.lapses, 2);
  });

  testWidgets('cała sesja: zaległe przed nowymi, "Again" wraca, lista pokazuje terminy', (tester) async {
    final overdue = DateTime.now().subtract(const Duration(days: 1));
    final repo = await pumpApp(tester, [_sentence(1), _sentence(2, dueAt: overdue)]);
    expect(find.text('1 due'), findsOneWidget);
    expect(find.text('1 new'), findsOneWidget);

    await tapText(tester, 'STUDY NOW · 2 sentences');
    expect(location(), '/sentences/study');
    expect(find.text('REVIEW'), findsOneWidget);
    expect(find.text('Zdanie 2'), findsOneWidget);
    expect(find.text('Sentence 2'), findsNothing); // odpowiedź jeszcze ukryta

    await tapText(tester, 'SHOW ANSWER');
    expect(find.text('Sentence 2'), findsOneWidget);
    expect(find.text('12h'), findsOneWidget); // podpis pod "Hard"
    await tapText(tester, 'Again');

    expect(find.text('NEW SENTENCE'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.space); // skróty jak w Code Cards
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
    await tester.pumpAndSettle();

    expect(find.text('Zdanie 2'), findsOneWidget);
    await tapText(tester, 'SHOW ANSWER');
    await tapText(tester, 'Easy');
    expect(find.text('Session complete!'), findsOneWidget);
    expect(repo.reviews, [
      (id: 2, rating: ReviewRating.again),
      (id: 1, rating: ReviewRating.good),
      (id: 2, rating: ReviewRating.easy),
    ]);

    await tapText(tester, 'BACK TO SENTENCES');
    expect(location(), '/sentences');
    expect(find.text('All caught up! Next review in 1d.'), findsOneWidget);
    expect(find.text('in 1d'), findsOneWidget);
    expect(find.text('in 4d'), findsOneWidget);
  });

  testWidgets('pytaniem jest język ojczysty także wtedy, gdy oryginał jest po angielsku', (tester) async {
    await pumpApp(
      tester,
      [_sentence(1, original: 'Dog', translated: 'Pies', source: 'en', target: 'pl')],
      path: '/sentences/study',
    );

    expect(find.text('Pies'), findsOneWidget);
    expect(find.text('Dog'), findsNothing);
    await tapText(tester, 'SHOW ANSWER');
    expect(find.text('Dog'), findsOneWidget);
  });

  testWidgets('edycja z menu na karcie wraca do tego samego zdania w przerwanej sesji', (tester) async {
    // Szerszy ekran: czcionka testowa jest dużo szersza od prawdziwej i nie mieści się w oknie edycji
    await pumpApp(tester, [_sentence(1), _sentence(2)], path: '/sentences/study', width: 600);
    await tapText(tester, 'SHOW ANSWER');
    await tapText(tester, 'Good');
    await tapText(tester, 'SHOW ANSWER');

    // Menu jest na karcie, na wysokości etykiety, a nie w AppBarze
    final menu = find.byTooltip('More actions');
    expect(find.descendant(of: find.byType(AppBar), matching: menu), findsNothing);
    expect(tester.getCenter(menu).dy, closeTo(tester.getCenter(find.text('NEW SENTENCE')).dy, 4));
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tapText(tester, 'Edit');
    await tester.enterText(find.widgetWithText(TextFormField, 'Sentence 2'), 'Fixed sentence');
    await tester.tap(find.text('Save changes'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));

    expect(location(), '/sentences/study');
    expect(find.text('Zdanie 2'), findsOneWidget);
    expect(find.text('Fixed sentence'), findsOneWidget); // odpowiedź nadal odsłonięta
    expect(find.text('1 / 2'), findsOneWidget);
    // Komunikat o zapisie nie zasłania przycisków ocen
    expect(tester.getRect(find.byType(SnackBar)).bottom, lessThanOrEqualTo(tester.getRect(find.text('Good')).top));
    await tester.pumpAndSettle();
  });

  testWidgets('wymowa: dopiero po odsłonięciu, ocena ją ucisza, a skróty klawiszowe działają dalej', (tester) async {
    final repo = await pumpApp(tester, [_sentence(1), _sentence(2)], path: '/sentences/study');
    expect(find.byTooltip('Play pronunciation'), findsNothing);

    await tapText(tester, 'SHOW ANSWER');
    await tester.tap(find.byTooltip('Play pronunciation'));
    await tester.pumpAndSettle();
    expect(speech.spoken, ['Sentence 1']);

    await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
    await tester.pumpAndSettle();
    expect(repo.reviews, [(id: 1, rating: ReviewRating.good)]);
    expect(speech.isSpeaking, isFalse);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(find.text('Sentence 2'), findsOneWidget);
  });

  testWidgets('nieudana ocena: komunikat i to samo zdanie do ponownej próby', (tester) async {
    final repo = await pumpApp(tester, [_sentence(1)], path: '/sentences/study');
    repo.failReview = true;

    await tapText(tester, 'SHOW ANSWER');
    await tapText(tester, 'Good');

    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('Sentence 1'), findsOneWidget);
    expect(find.text('0 / 1'), findsOneWidget);
  });

  testWidgets('"Reset progress" jest tylko dla powtarzanych zdań i robi z nich nowe', (tester) async {
    await pumpApp(tester, [_sentence(1), _sentence(2, dueAt: DateTime.now().add(const Duration(days: 6, hours: 1)))]);

    await tester.tap(find.byTooltip('More actions').first);
    await tester.pumpAndSettle();
    expect(find.text('Reset progress'), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('More actions').last);
    await tester.pumpAndSettle();
    await tapText(tester, 'Reset progress');
    await tapText(tester, 'RESET');

    expect(find.text('in 6d'), findsNothing);
    expect(find.text('2 new'), findsOneWidget);
  });

  testWidgets('niepełne zdanie nie ma statusu nauki', (tester) async {
    await pumpApp(tester, [_sentence(1, original: '')]);

    expect(find.text('New'), findsNothing);
  });

  group('"Add to player"', () {
    Future<void> addFromMenu(WidgetTester tester) async {
      await tester.tap(find.byTooltip('More actions').first);
      await tester.pumpAndSettle();
      expect(find.text('Remove from player'), findsNothing); // usuwa się tylko w Playerze
      await tapText(tester, 'Add to player');
    }

    testWidgets('z listy: dodaje raz, a potem mówi, że zdanie już tam jest', (tester) async {
      await pumpApp(tester, [_sentence(1), _sentence(2)]);

      await addFromMenu(tester);
      expect(player.items.map((s) => s.id), [1]);
      expect(find.text('Added to the player.'), findsOneWidget);

      await addFromMenu(tester);
      expect(player.items, hasLength(1));
      expect(find.text('This sentence is already in the player.'), findsOneWidget);
    });

    testWidgets('z trybu nauki, bez przerywania sesji', (tester) async {
      await pumpApp(tester, [_sentence(1), _sentence(2)], path: '/sentences/study');

      await addFromMenu(tester);

      expect(player.items.map((s) => s.id), [1]);
      expect(find.text('Added to the player.'), findsOneWidget);
      expect(find.text('Zdanie 1'), findsOneWidget);
      expect(find.text('SHOW ANSWER'), findsOneWidget);
    });

    testWidgets('błąd serwera widać na ekranie', (tester) async {
      await pumpApp(tester, [_sentence(1)]);
      player.shouldFail = true;
      await addFromMenu(tester);
      expect(find.text('Boom'), findsOneWidget);
    });

    testWidgets('zdania bez angielskiego tekstu nie da się dodać', (tester) async {
      await pumpApp(tester, [_sentence(1, translated: '')]);
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Add to player'), findsNothing);
    });
  });
}
