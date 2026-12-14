import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import 'food_portions.dart';

export 'food_portions.dart';

/// Vision can also recognize incidental objects. Only present food categories
/// we can name in both languages. OCR strings are separate user choices.
const _names = {
  'apple': 'Apfel',
  'banana': 'Banane',
  'bread': 'Brot',
  'butter': 'Butter',
  'cake': 'Kuchen',
  'carrot': 'Karotte',
  'cheese': 'Käse',
  'chicken': 'Hähnchen',
  'chocolate': 'Schokolade',
  'coffee': 'Kaffee',
  'cookie': 'Keks',
  'egg': 'Ei',
  'fish': 'Fisch',
  'fruit': 'Obst',
  'grape': 'Traube',
  'hamburger': 'Hamburger',
  'ice cream': 'Eis',
  'lemon': 'Zitrone',
  'meat': 'Fleisch',
  'milk': 'Milch',
  'noodle': 'Nudeln',
  'orange': 'Orange',
  'pasta': 'Pasta',
  'pizza': 'Pizza',
  'potato': 'Kartoffel',
  'rice': 'Reis',
  'salad': 'Salat',
  'sandwich': 'Sandwich',
  'soup': 'Suppe',
  'strawberry': 'Erdbeere',
  'sushi': 'Sushi',
  'tea': 'Tee',
  'tomato': 'Tomate',
  'vegetable': 'Gemüse',
  'water': 'Wasser',
  'yogurt': 'Joghurt',
};

List<String> foodSuggestions(Map<Object?, Object?> data, {required bool de}) {
  final out = <String>{};
  final labels = data['labels'], lines = data['text'];
  if (labels is List) {
    for (final label in labels.whereType<String>()) {
      final key = label.toLowerCase().replaceAll('_', ' ').trim();
      if (_names.containsKey(key)) {
        out.add(
          de ? _names[key]! : '${key[0].toUpperCase()}${key.substring(1)}',
        );
      }
    }
  }
  if (lines is List) {
    for (final line in lines.whereType<String>()) {
      final s = line.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (s.length < 2 ||
          s.length > 60 ||
          !RegExp(r'[a-zA-ZäöüÄÖÜß]').hasMatch(s)) {
        continue;
      }
      final amount = parseFoodLabelAmount(s);
      if (amount != null) {
        if (amount.name case final name?) out.add(name);
        continue;
      }
      if (!RegExp(r'^\p{L}', unicode: true).hasMatch(s) ||
          RegExp(
            r'\d\s*(?:kcal|kj|g|kg|ml|l|mg)\b',
            caseSensitive: false,
          ).hasMatch(s)) {
        continue;
      }
      out.add(s);
    }
  }
  return out.take(10).toList();
}

typedef FoodCaptureDraft = ({
  String name,
  List<FoodLabelAmount> references,
  Uint8List? preview,
});

Future<FoodCaptureDraft?> chooseFoodName(BuildContext c) async {
  final de = Localizations.localeOf(c).languageCode == 'de';
  const channel = MethodChannel('openstrap/food_capture');
  String? failure;
  List<String> options = [];
  List<FoodLabelAmount> references = [];
  Uint8List? preview;
  try {
    final raw = await channel.invokeMapMethod<Object?, Object?>('suggestNames');
    if (raw == null) return null;
    if (raw['preview'] case final Uint8List bytes when bytes.isNotEmpty) {
      preview = bytes;
    }
    options = foodSuggestions(raw, de: de);
    final lines = raw['amountText'] ?? raw['text'];
    if (lines is List) {
      references = foodLabelAmounts(lines.whereType<String>());
      options = {
        for (final reference in references) ?reference.name,
        ...options,
      }.take(10).toList();
    }
  } on PlatformException catch (e) {
    if (e.code == 'denied') {
      failure = de
          ? 'Kamerazugriff ist deaktiviert. Du kannst ihn in den Einstellungen erlauben.'
          : 'Camera access is off. You can enable it in Settings.';
    } else {
      failure = de
          ? 'Kamera oder Bilderkennung ist nicht verfügbar.'
          : 'Camera or recognition unavailable.';
    }
  } on MissingPluginException {
    failure = de ? 'Kamera ist nicht verfügbar.' : 'Camera unavailable.';
  }
  if (!c.mounted || ModalRoute.isCurrentOf(c) != true) return null;
  final hint = references.isNotEmpty
      ? (de
            ? 'Wähle einen Namen. Prüfe danach, welche Etikettangabe passt und wie viel du gegessen hast.'
            : 'Choose a name. Then check which label amount applies and how much you ate.')
      : preview != null
      ? (de
            ? 'Wähle einen Namen oder gib ihn ein. Danach kannst du Stücke im Foto zählen oder Flächen vergleichen.'
            : 'Choose or enter a name. Then count pieces in the photo or compare areas.')
      : options.isEmpty
      ? (de
            ? 'Kein Name erkannt. Fotografiere das ganze Etikett bei gutem Licht oder gib den Namen selbst ein.'
            : 'No name detected. Photograph the whole label in good light or enter the name yourself.')
      : (de
            ? 'Wähle den Namen. Das Foto misst keine verzehrte Menge und liefert keine Nährwerte.'
            : 'Choose the name. The photo cannot measure what you ate or supply nutrients.');
  final choice = await showCupertinoModalPopup<String>(
    context: c,
    semanticsDismissible: true,
    builder: (s) => CupertinoActionSheet(
      title: Text(de ? 'Lebensmittel erkennen' : 'Identify food'),
      message: Text(failure ?? hint),
      actions: [
        for (final option in options)
          CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(s, option),
            child: Text(option),
          ),
        if (references.isNotEmpty || preview != null)
          CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(s, ''),
            child: Text(de ? 'Namen selbst eingeben' : 'Enter a name'),
          ),
      ],
      cancelButton: CupertinoActionSheetAction(
        onPressed: () => Navigator.pop(s),
        child: Text(CupertinoLocalizations.of(s).cancelButtonLabel),
      ),
    ),
  );
  if (choice == null || !c.mounted || ModalRoute.isCurrentOf(c) != true) {
    return null;
  }
  var name = choice;
  if (name.isEmpty) {
    var typed = '';
    final input = await showCupertinoDialog<String>(
      context: c,
      builder: (s) => CupertinoAlertDialog(
        title: Text(de ? 'Lebensmittel' : 'Food'),
        content: CupertinoTextField(
          autofocus: true,
          placeholder: de ? 'Name des Lebensmittels' : 'Food name',
          onChanged: (v) => typed = v.trim(),
          onSubmitted: (v) => Navigator.pop(s, v.trim()),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(s),
            child: Text(CupertinoLocalizations.of(s).cancelButtonLabel),
          ),
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(s, typed),
            child: Text(de ? 'Weiter' : 'Continue'),
          ),
        ],
      ),
    );
    if (input == null || input.isEmpty) return null;
    name = input;
  }
  return (
    name: name,
    preview: preview,
    references: [
      for (final item in references)
        if (item.name == null || item.name!.toLowerCase() == name.toLowerCase())
          item,
    ],
  );
}

Future<bool> confirmFoodPortions(
  BuildContext context,
  String meal,
  List<String> lines,
) async {
  final de = Localizations.localeOf(context).languageCode == 'de';
  return await showCupertinoModalPopup<bool>(
        context: context,
        semanticsDismissible: true,
        builder: (c) => CupertinoActionSheet(
          title: Text(meal),
          message: Text(
            [
              ...lines,
              de
                  ? 'Prüfe die verzehrten Mengen. Nährwerte stammen nur aus eindeutig passenden eigenen Lebensmitteln oder Rezepten.'
                  : 'Check the amounts eaten. Nutrients come only from unique matches in your foods or recipes.',
            ].join('\n\n'),
          ),
          actions: [
            CupertinoActionSheetAction(
              key: const ValueKey('confirm-portions'),
              onPressed: () => Navigator.pop(c, true),
              child: Text(de ? 'Ins Tagebuch eintragen' : 'Add to diary'),
            ),
          ],
          cancelButton: CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(c, false),
            child: Text(de ? 'Eingabe bearbeiten' : 'Edit text'),
          ),
        ),
      ) ==
      true;
}
