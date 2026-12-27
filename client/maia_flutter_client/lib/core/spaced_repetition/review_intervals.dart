/// Krótki opis odstępu do kolejnej powtórki na przyciskach oceny: "10m", "12h", "6d", "3mo", "1.5y".
String formatReviewInterval(Duration interval) {
  final minutes = interval.inMinutes;
  if (minutes < 60) return '${minutes < 1 ? 1 : minutes}m';
  final hours = interval.inHours;
  if (hours < 24) return '${hours}h';
  final days = (interval.inHours / 24).round();
  if (days < 30) return '${days}d';
  if (days < 365) return '${(days / 30).round()}mo';
  final years = days / 365;
  return years < 10 ? '${_oneDecimal(years)}y' : '${years.round()}y';
}

/// Kiedy karta wraca na liście kart: "New", "Due", "in 3h", "in 6d", "in 2mo".
String describeDue(DateTime? dueAt, {DateTime? now}) {
  if (dueAt == null) return 'New';
  final difference = dueAt.difference(now ?? DateTime.now());
  if (difference <= Duration.zero) return 'Due';
  return 'in ${formatReviewInterval(difference)}';
}

String _oneDecimal(double value) {
  final rounded = (value * 10).round() / 10;
  return rounded == rounded.roundToDouble() ? rounded.toStringAsFixed(0) : rounded.toStringAsFixed(1);
}
