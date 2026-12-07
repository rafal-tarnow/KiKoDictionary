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

/// Pusty stan listy: duża ikona, tytuł, podpowiedź i opcjonalny przycisk.
class CodeCardsEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  const CodeCardsEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32.0, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 72, color: Colors.deepPurple.shade100),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600, height: 1.4),
            ),
            if (action != null) ...[const SizedBox(height: 24), action!],
          ],
        ),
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
