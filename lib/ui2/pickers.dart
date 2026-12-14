import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'theme.dart';
import 'presentation.dart';

Future<TimeOfDay?> pickTime({
  required BuildContext context,
  required TimeOfDay initialTime,
  String? helpText,
  String? confirmText,
}) async {
  if (Theme.of(context).platform != TargetPlatform.iOS) {
    return showTimePicker(
      context: context,
      initialTime: initialTime,
      helpText: helpText,
      confirmText: confirmText,
      builder: confirmText == null ? null : (context, picker) {
        final theme = Theme.of(context);
        final compactActions = TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          minimumSize: const Size(48, 48),
        );
        return Theme(
          data: theme.copyWith(timePickerTheme: theme.timePickerTheme.copyWith(
            padding: const EdgeInsets.fromLTRB(12, 20, 12, 12),
            cancelButtonStyle: compactActions,
            confirmButtonStyle: compactActions,
          )),
          child: picker!,
        );
      },
    );
  }
  final initial = DateTime(2000, 1, 1, initialTime.hour, initialTime.minute);
  final use24 = MediaQuery.alwaysUse24HourFormatOf(context);
  // CupertinoDatePicker disables ambient text scaling inside its wheels.
  // Scale the actual type and its row together so the selection still fits.
  var wheelTime = initial;
  final time = await _pickerSheet(
    context,
    initial,
    helpText,
    (changed) => Builder(
      builder: (sheet) {
        final theme = CupertinoTheme.of(sheet);
        final numeral = theme.textTheme.dateTimePickerTextStyle;
        final scaler = MediaQuery.textScalerOf(sheet);
        final rowHeight = scaler.scale(32);
        return CupertinoTheme(
          data: theme.copyWith(
            textTheme: theme.textTheme.copyWith(
              dateTimePickerTextStyle: scalePlatformStyle(numeral, scaler).copyWith(
                fontWeight: FontWeight.w500,
                color: P.of(sheet).ink,
              ),
            ),
          ),
          child: CupertinoDatePicker(
            // Wheel controllers store pixel offsets. Re-anchor them on the
            // chosen minute when accessibility changes the row height.
            key: ValueKey(rowHeight),
            mode: CupertinoDatePickerMode.time,
            initialDateTime: wheelTime,
            use24hFormat: use24,
            itemExtent: rowHeight,
            onDateTimeChanged: (value) {
              wheelTime = value;
              changed(value);
            },
          ),
        );
      },
    ),
    confirmText: confirmText,
  );
  return time == null ? null : TimeOfDay.fromDateTime(time);
}

Future<DateTime?> pickDate({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  SelectableDayPredicate? selectableDayPredicate,
  String? helpText,
}) async {
  if (Theme.of(context).platform != TargetPlatform.iOS) {
    return showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      selectableDayPredicate: selectableDayPredicate,
      helpText: helpText,
    );
  }
  final initial = DateUtils.dateOnly(initialDate);
  final first = DateUtils.dateOnly(firstDate);
  final last = DateUtils.dateOnly(lastDate);
  if (selectableDayPredicate != null) {
    final days = <DateTime>[];
    for (
      var day = first;
      !day.isAfter(last);
      day = DateTime(day.year, day.month, day.day + 1)
    ) {
      if (selectableDayPredicate(day)) days.add(day);
    }
    if (days.isEmpty) return null;
    final index = days.indexOf(initial);
    final selected = index < 0 ? 0 : index;
    final format = MaterialLocalizations.of(context).formatFullDate;
    // A flexible-height row keeps the full spoken and visible date together.
    // Start at the current day even with years of earlier measurements.
    var chosenIndex = selected;
    const currentDay = ValueKey('current-day');
    return _pickerSheet(context, days[selected], helpText, (changed) {
      return StatefulBuilder(
        builder: (context, update) {
          Widget row(BuildContext rowContext, int i) => Semantics(
            selected: i == chosenIndex,
            child: CupertinoButton(
              onPressed: () {
                update(() => chosenIndex = i);
                changed(days[i]);
                // The check mark can wrap the selected date onto another line.
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!rowContext.mounted || chosenIndex != i) return;
                  Scrollable.ensureVisible(rowContext,
                      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
                  Scrollable.ensureVisible(rowContext,
                      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
                });
              },
              child: Row(
                children: [
                  Expanded(child: Text(format(days[i]))),
                  if (i == chosenIndex) const Icon(CupertinoIcons.check_mark),
                ],
              ),
            ),
          );
          return CustomScrollView(
            center: currentDay,
            slivers: [
              SliverList.builder(
                itemCount: selected,
                itemBuilder: (_, i) => Builder(builder: (rowContext) => row(rowContext, selected - i - 1)),
              ),
              SliverList.builder(
                key: currentDay,
                itemCount: days.length - selected,
                itemBuilder: (_, i) => Builder(builder: (rowContext) => row(rowContext, selected + i)),
              ),
            ],
          );
        },
      );
    }, expand: bigText(context));
  }
  return _pickerSheet(
    context,
    initial,
    helpText,
    (changed) => CupertinoDatePicker(
      mode: CupertinoDatePickerMode.date,
      initialDateTime: initial,
      minimumDate: first,
      maximumDate: last,
      minimumYear: first.year,
      maximumYear: last.year,
      onDateTimeChanged: changed,
    ),
  );
}

Future<DateTime?> _pickerSheet(
  BuildContext context,
  DateTime initial,
  String? title,
  Widget Function(ValueChanged<DateTime>) wheel, {
  bool expand = false,
  String? confirmText,
}) {
  var selected = initial;
  final l = AppLocalizations.of(context);
  final p = P.of(context);
  return showHealthSheet<DateTime>(
    context: context,
    showDragHandle: false,
    isScrollControlled: true,
    builder: (sheet) => CupertinoPopupSurface(
      child: ColoredBox(
        color: p.card,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    CupertinoButton(
                      onPressed: () => Navigator.pop(sheet),
                      child: Text(l?.actionCancel ?? 'Cancel'),
                    ),
                    CupertinoButton(
                      onPressed: () => Navigator.pop(sheet, selected),
                      child: Text(confirmText ?? l?.actionDone ?? 'Done'),
                    ),
                  ],
                ),
              ),
              if (title != null)
                Text(
                  title,
                  style: F.head.copyWith(color: p.ink),
                  textAlign: TextAlign.center,
                ),
              Flexible(
                child: SizedBox(
                  height: expand ? double.infinity : 216,
                  child: wheel((v) => selected = v),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
