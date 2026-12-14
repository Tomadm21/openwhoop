import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../coach/coach_config.dart';
import '../ui2.dart';
import 'coach.dart' show CoachScreen;
import 'home_screen.dart' show go;
import 'journal_compose.dart' show OsTextField;

/// Only the localized metric name and optional range enter the draft.
/// No screen values, notes, identifiers or database queries are attached.
Future<void> openMetricCoach(BuildContext context, String topic) async {
  final config = context.read<CoachConfig>();
  if (config.keyUnreadable || !config.configured) {
    // Let the coach handle a locked keychain or a changed configuration.
    go(context, const CoachScreen());
    return;
  }
  final target = (config.apiBase, config.model, config.usesApple);
  final de = Localizations.localeOf(context).languageCode == 'de';
  final draft = de
      ? 'Wie kann ich „$topic“ einordnen? Welche Muster sind erkennbar und wo fehlen Daten?'
      : 'How should I interpret “$topic”? What patterns stand out and where is data missing?';
  final result = await showHealthSheet<({String? question})>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _QuestionSheet(
      draft: draft,
      deviceOnly: target.$3,
      host: Uri.tryParse(target.$1)?.host ?? '',
    ),
  );
  if (!context.mounted || result == null) return;
  final question = result.question;
  if (question == null) {
    go(context, const CoachScreen());
    return;
  }
  // initialMessage sends on mount. Only the explicit Send action may take
  // this branch, and only for the target presented alongside the draft.
  final current = context.read<CoachConfig>();
  if (!current.configured ||
      current.keyUnreadable ||
      target != (current.apiBase, current.model, current.usesApple)) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          de
              ? 'Coach-Einstellungen geändert. Die Frage wurde nicht gesendet.'
              : 'Coach settings changed. Your question was not sent.',
        ),
      ),
    );
    return;
  }
  go(context, CoachScreen(initialMessage: question, startNewSession: true));
}

class _QuestionSheet extends StatefulWidget {
  const _QuestionSheet({
    required this.draft,
    required this.deviceOnly,
    required this.host,
  });

  final String draft, host;
  final bool deviceOnly;

  @override
  State<_QuestionSheet> createState() => _QuestionSheetState();
}

class _QuestionSheetState extends State<_QuestionSheet> {
  late final _draft = TextEditingController(text: widget.draft);

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final de = Localizations.localeOf(context).languageCode == 'de';
    final p = P.of(context);
    final destination = widget.host.isEmpty
        ? (de ? 'dein Modell' : 'your model')
        : widget.host;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(S.x4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OsTextField(
                controller: _draft,
                label: de
                    ? 'Deine Frage an den Coach'
                    : 'Your question for the coach',
                lines: 6,
                keyboard: TextInputType.multiline,
              ),
              const SizedBox(height: S.x3),
              Text(
                widget.deviceOnly
                    ? (de
                          ? 'Die Antwort entsteht auf diesem Gerät.'
                          : 'The answer is generated on this device.')
                    : (de
                          ? 'Erst beim Senden erhält $destination deine Frage. Der Coach kann dafür auch Gesundheitsdaten an das Modell übermitteln.'
                          : 'Only when you send will $destination receive your question. The coach may also share health data with the model to answer it.'),
                style: F.cap.copyWith(color: p.ink2),
              ),
              const SizedBox(height: S.x4),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _draft,
                builder: (context, value, _) {
                  final question = value.text.trim();
                  return BigButton(
                    de ? 'Frage senden' : 'Send question',
                    onTap: question.isEmpty
                        ? null
                        : () => Navigator.pop(context, (question: question)),
                  );
                },
              ),
              const SizedBox(height: S.x2),
              TextButton(
                onPressed: () => Navigator.pop(context, (question: null)),
                child: Text(
                  de ? 'Chat ohne Senden öffnen' : 'Open chat without sending',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
