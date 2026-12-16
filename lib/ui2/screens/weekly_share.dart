import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';
import '../activity/share.dart' show shareOrigin;
import '../ui2.dart';
import 'weekly_data.dart';

/// Only these seven step counts cross the preview boundary. No dates, logs,
/// private session details, account data or routes are included in the PNG.
Future<void> previewStepCard(BuildContext context, List<WeekDayLog> days) {
  final steps = days.map((d) => d.steps).toList(growable: false);
  final de = Localizations.localeOf(context).languageCode == 'de';
  final key = GlobalKey();
  var busy = false;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (c) {
      final p = P.of(c);
      final labels = de
          ? ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So']
          : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      Future<void> share(bool invite) async {
        if (busy) return;
        busy = true;
        try {
          final origin = shareOrigin(c);
          if (invite) {
            await Share.share(
              'https://tomadm21.github.io/pulshain/${de ? "de.html" : ""}',
              sharePositionOrigin: origin,
            );
            return;
          }
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 3);
          try {
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            if (png == null) throw StateError('PNG');
            await Share.shareXFiles([
              XFile.fromData(
                png.buffer.asUint8List(),
                name: 'Pulshain.png',
                mimeType: 'image/png',
              ),
            ], sharePositionOrigin: origin);
          } finally {
            image.dispose();
          }
        } catch (_) {
          if (c.mounted) {
            ScaffoldMessenger.of(c).showSnackBar(
              SnackBar(
                content: Text(de ? 'Teilen fehlgeschlagen' : 'Could not share'),
              ),
            );
          }
        } finally {
          busy = false;
        }
      }

      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(S.x4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RepaintBoundary(
                key: key,
                child: ColoredBox(
                  color: p.card,
                  child: Padding(
                    padding: const EdgeInsets.all(S.x4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pulshain',
                          style: F.head.copyWith(color: p.on(C.green)),
                        ),
                        Text(
                          de ? 'Meine Woche in Schritten' : 'My week in steps',
                          style: F.t2.copyWith(color: p.ink),
                        ),
                        for (var i = 0; i < steps.length; i++)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: S.x2),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    labels[i],
                                    style: F.body.copyWith(color: p.ink2),
                                  ),
                                ),
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      steps[i] == null ? '—' : '≈ ${steps[i]}',
                                      style: F.n24.copyWith(color: p.ink),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        Text(
                          'tomadm21.github.io/pulshain',
                          style: F.cap.copyWith(color: p.ink2),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: S.x4),
              BigButton(
                de ? 'Schrittkarte teilen' : 'Share step card',
                onTap: () => share(false),
              ),
              const SizedBox(height: S.x2),
              BigButton(
                de ? 'Nur App-Link teilen' : 'Share app link only',
                soft: true,
                onTap: () => share(true),
              ),
            ],
          ),
        ),
      );
    },
  );
}
