import 'package:flutter/material.dart';

/// Czerwony pasek błędu z przyciskiem ponowienia (jak w Projects / Sentences).
class CodeCardsErrorBanner extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const CodeCardsErrorBanner({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: Colors.red.shade100,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: Colors.red.shade900),
          const SizedBox(width: 8),
          Expanded(child: Text(message, style: TextStyle(color: Colors.red.shade900))),
          TextButton.icon(
            onPressed: onRetry,
            icon: Icon(Icons.refresh, color: Colors.red.shade900),
            label: Text("Retry", style: TextStyle(color: Colors.red.shade900)),
          ),
        ],
      ),
    );
  }
}

/// Przycisk "Odśwież" w AppBarze - w trakcie ładowania pokazuje kółko i jest nieaktywny.
class CodeCardsRefreshButton extends StatelessWidget {
  final bool isLoading;
  final VoidCallback onPressed;

  const CodeCardsRefreshButton({super.key, required this.isLoading, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: "Refresh",
      onPressed: isLoading ? null : onPressed,
      icon: isLoading
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black54),
            )
          : const Icon(Icons.refresh),
    );
  }
}

/// Cień podnoszonego elementu podczas przeciągania.
Widget codeCardsDragProxyDecorator(Widget child, int index, Animation<double> animation) {
  return Material(elevation: 6, color: Colors.transparent, child: child);
}

/// Potwierdzenie usunięcia. Zwraca `true` po kliknięciu DELETE.
Future<bool> showCodeCardsConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = "DELETE",
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text("CANCEL")),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          style: TextButton.styleFrom(foregroundColor: Colors.red),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
