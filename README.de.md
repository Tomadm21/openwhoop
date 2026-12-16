<p align="center"><img src="docs/brand/tempo.png" width="88" height="88" alt=""></p>
<h1 align="center">Pulshain</h1>
<p align="center"><strong>Open-Source-Fitness-App für iPhone und Android.</strong><br>
Verbinde dein kompatibles WHOOP-Band per Bluetooth. Verfolge Schlaf, Erholung und Krafttraining lokal auf dem Smartphone, ohne Pulshain-Konto.</p>
<p align="center"><a href="guides/MEIN_IPHONE.md#iphone-vorschau">iPhone</a> &nbsp;·&nbsp; <a href="guides/ANDROID_PREVIEW.md">Android</a> &nbsp;·&nbsp; <a href="README.md#whoop-firmware-compatibility">Kompatibilität</a> &nbsp;·&nbsp; <a href="PRIVACY.md">Datenschutz</a> &nbsp;·&nbsp; <a href="README.md">English</a></p>

[Demo ausprobieren](https://tomadm21.github.io/pulshain/de.html) · [20-Sekunden-Video](https://tomadm21.github.io/pulshain/tour.mp4) · [Downloads](https://github.com/Tomadm21/pulshain/releases) · [Roadmap](ROADMAP.md) · [Diskussionen](https://github.com/Tomadm21/pulshain/discussions)

[![Vier Ansichten mit Beispieldaten](docs/brand/tour.webp)](https://tomadm21.github.io/pulshain/de.html)

**[Experimentelle Vorschau · Bekannte Einschränkungen](CHANGELOG.md)**


> [!IMPORTANT]
> **Prüfe vor dem Koppeln die Firmware.** Bei WHOOP 5.0 und MG mit 50.43.1.0 oder 50.43.2.0 wurden fehlende Verlaufsdaten oder Live-Messungen gemeldet. Die offizielle App kann Updates automatisch installieren. [Details zu den betroffenen Versionen](README.md#whoop-firmware-compatibility)

[Alle Ansichten mit Demodaten in voller Größe](docs/brand/dashboard)

## Von der letzten Nacht zum nächsten Training

- **Schlaf verstehen.** Sieh dir Schlafphasen, Ruhepuls und Herzfrequenzvariabilität an. Die Erholung braucht zunächst genügend Nächte für deinen persönlichen Vergleichswert.
- **Krafttraining planen.** Prüfe deine letzten sechs Wochen und entscheide selbst, welche vorgeschlagenen Änderungen du übernimmst.
- **Training aufzeichnen.** Erfasse Sätze, beobachte Pulszonen oder exportiere eine Laufstrecke als GPX.
- **Ernährung verfolgen.** Protokolliere Mahlzeiten und vergleiche Kalorien und Protein mit deinen Trainingszielen.
- **Daten sichern.** Erstelle ein lokales Backup. Die [Datenschutzhinweise](PRIVACY.md) erklären, welche optionalen Funktionen externe Dienste nutzen.

## Installation und Kompatibilität

[iPhone-Vorschau herunterladen und selbst signieren](guides/MEIN_IPHONE.md#iphone-vorschau). Zum Signieren brauchst du einen Mac oder Windows-PC. Für die Apple Watch nutze den [Build mit Xcode](guides/IOS_INSTALLATION.md).

Pulshain richtet sich vor allem an Nutzer von WHOOP 4.0, 5.0 und MG. Für die [Installation aus dem Quellcode](guides/MEIN_IPHONE.md) benötigst du Flutter 3.41.6 und ein Smartphone. Für iOS brauchst du zusätzlich einen Mac mit Xcode.

Die App hat standardmäßig die eigene Kennung `de.tomadm.pulshain`. Sichere deine Daten vor dem Wechsel. Eine frühere Installation wird nicht automatisch übernommen.

## Mitmachen

Wenn dir Pulshain hilft, gib dem Projekt auf GitHub einen Stern. Besonders nützlich sind [Kompatibilitätsberichte](https://github.com/Tomadm21/pulshain/issues/new?template=compatibility.yml) mit Bandmodell, Firmware, Betriebssystem und dem Ergebnis der Synchronisierung. Bitte veröffentliche keine Gesundheitsdaten, Gerätekennungen, Backups oder Diagnosearchive.

[Tomadm21](https://github.com/Tomadm21) entwickelt Pulshain unabhängig auf Grundlage von [OpenStrap Edge](https://github.com/OpenStrap/edge) weiter. Schwerpunkte sind die deutsche Oberfläche, Trainingsplanung und lokale Coach-Funktionen. Pulshain ist keine offizielle App von WHOOP oder OpenStrap.

[AGPL-3.0](LICENSE) · [Quellen und Lizenzen](NOTICE.md) · [Sicherheit](SECURITY.md)
