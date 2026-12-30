import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/widgets/app_scaffold.dart';
import '../../home/home_routes.dart';
import 'controllers/settings_controller.dart';
import 'widgets/english_accent_selector.dart';
import 'widgets/language_selector.dart';
import 'widgets/username_editor.dart';
import 'widgets/subscription_card.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {

// Metoda wywołująca dialog z potwierdzeniem
  Future<void> _confirmAccountDeletion(BuildContext context) async {
    // ================= ZMIANA =================
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false, // Wymusza podjęcie decyzji przyciskami (nie można kliknąć w tło, żeby zamknąć)
      builder: (BuildContext dialogContext) {
        return const _DeleteAccountDialog(); // Odwołanie do naszej nowej klasy z polem tekstowym
      },
    );
    // ==========================================

    // Jeśli użytkownik przepisał tekst i potwierdził w dialogu
    if (confirmed == true && mounted) {
      _executeDeletion();
    }
  }

  Future<void> _executeDeletion() async {
    // Pobieramy przed await: po usunięciu konta (wylogowanie) router opuści /settings
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);

    final success = await ref
        .read(settingsControllerProvider.notifier)
        .deleteAccount();

    if (success) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            "Your account has been deleted. We're sorry to see you go!",
          ),
          backgroundColor: Colors.blueGrey,
          behavior: SnackBarBehavior.floating,
        ),
      );
      // Przekierowanie na stronę główną po wylogowaniu
      router.goNamed(HomeRoutes.home);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(settingsControllerProvider);

    return AppScaffold(
      title: "Settings",
      body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: 600,
          ), // Lekko szersze na ustawienia
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // --- Nagłówek ---
              const Row(
                children: [
                  Icon(Icons.settings, size: 32, color: Colors.deepPurple),
                  SizedBox(width: 12),
                  Text(
                    "Account Settings",
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 32),

              const SubscriptionCard(),

              const SizedBox(height: 16),

              const UsernameEditor(),

              const SizedBox(height: 16),

              const LanguageSelector(),

              const SizedBox(height: 16),

              const EnglishAccentSelector(),

              // const SizedBox(height: 48),

              // Tutaj w przyszłości pojawią się inne karty (np. Powiadomienia, Język)
              // Card(
              //   elevation: 1,
              //   child: Padding(
              //     padding: const EdgeInsets.all(16.0),
              //     child: Column(
              //       crossAxisAlignment: CrossAxisAlignment.start,
              //       children: [
              //         const Text(
              //           "Preferencje",
              //           style: TextStyle(
              //             fontSize: 18,
              //             fontWeight: FontWeight.w600,
              //           ),
              //         ),
              //         const SizedBox(height: 8),
              //         Text(
              //           "Wkrótce pojawią się tutaj opcje konfiguracyjne aplikacji...",
              //           style: TextStyle(color: Colors.grey.shade600),
              //         ),
              //       ],
              //     ),
              //   ),
              // ),

              const SizedBox(height: 48),

              // ================= DANGER ZONE =================
              const Text(
                "Danger Zone",
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Colors.red,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 8),

              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.red.shade200, width: 2),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.person_off_outlined,
                          color: Colors.red.shade700,
                          size: 28,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          "Delete Account",
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.red.shade900,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
"Deleting your account will result in the irreversible loss of all data associated with your profile."
                      "This action cannot be undone.",
                      style: TextStyle(color: Colors.red.shade900, height: 1.5),
                    ),
                    const SizedBox(height: 24),

                    // Box z błędem wewnątrz Danger Zone (jeśli API wyrzuci błąd przy usuwaniu)
                    if (state.error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16.0),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.red),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.error, color: Colors.red),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  state.error!,
                                  style: const TextStyle(
                                    color: Colors.red,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                    // Przycisk akcji
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: state.isLoading
                            ? null
                            : () => _confirmAccountDeletion(context),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.red.shade600,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                        ),
                        icon: state.isLoading
                            ? const SizedBox.shrink()
                            : const Icon(Icons.delete_forever),
                        label: state.isLoading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text("PERMANENTLY DELETE ACCOUNT"),
                      ),
                    ),
                  ],
                ),
              ),
              // ================= END DANGER ZONE =================
            ],
          ),
        ),
      ),
      ),
    );
  }
}


// ================= ZMIANA: NOWY WIDGET DO POTWIERDZANIA =================
class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _textController = TextEditingController();
  bool _isButtonEnabled = false;

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _onTextChanged(String value) {
    // ZMIANA: Zmieniono wymaganą frazę na "delete account"
    final isValid = value.trim().toLowerCase() == 'delete account';
    
    if (isValid != _isButtonEnabled) {
      setState(() {
        _isButtonEnabled = isValid;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: Colors.red, size: 32),
                  SizedBox(width: 12),
                  Text(
                    "Permanent Account Deletion",
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              const Text(
                "This operation is irreversible. You will lose access to all your phrases, vocabulary, and learning statistics.",
                style: TextStyle(fontSize: 15, height: 1.4),
              ),
              const SizedBox(height: 24),
              
              // Instrukcja dla użytkownika
              RichText(
                text: TextSpan(
                  style: TextStyle(fontSize: 14, color: Colors.grey.shade800),
                  children: const [
                    TextSpan(text: "To confirm, please type the words below: "),
                    TextSpan(
                      text: "DELETE ACCOUNT",
                      style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              
              // Pole tekstowe do wpisywania
              TextField(
                controller: _textController,
                onChanged: _onTextChanged,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: "Type 'DELETE ACCOUNT'",
                  contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
              ),
              
              const SizedBox(height: 32),
              
              // Przyciski akcji
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: const Text("CANCEL"),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _isButtonEnabled
                        ? () => Navigator.of(context).pop(true)
                        : null, // Jeśli tekst się nie zgadza, przycisk jest nieaktywny
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.red.shade600, // Ciemniejszy, "krwisty" czerwony
                      foregroundColor: Colors.white, // Biały tekst dla aktywnego
                      disabledBackgroundColor: Colors.red.shade300, // Lekko wyblakły czerwony dla nieaktywnego
                      disabledForegroundColor: Colors.white, // Wymuszenie białego tekstu dla nieaktywnego!
                    ),
                    child: const Text("YES, DELETE ACCOUNT"),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
// ================= KONIEC ZMIANY =================