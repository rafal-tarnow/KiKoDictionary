import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/speech/english_accent.dart';
import 'controllers/user_controller.dart';

/// Akcent wybrany w ustawieniach (gość i niewczytany profil: amerykański).
final englishAccentProvider = Provider<EnglishAccent>((ref) {
  return ref.watch(userControllerProvider.select((user) => user.valueOrNull?.profile?.englishAccent)) ??
      EnglishAccent.american;
});
