import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_flutter_client/core/speech/english_accent.dart';
import 'package:maia_flutter_client/features/auth/data/models/user_model.dart';
import 'package:maia_flutter_client/features/auth/presentation/controllers/auth_controller.dart';
import 'package:maia_flutter_client/features/settings/presentation/widgets/english_accent_selector.dart';
import 'package:maia_flutter_client/features/user/data/models/user_profile_model.dart';
import 'package:maia_flutter_client/features/user/data/user_repository.dart';
import 'package:maia_flutter_client/features/user/presentation/controllers/user_controller.dart';
import 'package:maia_flutter_client/features/user/presentation/english_accent_provider.dart';

import '../../core/routing/routing_fakes.dart';

class _FakeUserRepository extends UserRepository {
  EnglishAccent accent = EnglishAccent.american;
  bool shouldFail = false;

  _FakeUserRepository() : super(Dio());

  @override
  Future<User> getUserMe() async => testUser(accent: accent);

  @override
  Future<UserProfile> updateProfile({
    String? nativeLanguage,
    bool? isOnboardingCompleted,
    EnglishAccent? englishAccent,
  }) async {
    if (shouldFail) throw DioException(requestOptions: RequestOptions(), type: DioExceptionType.connectionError);
    accent = englishAccent!;
    return testUser(accent: accent).profile!;
  }
}

void main() {
  test('profil z serwera: brak pola i nieznana wartość = amerykański', () {
    EnglishAccent parse(Map<String, dynamic> json) => UserProfile.fromJson(json).englishAccent;
    expect(parse({'english_accent': 'en-GB'}), EnglishAccent.british);
    expect(parse({'english_accent': 'en-US'}), EnglishAccent.american);
    expect(parse({}), EnglishAccent.american);
    expect(parse({'english_accent': 'en-AU'}), EnglishAccent.american);
  });

  testWidgets('wybór zapisuje się na serwerze i od razu obowiązuje; błąd przywraca poprzedni', (tester) async {
    final repo = _FakeUserRepository();
    final container = ProviderContainer(overrides: [
      userRepositoryProvider.overrideWithValue(repo),
      authControllerProvider.overrideWith((ref) => FakeAuthController(loggedIn: true)),
    ]);
    addTearDown(container.dispose);
    await container.read(userControllerProvider.notifier).fetchUser();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: EnglishAccentSelector())),
      ),
    );
    Set<EnglishAccent> selected() =>
        tester.widget<SegmentedButton<EnglishAccent>>(find.byType(SegmentedButton<EnglishAccent>)).selected;

    expect(selected(), {EnglishAccent.american});
    await tester.tap(find.text('British'));
    await tester.pumpAndSettle();
    expect(repo.accent, EnglishAccent.british);
    expect(selected(), {EnglishAccent.british});
    expect(container.read(englishAccentProvider), EnglishAccent.british);

    repo.shouldFail = true;
    await tester.tap(find.text('American'));
    await tester.pumpAndSettle();
    expect(selected(), {EnglishAccent.british});
    expect(find.byType(SnackBar), findsOneWidget);
  });
}
