# <img src="docs/brand/openwhoop.svg" width="40" height="40" align="absmiddle" alt=""> OpenWhoop

**Deine WHOOP-Daten auf deinem Smartphone.** OpenWhoop synchronisiert dein Band per Bluetooth und berechnet Schlaf, Erholung und Belastung direkt auf Android oder iPhone. Für die Grundfunktionen brauchst du kein OpenWhoop-Konto.

[Installation](guides/MEIN_IPHONE.md) · [English](README.md) · [Datenschutz](PRIVACY.md) · [Mitmachen](CONTRIBUTING.md)

![Heute, Training, Ernährung und Statistiken in OpenWhoop mit Demodaten](docs/brand/dashboard-de.png)

> [!IMPORTANT]
> **Prüfe vor dem Koppeln die Firmware.** Bei WHOOP 5.0 und MG mit 50.43.1.0 oder 50.43.2.0 wurden fehlende Verlaufsdaten oder Live-Messungen gemeldet. Die offizielle App kann Updates automatisch installieren. [Details zu den betroffenen Versionen](README.md#whoop-firmware-compatibility)

## Was du mit OpenWhoop machen kannst

- **Schlaf verstehen.** Sieh dir Schlafphasen, Ruhepuls und Herzfrequenzvariabilität an. Die Erholung braucht zunächst genügend Nächte für deinen persönlichen Vergleichswert.
- **Krafttraining planen.** Prüfe deine letzten sechs Wochen und entscheide selbst, welche vorgeschlagenen Änderungen du übernimmst.
- **Training aufzeichnen.** Erfasse Sätze, beobachte Pulszonen oder exportiere eine Laufstrecke als GPX.
- **Daten sichern.** Erstelle ein lokales Backup. Die [Datenschutzhinweise](PRIVACY.md) erklären, welche optionalen Funktionen externe Dienste nutzen.

## Installation und Kompatibilität

OpenWhoop richtet sich vor allem an Nutzer von WHOOP 4.0, 5.0 und MG. Für die [Installation aus dem Quellcode](guides/MEIN_IPHONE.md) benötigst du Flutter 3.41.6 und ein Smartphone. Für iOS brauchst du zusätzlich einen Mac mit Xcode.

Die App hat standardmäßig die eigene Kennung `de.tomadm.openwhoop`. Sichere deine Daten vor dem Wechsel. Eine frühere Installation wird nicht automatisch übernommen.

## Mitmachen

Wenn dir OpenWhoop hilft, gib dem Projekt auf GitHub einen Stern. Besonders nützlich sind [Kompatibilitätsberichte](https://github.com/Tomadm21/openwhoop/issues/new?template=compatibility.yml) mit Bandmodell, Firmware, Betriebssystem und dem Ergebnis der Synchronisierung. Bitte veröffentliche keine Gesundheitsdaten, Gerätekennungen, Backups oder Diagnosearchive.

[Tomadm21](https://github.com/Tomadm21) entwickelt OpenWhoop unabhängig auf Grundlage von [OpenStrap Edge](https://github.com/OpenStrap/edge) weiter. Schwerpunkte sind die deutsche Oberfläche, Trainingsplanung und lokale Coach-Funktionen. OpenWhoop ist keine offizielle App von WHOOP oder OpenStrap.

[AGPL-3.0](LICENSE) · [Quellen und Lizenzen](NOTICE.md) · [Sicherheit](SECURITY.md)
