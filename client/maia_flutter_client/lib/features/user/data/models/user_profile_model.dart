import '../../../../core/speech/english_accent.dart';

class UserProfile {
  final String nativeLanguage;
  final String uiTheme;
  final bool isOnboardingCompleted;
  final EnglishAccent englishAccent;

  UserProfile({
    required this.nativeLanguage,
    required this.uiTheme,
    required this.isOnboardingCompleted,
    this.englishAccent = EnglishAccent.american,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      nativeLanguage: json['native_language'] as String? ?? 'en',
      uiTheme: json['ui_theme'] as String? ?? 'system',
      isOnboardingCompleted: json['is_onboarding_completed'] as bool? ?? false,
      englishAccent: EnglishAccent.fromLocale(json['english_accent'] as String?),
    );
  }
}