import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../auth/presentation/controllers/auth_controller.dart';
import '../data/sentence_review_models.dart';
import '../data/sentences_repository.dart';
import 'sentences_provider.dart';

/// Liczniki nauki nad listą "My Sentences".
///
/// Obserwuje listę zdań, więc same odświeżają się po dodaniu, usunięciu, ocenie
/// i przeładowaniu strony. `null` = gość albo pusta lista (nie ma czego liczyć).
final sentenceReviewStatsProvider = FutureProvider.autoDispose<SentenceReviewStats?>((ref) async {
  final isLoggedIn = ref.watch(authControllerProvider.select((s) => s.isAuthenticated));
  final sentences = ref.watch(sentencesProvider.select((s) => s.sentences));
  if (!isLoggedIn || sentences.isEmpty) return null;
  return ref.watch(sentencesRepositoryProvider).getReviewStats();
});
