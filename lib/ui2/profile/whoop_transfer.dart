import 'package:flutter/cupertino.dart';

import '../ui2.dart';

/// The two outbound links contain no account, device or health parameters.
/// Only the local file action returns true to DataScreen.
class WhoopTransfer extends StatefulWidget {
  const WhoopTransfer({super.key, this.open = open3rdPartyLink});

  final Future<bool> Function(String) open;

  @override
  State<WhoopTransfer> createState() => _WhoopTransferState();
}

class _WhoopTransferState extends State<WhoopTransfer> {
  static const account = 'https://app.whoop.com/';
  static const guide =
      'https://support.whoop.com/s/article/How-to-Export-Your-Data?language=en_US';
  String? failed;
  bool opening = false;

  Future<void> launch(String url) async {
    if (opening) return;
    setState(() {
      opening = true;
      failed = null;
    });
    var ok = false;
    try {
      ok = await widget.open(url);
    } catch (_) {
      // The platform may reject launching an external URL.
    } finally {
      if (mounted) {
        setState(() {
          opening = false;
          if (!ok) failed = url;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final de = Localizations.localeOf(context).languageCode == 'de';
    final p = P.of(context);
    Widget step(
      String title,
      String body,
      Widget action, {
      String? url,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: S.x4),
      child: Surface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: F.head.copyWith(color: p.ink)),
            const SizedBox(height: S.x2),
            Text(body, style: F.subhead.copyWith(color: p.ink2)),
            const SizedBox(height: S.x3),
            action,
            if (url != null && url == failed)
              Semantics(
                liveRegion: true,
                child: Text(
                  de
                      ? 'Öffnen fehlgeschlagen. Versuche es erneut oder öffne $url im Browser.'
                      : 'Could not open the link. Try again or open $url in your browser.',
                  style: F.cap.copyWith(color: p.on(C.red)),
                ),
              ),
          ],
        ),
      ),
    );
    Widget link(String title, String url) => LinkRow(
      title,
      key: ValueKey(url),
      icon: CupertinoIcons.arrow_up_right_square,
      onTap: opening ? null : () => launch(url),
    );

    return appleSubPage(context, de ? 'WHOOP-Konto' : 'WHOOP account', [
      step(
        de ? 'Konto verwalten' : 'Manage account',
        de
            ? 'Melde dich nur bei WHOOP an. OpenWhoop erhält keine Zugangsdaten und verbindet sich nicht mit deinem Konto.'
            : 'Sign in only at WHOOP. OpenWhoop receives no credentials and does not connect to your account.',
        link(
          de
              ? 'app.whoop.com im Browser öffnen'
              : 'Open app.whoop.com in browser',
          account,
        ),
        url: account,
      ),
      step(
        de ? 'Datenexport anfordern' : 'Request a data export',
        de
            ? 'Öffne in der WHOOP-App „Mehr“. Unter iOS findest du „Datenexport“ in den App-Einstellungen, unter Android direkt im Menü. Bestätige deine E-Mail-Adresse und erstelle den Export.'
            : 'In the WHOOP app, tap More. On iOS, go to App Settings → Data Export. On Android, select Data Export directly. Confirm your email and tap Create Export.',
        link(
          de
              ? 'WHOOP-Anleitung im Browser öffnen (Englisch)'
              : 'Open WHOOP guide in browser',
          guide,
        ),
        url: guide,
      ),
      step(
        de ? 'Dateien lokal importieren' : 'Import files locally',
        de
            ? 'Speichere den Download aus der WHOOP-E-Mail auf deinem Gerät. Wähle hier die ZIP-Datei oder mehrere CSV-Dateien aus. Prüfe danach den Importbericht. WHOOP Age und Alterungstempo trägst du unter Langzeitgesundheit selbst ein.'
            : 'Save the download from your WHOOP email to this device. Choose the ZIP or multiple CSV files here, then review the import report. Enter WHOOP Age and pace of aging manually under Long-term health.',
        LinkRow(
          de ? 'WHOOP-Dateien auswählen' : 'Choose WHOOP files',
          key: const ValueKey('whoop-local-import'),
          icon: CupertinoIcons.folder,
          onTap: opening ? null : () => Navigator.of(context).pop(true),
        ),
      ),
    ], allowTitleWrap: true);
  }
}
