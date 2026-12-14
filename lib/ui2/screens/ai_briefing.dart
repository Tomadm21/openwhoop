import 'coach_text.dart';
// THE DATA BOUNDARY — the daily briefing, and exactly what left the device to
// produce it.
//
// Briefing.inputs is the saved snapshot behind the prompt’s data section.
// The receipt uses the prompt formatter for its expandable original text.
//
// For an app whose whole argument is that the data stays on the phone, this is
// not a nicety. It is the thing that makes choosing a cloud key a decision
// rather than a leap, and it is why the local presets come first in setup.

import '../../l10n/display_text.dart';
import '../../l10n/presentation_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../ai/briefing.dart';
import '../../ai/briefing_engine.dart';
import '../../coach/coach_config.dart';
import '../../state/app_state.dart';
import '../../data/day_label.dart';
import '../../coach/coach_engine.dart' show CoachException;
import '../../l10n/app_localizations.dart';
import '../ui2.dart';
import 'coach.dart' show CoachSetup, kCoachAccent;
import 'home_screen.dart' show go, repoOf;

class AiBriefingScreen extends StatefulWidget {
  final BriefingPeriod period;
  const AiBriefingScreen({super.key, required this.period});

  @override
  State<AiBriefingScreen> createState() => _AiBriefingScreenState();
}

class _AiBriefingScreenState extends State<AiBriefingScreen> {
  Briefing? _b;
  // The moment this screen is about: null (now) for the morning briefing,
  // last night for an evening sweep opened before the evening window.
  DateTime? _at;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _at = _sweepAt();
    final at = _at;
    _b = BriefingStore.read(widget.period,
        day: at == null ? null : todayLabel(at));
    if (widget.period == BriefingPeriod.evening) _resolveSlot();
  }

  // Refine with the user's real (possibly pre-17:00) slot once it is known.
  Future<void> _resolveSlot() async {
    final at = await _sweepAtResolved();
    if (!mounted || at == null) return;
    setState(() {
      _at = at;
      _b = BriefingStore.read(widget.period, day: todayLabel(at));
    });
  }

  Future<DateTime?> _sweepAtResolved() async {
    if (widget.period != BriefingPeriod.evening) return null;
    int? slot;
    try {
      slot = await context.read<AppState>().eveningSlotMin();
    } catch (_) {}
    return eveningSweepMoment(DateTime.now(),
        todayCached: BriefingStore.read(BriefingPeriod.evening) != null,
        eveningMin: slot ?? 17 * 60);
  }

  // Re-resolved on every generate, so a screen left open past the evening
  // slot does not write yesterday's sweep over today's.
  DateTime? _sweepAt() => widget.period == BriefingPeriod.evening
      ? eveningSweepMoment(DateTime.now(),
          todayCached: BriefingStore.read(BriefingPeriod.evening) != null)
      : null;

  Future<void> _generate() async {
    _at = await _sweepAtResolved();
    if (!mounted) return;
    final repo = repoOf(context);
    if (repo == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final b = await BriefingEngine(
        config: context.read<CoachConfig>(),
        repo: repo,
      ).generate(widget.period, now: _at, wallNow: DateTime.now());
      if (mounted) setState(() => _b = b);
    } catch (e) {
      if (mounted) {
        final l = AppLocalizations.of(context);
        setState(
          () => _error = e is CoachException
              ? e.message
              : (l?.aiBriefingFailedGeneric('$e') ?? 'It failed: $e'),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    final cfg = c.watch<CoachConfig>();
    final b = _b;
    return appleSubPage(
      c,
      uiText(c, widget.period.title),
      [
                  const SizedBox(height: S.x2),
                  if (!cfg.configured)
                    StatusCard(
                      l?.aiBriefingNoModelTitle ?? 'No model is set up',
                      l?.aiBriefingNoModelBody ??
                          'A briefing is written by a model you choose. Until you '
                              'pick one there is nothing to generate and nothing '
                              'has been sent anywhere.',
                      fix: l?.aiBriefingChooseModel ?? 'Choose a model',
                      icon: LucideIcons.sparkles,
                      onFix: () => go(c, const CoachSetup()),
                    )
                  else if (b == null)
                    StatusCard(
                      l?.aiBriefingNothingTitle ?? 'Nothing written for today',
                      l?.aiBriefingNothingBody ??
                          'Briefings are generated on a schedule, or on demand '
                              'here.',
                      fix: _busy
                          ? (l?.aiBriefingWriting ?? 'Writing…')
                          : (l?.aiBriefingWriteNow ?? 'Write one now'),
                      icon: LucideIcons.sun,
                      onFix: _busy ? null : _generate,
                    )
                  else
                    Surface(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            b.oneLiner == 'Nothing stood out tonight.'
                                ? uiText(c, b.oneLiner)
                                : b.oneLiner,
                            style: F.body.copyWith(color: p.ink, height: 1.5),
                          ),
                          if (b.breakdownMd.isNotEmpty) ...[
                            const SizedBox(height: S.x3),
                            Text(
                              b.breakdownMd,
                              style: F.cap.copyWith(color: p.ink2, height: 1.6),
                            ),
                          ],
                        ],
                      ),
                    ),
                  if (_error != null) ...[
                    const SizedBox(height: S.x3),
                    StatusCard(
                      l?.aiBriefingFailedTitle ?? 'That did not go through',
                      coachPresentationText(l, _error!),
                      icon: LucideIcons.triangleAlert,
                    ),
                  ],
                  if (b != null)
                    SentPayload(
                      inputs: b.inputs,
                      endpoint: b.endpoint,
                      model: b.model,
                      asked: b.calledModel,
                    ),
                  if (cfg.configured && b != null) ...[
                    const SizedBox(height: S.x3),
                    BigButton(
                      _busy
                          ? (l?.aiBriefingWriting ?? 'Writing…')
                          : (l?.aiBriefingWriteAgain ?? 'Write it again'),
                      icon: LucideIcons.refreshCw,
                      color: kCoachAccent,
                      soft: true,
                      onTap: _busy ? null : _generate,
                    ),
                  ],
      ],
      sub: b == null ? '' : (l?.aiBriefingForDay(b.day) ?? 'FOR ${b.day}'),
    );
  }
}

/// What was sent, in full. Not a summary of it — the same map, every key.
///
/// A screen that showed "12 metrics" would be worse than nothing: it asks to be
/// trusted about the exact question it exists to answer.
class SentPayload extends StatelessWidget {
  final Map<String, dynamic> inputs;

  /// The endpoint and model recorded on the briefing ([Briefing.endpoint]).
  /// A null endpoint is a note saved before it was recorded: the banner then
  /// says it cannot tell, rather than reading today's settings, which may be
  /// a different provider (or Apple's on-device model) than the one it went to.
  final String? endpoint;
  final String? model;

  /// Whether a model was called at all — [Briefing.calledModel]. False for a
  /// nightly sweep that found nothing: there was no request, so the banner may
  /// not describe one.
  final bool asked;

  const SentPayload({
    super.key,
    required this.inputs,
    required this.endpoint,
    this.model,
    this.asked = true,
  });

  /// True when the endpoint is on this machine, in which case nothing left it.
  static bool isLocal(String base) {
    // Apple's on-device model: the request never leaves the phone.
    if (base == kAppleOnDeviceBase) return true;
    final h = Uri.tryParse(base)?.host.toLowerCase() ?? '';
    return h == 'localhost' || h == '127.0.0.1' || h == '::1';
  }

  static String _label(AppLocalizations? l, String key) {
    switch (key) {
      case 'rmssd_ms':
      case 'hrv_rmssd':
        return '${l?.healthRowHrv ?? 'HRV'} (RMSSD)';
      case 'skin_temp_z':
        return l?.coachSkinTempZ ?? 'Skin temperature (standard deviations)';
      case 'resting_hr':
        return l?.healthRowRestingHr ?? 'Resting heart rate';
      case 'sleep_min':
        return l?.sleepDetailTotalSleep ?? 'Total sleep';
      case 'sleep':
        return l?.healthRowSleep ?? 'Sleep';
      case 'bedtime':
        return l?.supplementBedtimee3cb8b ?? 'Bedtime';
      case 'wake_time':
        return l?.napsWokeUpHelp ?? 'Woke up at';
      case 'sleep_efficiency_pct':
        return l?.weekEfficiency ?? 'Sleep efficiency';
      case 'sleep_debt_min':
        return l?.wellnessSleepDebt ?? 'Sleep debt';
      case 'deep_min':
        return l?.sleepDetailStageDeep ?? 'Deep sleep';
      case 'rem_min':
        return l?.sleepDetailStageRem ?? 'REM';
      case 'awake_min':
        return l?.sleepDetailStageAwake ?? 'Awake';
      case 'readiness':
        return l?.homeRingRecovery ?? 'Recovery';
    }
    final s = key.replaceAll('_', ' ');
    return s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
  }

  static String _value(AppLocalizations? l, String key, dynamic value) {
    if (value is! num) return value is List ? value.join(', ') : '$value';
    // Substitute the decimal mark without rounding the saved measurement.
    final symbols = NumberFormat.decimalPattern(l?.localeName ?? 'en').symbols;
    final n = value.toString()
        .replaceFirst('.', symbols.DECIMAL_SEP)
        .replaceFirst(RegExp(r'^-'), '−');
    return switch (key) {
      'readiness' => '$n/100',
      'resting_hr' => '$n bpm',
      'rmssd_ms' || 'hrv_rmssd' => '$n ms',
      'sleep_efficiency_pct' => '$n %',
      'sleep_min' || 'sleep_debt_min' || 'deep_min' || 'rem_min' || 'awake_min' =>
          l?.supplementMinutesValue(n) ?? '$n min',
      _ => n,
    };
  }

  static String _withheldText(AppLocalizations? l, String entry) {
    final split = entry.indexOf(' (');
    if (split < 0 || !entry.endsWith(')')) {
      return '${_label(l, entry)} — ${l?.homeGapNoReason ?? 'No reason recorded.'}';
    }
    final label = _label(l, entry.substring(0, split));
    final reason = entry.substring(split + 2, entry.length - 1);
    if (reason.trim().isEmpty) {
      return '$label — ${l?.homeGapNoReason ?? 'No reason recorded.'}';
    }
    final translated = switch (reason) {
      'no scored night' => l?.supplementThereIsNoScoredNight5d353d ??
          'There is no scored night to read this from.',
      'last night not in yet' => l?.aiBriefingNightPending ??
          'Last night’s results are not available yet.',
      _ => presentationText(l, reason),
    };
    // Untranslated free text remains available in the original data.
    if (translated.isEmpty ||
        (l != null && l.localeName != 'en' && translated == reason)) {
      return '$label — ${l?.aiBriefingReasonInOriginal ?? 'The reason is in the original data below.'}';
    }
    return '$label — $translated';
  }

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    final base = endpoint;
    final host = base == null
        ? ''
        : base == kAppleOnDeviceBase
            ? kAppleOnDeviceModel
            : (Uri.tryParse(base)?.host ?? '');
    final unknown = host.trim().isEmpty;
    final local = base != null && isLocal(base);
    final modelName = model?.trim() ?? '';
    final keys = briefingMeasuredKeys(inputs).toList()..sort();
    final entries = inputs[kWithheldKey];
    final withheld =
        entries is List ? entries.whereType<String>() : const <String>[];
    // An empty payload is not "we sent an empty payload". The nightly sweep
    // calls no model at all on a day with no finding, so the banner must not go
    // on describing a request that never happened.
    final none = !asked;
    final original = briefingDataText(inputs);
    Widget payloadRow(String key) {
      final label = Text(uiText(c, _label(l, key)),
          style: F.cap.copyWith(color: p.ink3));
      final value = Text(_value(l, key, inputs[key]),
          style: F.cap.copyWith(color: p.ink));
      return MergeSemantics(
        child: bigText(c)
            ? Wrap(
                spacing: S.x3,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [label, value],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: inputs[key] is num ? 3 : 1, child: label),
                  const SizedBox(width: S.x3),
                  Flexible(child: value),
                ],
              ),
      );
    }
    return Section(
      none || !local
          ? (l?.aiBriefingSentSection ?? 'What was sent')
          : (l?.aiBriefingReadSection ?? 'What was read'),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Surface(
            elevation: 0,
            color: p.wash(none || local ? C.green : C.orange),
            child: Row(
              children: [
                HealthIcon(
                  none || local
                      ? LucideIcons.house
                      : LucideIcons.cloudUpload,
                  size: 17,
                  color: p.on(none || local ? C.green : C.orange),
                ),
                const SizedBox(width: S.x3),
                Expanded(
                  child: Text(
                    none
                        ? (l?.aiBriefingNoneBody ??
                            'Nothing. There was no request — the note above was '
                                'written on this phone.')
                        : unknown
                            ? (l?.aiBriefingUnknownBody ??
                                'This note was saved before the app recorded where briefings go, so it can’t say where these numbers were sent.')
                        : local
                            ? (l?.aiBriefingLocalBody(host) ??
                                'These numbers went to $host, on this machine. '
                                    'Nothing left it.')
                            : modelName.isEmpty
                                ? (l?.aiBriefingHostOnly(host) ??
                                    'Recipient: $host.')
                                : (l?.aiBriefingCloudBody(host, modelName) ??
                                    'Recipient: $host ($modelName).'),
                    style: F.cap.copyWith(color: p.ink, height: 1.5),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: S.x3),
          if (none)
            StatusCard(
              l?.aiBriefingNoneCardTitle ?? 'Nothing stood out, so nothing was asked',
              l?.aiBriefingNoneCardBody ??
                  'The sweep runs on this phone. It only calls a model when it has '
                      'a finding to hand it, and today it had none.',
              icon: LucideIcons.circleSlash,
            )
          else ...[
            if (keys.isEmpty && withheld.isEmpty)
              StatusCard(
                l?.aiBriefingEmptyCardTitle ?? 'Nothing was available to send',
                l?.aiBriefingEmptyCardBody ??
                    'No metric had a value when this was written, so the prompt '
                        'carried none.',
                icon: LucideIcons.circleSlash,
              ),
            Surface(
              pad: const EdgeInsets.symmetric(
                horizontal: S.x4,
                vertical: S.x2,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final k in keys)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: S.x2),
                      child: payloadRow(k),
                    ),
                  if (withheld.isNotEmpty) ...[
                    const SizedBox(height: S.x2),
                    Text(l?.aiBriefingWithheld ?? 'Withheld measurements',
                        style: F.body.copyWith(color: p.ink)),
                    for (final entry in withheld)
                      Padding(
                        padding: const EdgeInsets.only(top: S.x2),
                        child: Text(_withheldText(l, entry),
                            style: F.cap.copyWith(color: p.ink2)),
                      ),
                  ],
                  if (!unknown && !local)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: S.x2),
                      child: Text(l?.aiBriefingCloudPrivacy ??
                          'No raw recordings, name or identifier were included.',
                          style: F.cap.copyWith(color: p.ink2)),
                    ),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text(l?.aiBriefingOriginalData ?? 'Original data',
                        style: F.cap.copyWith(color: p.ink)),
                    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SelectableText(original,
                          style: F.cap.copyWith(color: p.ink)),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          icon: const Icon(Icons.copy, size: 16),
                          label: Text(MaterialLocalizations.of(c).copyButtonLabel),
                          onPressed: () async {
                            await Clipboard.setData(ClipboardData(text: original));
                            if (!c.mounted) return;
                            ScaffoldMessenger.of(c).showSnackBar(SnackBar(
                              content: Text(l?.settingsCopied ?? 'Copied'),
                            ));
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
