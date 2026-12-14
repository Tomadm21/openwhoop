import '../../l10n/app_localizations.dart';
import 'muscle_soreness.dart';
import 'soreness_sheet.dart' show areaName;

/// Only name a primary muscle if the existing catalogue credited it directly.
String? primaryLiftLabel(String key, AppLocalizations? strings) {
  final direct = muscleSetCredits(key).entries.where((e) => e.value == 1);
  if (direct.isEmpty) return null;
  return direct.map((e) => areaName(e.key, strings)).join(' · ');
}
