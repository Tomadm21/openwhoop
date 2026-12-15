// Project links and diagnostics notice.

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../l10n/app_localizations.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../state/prefs.dart';
import 'ui2.dart';

/// Project link used by the component gallery.
class CommunityNudge extends StatelessWidget {
  const CommunityNudge({super.key});

  static Widget preview() => const ExcludeFocus(
    child: IgnorePointer(child: CommunityNudge()),
  );

  @override
  Widget build(BuildContext context) => BigButton(
    'GitHub Issues',
    icon: LucideIcons.externalLink,
    color: C.indigo,
    soft: true,
    onTap: () => open3rdPartyLink(kIssuesUrl),
  );
}

/// One-time notice that anonymous diagnostics are on by default. Shown once per
/// install while diagnostics are still on; "Got it" or "Turn off" ends it.
class TelemetryNotice extends StatefulWidget {
  /// Gallery only: render regardless of consent and dismissal.
  final bool always;
  const TelemetryNotice({super.key, this.always = false});

  @override
  State<TelemetryNotice> createState() => _TelemetryNoticeState();
}

class _TelemetryNoticeState extends State<TelemetryNotice> {
  static const _seenKey = 'nudge.telemetry.dismissed';
  bool _seen = Prefs.getBool(_seenKey, false);
  bool _turningOff = false;
  bool _saveFailed = false; // keeps the card (and its retry) up after a failed save

  // No AppState above (tests, previews) means nothing to disclose.
  static bool _consentOn(BuildContext c) {
    try {
      return c.select<AppState, bool>((a) => a.telemetryConsent);
    } on ProviderNotFoundException {
      return false;
    }
  }

  void _done() {
    Prefs.setBool(_seenKey, true);
    setState(() => _seen = true);
  }

  Future<void> _turnOff() async {
    if (_turningOff) return;
    final app = context.read<AppState>();
    setState(() => _turningOff = true);
    try {
      await app.setTelemetryConsent(false);
      if (mounted) _done();
    } catch (_) {
      if (mounted) setState(() => _saveFailed = true);
    } finally {
      if (mounted) setState(() => _turningOff = false);
    }
  }

  @override
  Widget build(BuildContext c) {
    if (!widget.always && (_seen || (!_turningOff && !_saveFailed && !_consentOn(c)))) {
      return const SizedBox.shrink();
    }
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    return Padding(
      padding: const EdgeInsets.only(top: S.x5, bottom: S.x3),
      // A plain grouped card with two text actions, as iOS words a one-time
      // privacy notice — no tinted panel, no stacked full-width buttons.
      child: Surface(
        elevation: 0,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _saveFailed
                  ? (l?.settingsCrashReportsRowTitle ?? 'Crash reports')
                  : (l?.diagnosticsActive ?? 'Diagnostics are on'),
              style: F.body.copyWith(color: p.ink, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: S.x2),
            Text(
              l?.settingsCrashReportsRowSub ??
                  'Crash reports and usage counts, tied to a random install ID. No health data',
              style: F.subhead.copyWith(color: p.ink2),
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              shape: const Border(),
              collapsedShape: const Border(),
              title: Text(l?.settingsCrashReportsRowTitle ?? 'Crash reports',
                  style: F.body.copyWith(color: p.on(C.blue))),
              children: [
                Text(l?.diagnosticsDetails ??
                    'To diagnose technical problems, Firebase receives the phone model, OS and app versions, battery levels, band connection status and performance timings.'),
              ],
            ),
            if (_saveFailed)
              Semantics(
                liveRegion: true,
                child: Text(l?.diagnosticsSaveFailed ??
                    'Diagnostics are off for this session. Try turning them off again to save the setting.'),
              ),
            Divider(height: 1, color: p.line),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    style: TextButton.styleFrom(minimumSize: const Size(S.tap, S.tap)),
                    onPressed: _turningOff ? null : _turnOff,
                    child: _turningOff
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator.adaptive(strokeWidth: 2))
                        : Text(l?.diagnosticsTurnOff ?? 'Turn off diagnostics',
                            textAlign: TextAlign.center,
                            style: F.body.copyWith(color: p.on(C.red))),
                  ),
                ),
                if (!_saveFailed && !_turningOff)
                  Expanded(
                    child: TextButton(
                      style: TextButton.styleFrom(minimumSize: const Size(S.tap, S.tap)),
                      onPressed: _done,
                      child: Text(l?.diagnosticsKeepOn ?? 'Keep diagnostics on',
                          textAlign: TextAlign.center,
                          style: F.body.copyWith(
                              color: p.on(C.blue), fontWeight: FontWeight.w600)),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
