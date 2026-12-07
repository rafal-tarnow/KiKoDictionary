import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_flutter_client/features/code_cards/data/models/code_card.dart';
import 'package:maia_flutter_client/features/code_cards/data/models/review.dart';
import 'package:maia_flutter_client/features/code_cards/domain/markdown_editing.dart';
import 'package:maia_flutter_client/features/code_cards/domain/review_intervals.dart';

TextEditingValue value(String text, int start, [int? end]) =>
    TextEditingValue(text: text, selection: TextSelection(baseOffset: start, extentOffset: end ?? start));

void main() {
  group('formatReviewInterval', () {
    test('short labels for rating buttons', () {
      expect(formatReviewInterval(const Duration(minutes: 10)), '10m');
      expect(formatReviewInterval(const Duration(seconds: 20)), '1m');
      expect(formatReviewInterval(const Duration(hours: 12)), '12h');
      expect(formatReviewInterval(const Duration(days: 1)), '1d');
      expect(formatReviewInterval(const Duration(days: 15)), '15d');
      expect(formatReviewInterval(const Duration(days: 75)), '3mo');
      expect(formatReviewInterval(const Duration(days: 365)), '1y');
      expect(formatReviewInterval(const Duration(days: 550)), '1.5y');
    });

    test('describeDue', () {
      final now = DateTime.utc(2026, 12, 7, 12);
      expect(describeDue(null, now: now), 'New');
      expect(describeDue(now.subtract(const Duration(minutes: 1)), now: now), 'Due');
      expect(describeDue(now.add(const Duration(days: 6)), now: now), 'in 6d');
    });
  });

  group('MarkdownEditing', () {
    test('wrap surrounds selection or inserts a selected placeholder', () {
      final wrapped = MarkdownEditing.wrap(value('use map here', 4, 7), '`', '`');
      expect(wrapped.text, 'use `map` here');
      expect(wrapped.selection.textInside(wrapped.text), 'map');

      final empty = MarkdownEditing.wrap(value('', 0), '**', '**');
      expect(empty.text, '**text**');
      expect(empty.selection.textInside(empty.text), 'text');
    });

    test('codeBlock goes on its own lines with the deck language and cursor inside', () {
      final result = MarkdownEditing.codeBlock(value('Example:', 8), language: 'python');

      expect(result.text, 'Example:\n```python\n\n```\n');
      expect(result.selection.baseOffset, 'Example:\n```python\n'.length);
    });

    test('codeBlock wraps the selected code', () {
      final result = MarkdownEditing.codeBlock(value('x = 1', 0, 5));

      expect(result.text, '```\nx = 1\n```\n');
      expect(result.selection.textInside(result.text), 'x = 1');
    });

    test('indent inserts four spaces at cursor or indents selected lines', () {
      final atCursor = MarkdownEditing.indent(value('if x:\n', 6));
      expect(atCursor.text, 'if x:\n    ');
      expect(atCursor.selection.baseOffset, 10);

      final lines = MarkdownEditing.indent(value('a\nb\nc', 0, 3));
      expect(lines.text, '    a\n    b\nc');
    });

    test('outdent removes up to four leading spaces', () {
      final result = MarkdownEditing.outdent(value('      a\n  b', 0, 11));
      expect(result.text, '  a\nb');
      expect(MarkdownEditing.outdent(value('abc', 1)).text, 'abc');
    });

    test('toggleLinePrefix adds and removes, keeping the cursor after the prefix', () {
      final heading = MarkdownEditing.toggleLinePrefix(value('', 0), '## ');
      expect(heading.text, '## ');
      expect(heading.selection.isCollapsed, isTrue);
      expect(heading.selection.baseOffset, 3);

      final list = MarkdownEditing.toggleLinePrefix(value('a\nb', 0, 3), '- ');
      expect(list.text, '- a\n- b');
      expect(MarkdownEditing.toggleLinePrefix(list, '- ').text, 'a\nb');
    });

    test('numberedList numbers selected lines', () {
      expect(MarkdownEditing.numberedList(value('a\nb', 0, 3)).text, '1. a\n2. b');
    });

    test('insert puts a snippet at the cursor and selects its placeholder', () {
      final inline = MarkdownEditing.insert(value('Use  here', 4), '**bold text**', select: 'bold text');
      expect(inline.text, 'Use **bold text** here');
      expect(inline.selection.textInside(inline.text), 'bold text');

      final block = MarkdownEditing.insert(value('Intro', 5), '- first\n- second', select: 'first', block: true);
      expect(block.text, 'Intro\n- first\n- second\n');
      expect(block.selection.textInside(block.text), 'first');
    });

    test('works on a field without a valid selection (appends at the end)', () {
      const unfocused = TextEditingValue(text: 'abc');
      expect(MarkdownEditing.wrap(unfocused, '`', '`', placeholder: 'x').text, 'abc`x`');
    });
  });

  group('models', () {
    test('CodeCard.fromJson parses review state', () {
      final card = CodeCard.fromJson({
        'id': 1,
        'deck_id': 2,
        'question': 'Q',
        'answer': 'A',
        'position': 1000,
        'due_at': '2026-12-08T12:00:00Z',
        'interval_days': 1,
        'ease_factor': 2.5,
        'repetitions': 1,
        'lapses': 0,
        'last_reviewed_at': '2026-12-07T12:00:00Z',
        'created_at': '2026-12-01T12:00:00Z',
        'updated_at': '2026-12-01T12:00:00Z',
        'is_new': false,
      });

      expect(card.isNew, isFalse);
      expect(card.isDue(DateTime.utc(2026, 12, 8, 11)), isFalse);
      expect(card.isDue(DateTime.utc(2026, 12, 8, 12)), isTrue);
    });

    test('IntervalPreview.fromJson converts seconds', () {
      final preview = IntervalPreview.fromJson({'again': 600, 'hard': 43200, 'good': 86400, 'easy': 345600});

      expect(preview[ReviewRating.again], const Duration(minutes: 10));
      expect(preview[ReviewRating.easy], const Duration(days: 4));
    });
  });
}
