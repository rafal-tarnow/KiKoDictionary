import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/network/api_error_handler.dart';
import '../../code_cards_routes.dart';
import '../../data/models/code_card.dart';
import '../../domain/action_result.dart';
import '../../domain/markdown_editing.dart';
import '../code_cards_ui.dart';
import '../controllers/deck_cards_controller.dart';
import '../controllers/decks_controller.dart';
import '../controllers/review_controller.dart';
import '../widgets/code_cards_status_views.dart';
import '../widgets/markdown_content.dart';
import '../widgets/markdown_cheat_sheet.dart';
import '../widgets/markdown_toolbar.dart';

/// Edytor karty na pełny ekran (`/code/:deckId/cards/new` i `/code/:deckId/cards/:cardId`).
///
/// Pełny ekran zamiast dialogu, bo na telefonie dialog z klawiaturą zostawia kilka linii
/// na kod. Pytanie i odpowiedź są w zakładkach, każda z trybem "Write" i "Preview",
/// a pasek formatowania siedzi nad klawiaturą.
class CardEditorView extends ConsumerWidget {
  final int deckId;

  /// `null` -> nowa karta.
  final int? cardId;

  const CardEditorView({super.key, required this.deckId, this.cardId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final codeLanguage = ref.watch(decksControllerProvider.select((s) => s.findById(deckId)?.codeLanguage));
    if (cardId == null) return _CardEditor(deckId: deckId, codeLanguage: codeLanguage);

    final provider = editedCardProvider((deckId: deckId, cardId: cardId!));
    final state = ref.watch(provider);
    final card = state.valueOrNull;
    if (card != null) {
      return _CardEditor(key: ValueKey(card.id), deckId: deckId, card: card, codeLanguage: codeLanguage);
    }

    // Edytor otwarty z linku: karta dopiero się pobiera
    final error = state.error;
    final isMissing = error is DioException && error.response?.statusCode == 404;
    return Scaffold(
      appBar: AppBar(
        leading: CloseButton(onPressed: () => CodeCardsRoutes.back(context, deckId: deckId)),
        title: const Text("Edit card"),
      ),
      body: state.isLoading
          ? const Center(child: CircularProgressIndicator())
          : EmptyState(
              icon: Icons.search_off,
              title: isMissing ? "Card not found." : "Could not load the card.",
              message: isMissing
                  ? "It may have been deleted or the link is no longer valid."
                  : ApiErrorHandler.getErrorMessage(error!),
              action: FilledButton(
                onPressed: () => CodeCardsRoutes.openDeck(context, deckId),
                child: const Text("BACK TO DECK"),
              ),
            ),
    );
  }
}

class _SaveIntent extends Intent {
  const _SaveIntent();
}

class _CardEditor extends ConsumerStatefulWidget {
  final int deckId;
  final CodeCard? card;
  final String? codeLanguage;

  const _CardEditor({super.key, required this.deckId, this.card, this.codeLanguage});

  @override
  ConsumerState<_CardEditor> createState() => _CardEditorState();
}

class _CardEditorState extends ConsumerState<_CardEditor> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  late final TextEditingController _question = TextEditingController(text: widget.card?.question);
  late final TextEditingController _answer = TextEditingController(text: widget.card?.answer);
  final _questionFocus = FocusNode();
  final _answerFocus = FocusNode();

  bool _preview = false;
  bool _isSaving = false;

  /// Po udanym zapisie strona się zamyka - bez pytania o niezapisane zmiany.
  bool _saved = false;

  bool get _isNew => widget.card == null;

  TextEditingController get _activeController => _tabs.index == 0 ? _question : _answer;
  FocusNode get _activeFocus => _tabs.index == 0 ? _questionFocus : _answerFocus;

  bool get _isDirty {
    if (_saved) return false;
    return _question.text != (widget.card?.question ?? '') || _answer.text != (widget.card?.answer ?? '');
  }

  /// Ostatnio wyrenderowany stan "niezapisane zmiany" (PopScope.canPop).
  bool _wasDirty = false;

  @override
  void initState() {
    super.initState();
    // Zmiany z klawiatury i z paska narzędzi - przebudowa tylko, gdy zmienia się "dirty"
    _question.addListener(_onTextChanged);
    _answer.addListener(_onTextChanged);
    _tabs.addListener(() {
      if (_tabs.indexIsChanging) return;
      setState(() {});
      if (!_preview) _activeFocus.requestFocus();
    });
  }

  void _onTextChanged() {
    if (_isDirty != _wasDirty) setState(() {});
  }

  @override
  void dispose() {
    _tabs.dispose();
    _question.dispose();
    _answer.dispose();
    _questionFocus.dispose();
    _answerFocus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving) return;
    final question = _question.text;
    final answer = _answer.text;
    if (question.trim().isEmpty || answer.trim().isEmpty) {
      _tabs.animateTo(question.trim().isEmpty ? 0 : 1);
      CodeCardsUi.showInfo(context, question.trim().isEmpty ? "Please enter a question." : "Please enter an answer.");
      return;
    }

    setState(() => _isSaving = true);
    final controller = ref.read(deckCardsControllerProvider(widget.deckId).notifier);
    final draft = CardDraft(question: question, answer: answer);
    final ActionResult result =
        _isNew ? await controller.createCard(draft) : await controller.updateCard(widget.card!.id, draft);
    if (!mounted) return;

    setState(() => _isSaving = false);
    if (result.isSuccess) {
      // Edytor otwarty w trakcie nauki: sesja pod spodem ma pokazać poprawioną treść
      final review = reviewControllerProvider(widget.deckId);
      if (!_isNew && ref.exists(review)) ref.read(review.notifier).applyEdit(widget.card!.id, draft);
      _saved = true;
      CodeCardsRoutes.back(context, deckId: widget.deckId);
    } else {
      // Treść zostaje w edytorze - nic nie ginie przy błędzie sieci
      CodeCardsUi.showFailure(context, result);
    }
  }

  Future<void> _confirmDiscard() async {
    final discard = await showCodeCardsConfirmDialog(
      context,
      title: "Discard changes?",
      message: "Your unsaved changes to this card will be lost.",
      confirmLabel: "DISCARD",
    );
    if (discard && mounted) {
      _saved = true; // pozwala zamknąć stronę bez ponownego pytania
      CodeCardsRoutes.back(context, deckId: widget.deckId);
    }
  }

  /// Ściągawka Markdown; wybrany przykład trafia do aktywnego pola w miejscu kursora.
  Future<void> _openCheatSheet() async {
    final controller = _activeController;
    final focus = _activeFocus;
    final edit = await showMarkdownCheatSheet(context, deckLanguage: widget.codeLanguage);
    if (edit == null || !mounted) return;
    controller.value = edit(controller.value);
    if (_preview) setState(() => _preview = false);
    focus.requestFocus();
  }

  void _togglePreview() {
    setState(() => _preview = !_preview);
    if (!_preview) _activeFocus.requestFocus();
  }

  /// Tab / Shift+Tab w polu tekstowym wcinają kod zamiast przenosić fokus.
  KeyEventResult _handleKey(TextEditingController controller, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    if (event.logicalKey != LogicalKeyboardKey.tab) return KeyEventResult.ignored;
    final outdent = HardwareKeyboard.instance.isShiftPressed;
    controller.value = outdent ? MarkdownEditing.outdent(controller.value) : MarkdownEditing.indent(controller.value);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    _wasDirty = _isDirty;
    return PopScope(
      canPop: !_isDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: Shortcuts(
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.keyS, control: true): _SaveIntent(),
          SingleActivator(LogicalKeyboardKey.keyS, meta: true): _SaveIntent(),
          SingleActivator(LogicalKeyboardKey.enter, control: true): _SaveIntent(),
        },
        child: Actions(
          actions: {_SaveIntent: CallbackAction<_SaveIntent>(onInvoke: (_) => _save())},
          child: Scaffold(
            backgroundColor: Colors.white,
            appBar: AppBar(
              backgroundColor: Colors.white,
              surfaceTintColor: Colors.white,
              leading: CloseButton(
                onPressed: () => _isDirty ? _confirmDiscard() : CodeCardsRoutes.back(context, deckId: widget.deckId),
              ),
              titleSpacing: 0,
              title: Text(_isNew ? "New card" : "Edit card"),
              actions: [
                IconButton(
                  tooltip: "Markdown help",
                  onPressed: _openCheatSheet,
                  icon: const Icon(Icons.help_outline),
                ),
                IconButton(
                  tooltip: _preview ? "Edit" : "Preview",
                  onPressed: _togglePreview,
                  icon: Icon(_preview ? Icons.edit_outlined : Icons.visibility_outlined),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilledButton(
                    onPressed: _isSaving ? null : _save,
                    child: _isSaving
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text("SAVE"),
                  ),
                ),
              ],
              bottom: TabBar(
                controller: _tabs,
                labelStyle: const TextStyle(fontWeight: FontWeight.bold),
                tabs: const [
                  Tab(icon: Icon(Icons.quiz_outlined, size: 20), text: "Question", iconMargin: EdgeInsets.zero),
                  Tab(icon: Icon(Icons.lightbulb_outline, size: 20), text: "Answer", iconMargin: EdgeInsets.zero),
                ],
              ),
            ),
            body: Column(
              children: [
                Expanded(
                  child: TabBarView(
                    controller: _tabs,
                    children: [
                      _buildPane(
                        controller: _question,
                        focusNode: _questionFocus,
                        hint: "What do you want to remember?\n\ne.g. How do you reverse a list in Python?\n\nTap ? above for Markdown help.",
                        autofocus: _isNew,
                      ),
                      _buildPane(
                        controller: _answer,
                        focusNode: _answerFocus,
                        hint: "The answer - plain text, Markdown and code blocks:\n\n```python\nitems[::-1]\n```\n\nTap ? above for Markdown help.",
                      ),
                    ],
                  ),
                ),
                if (!_preview) MarkdownToolbar(controller: _activeController, codeLanguage: widget.codeLanguage),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPane({
    required TextEditingController controller,
    required FocusNode focusNode,
    required String hint,
    bool autofocus = false,
  }) {
    if (_preview) {
      return ListenableBuilder(
        listenable: controller,
        builder: (context, _) => controller.text.trim().isEmpty
            ? const EmptyState(
                icon: Icons.visibility_off_outlined,
                title: "Nothing to preview yet.",
                message: "Switch back to editing and write something.",
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: MarkdownContent(data: controller.text, fontSize: 16),
              ),
      );
    }

    return Focus(
      onKeyEvent: (_, event) => _handleKey(controller, event),
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        autofocus: autofocus,
        expands: true,
        maxLines: null,
        keyboardType: TextInputType.multiline,
        textAlignVertical: TextAlignVertical.top,
        // Kod: bez autokorekty i podpowiedzi klawiatury (psują nazwy zmiennych)
        autocorrect: false,
        enableSuggestions: false,
        smartDashesType: SmartDashesType.disabled,
        smartQuotesType: SmartQuotesType.disabled,
        style: codeTextStyle.copyWith(fontSize: 14, color: Colors.black87),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: codeTextStyle.copyWith(fontSize: 14, color: Colors.grey.shade500),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.all(16),
        ),
      ),
    );
  }
}
