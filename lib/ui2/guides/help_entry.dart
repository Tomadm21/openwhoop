import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../state/app_state.dart';
import '../ui2.dart';
import 'guide_catalogue.dart';
import 'help_screen.dart';

export 'guide_catalogue.dart' show GuideTopic;

/// The last item in a tab's scroll content, so Help never covers a card.
class HelpEntry extends StatelessWidget {
  final GuideTopic topic;
  const HelpEntry({super.key, required this.topic});

  @override
  Widget build(BuildContext context) {
    final label = (AppLocalizations.of(context) ??
            lookupAppLocalizations(const Locale('en')))
        .helpLookingForSomething;
    return Padding(
      padding: const EdgeInsets.only(top: S.x4),
      child: LinkRow(
        label,
        icon: CupertinoIcons.question,
        color: C.blue,
        onTap: () {
          final band = bandGenerationOf(context.read<AppState>().paired);
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => HelpScreen(topic: topic, band: band),
            ),
          );
        },
      ),
    );
  }
}
