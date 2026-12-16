# WHOOP, MCI und Edge im Alltag

Stand 16. Dezember 2026 · Pulshain 0.13.0+114 · Schema 63 · Algorithmusversion 143

## Die wichtigsten Entscheidungen für eine gemeinsame App
Eine Trainingseinheit darf auch nach dem Import aus mehreren Apps nur einmal ins Wochenziel eingehen. Eine Planänderung braucht eine prüfbare Vorschau mit eigener Bestätigung. Und ein Messwert braucht Datum, Einheit und Herkunft. Das ist besonders wichtig, wenn ein WHOOP-Export dieselbe Nacht wie eine lokale Bandberechnung enthält.

## So liest du die Liste

W und M mit Nummer verweisen auf lokale iPhone-Aufnahmen von WHOOP und MCI. Mehrere MCI-Dateien können dieselbe Nummer tragen. D steht für Herstellerangaben. Screenshots, personenbezogene Werte und Exportdateien bleiben außerhalb des Repos. Ein sichtbarer Menüpunkt belegt den Einstieg. Ein Kauf, eine Freigabe, ein Trainingsabschluss oder eine Datenänderung wurde dafür nicht erneut ausgelöst. Die Übersicht erfasst die beobachteten und dokumentierten Funktionen. Tarifabhängige Seiten, regionale Freischaltungen, zukünftige Releases und interne Formeln sind damit nicht vollständig einsehbar.

**Vorhanden** bedeutet, dass es einen entsprechenden Produktweg in Edge gibt. **Neu** bezeichnet in diesem Arbeitsstand ergänzte Wege. **Edge-Modell** kennzeichnet eine eigene Berechnung oder Eingabehilfe mit abweichenden Voraussetzungen. **Offen** bedeutet, dass kein vergleichbarer vollständiger Ablauf belegt ist. **Extern** kennzeichnet Dienste, medizinische Funktionen oder Geschäftsprozesse, die eine zusätzliche Voraussetzung haben. Keine Statusangabe belegt gleiche Messqualität.

### Heute und Bedienung

| Beleg | Funktion | Stand in Edge |
|---|---|---|
| W02–04, W05, W34, W09 | Startseite, Gesundheit, Humans, Mehr und schwebender Coach | Vorhanden · Schlaf und Gesundheit sind von Heute und Statistiken erreichbar. Profil über das Zahnrad, Coach über die Messwertdetails. Humans und Mitgliedschaften stehen bei den ausgenommenen Diensten. |
| M01–02, M30, M10, M50 | Start, Training, Ernährung und Statistiken | Neu · Vier schwebende Hauptziele mit Haus, Hantel, Besteck und Balken. Die Statistik trennt Training, Ernährung und Cardio. |
| W02–04, W15 | Drei Ringe mit Detailzugriff, Tageswechsel, Datum über Mitternacht | Neu · Heute und Bandansicht zeigen die importierte WHOOP-Schlafleistung für importierte Nächte, wenn sie vorliegt. Für lokal ausgewertete Nächte bleibt es bei der Schlafdauer mit Zielbezug. Beide Ansichten führen zu den jeweiligen Details. |
| W02, W12, W18 | Profil, Serie, Akku, Verbindungszustand, Mitgliedschaftshinweis | Neu · Profil, Akku, Verbindung und Serien im Jahresrückblick. Abos stehen bei den ausgenommenen Diensten. |
| W02, W27–29 | Einblickskarten, Trendverweise, KI-Kurzkommentar zum geöffneten Wert | Neu · Briefing, Erkenntnisse und bearbeitbare Frage aus der Messwertansicht mit Zeitraum. Versand erst nach Bestätigung. |
| W04, W30, W48 | Schlafenszeit, Wecker, Aktivitätsliste, Starten und Nachtragen | Neu · Schnellzugriffe auf Bandwecker bei gekoppeltem Band, Trainingsstart und Nachträge für Aktivität, Schlaf und Nickerchen. |
| W31–33, W44–47 | Dashboard bearbeiten, Felder hinzufügen und sortieren | Neu · „Heute anpassen“ sortiert, ergänzt und entfernt einzelne Diagramme und Bereiche. 7, 30 oder 90 Tage sind je Diagramm einstellbar. |
| W44–47 | HRV, Ruhepuls, Schritte, Atemfrequenz, mittlerer Puls, Gewicht, Magermasse, Kalorien, VO₂max | Neu · 57 durchsuchbare Reihen einschließlich Tagespuls, geschätzter VO₂max, Gewichtstrend aus Journal und Waage, manuell übertragener Magermasse und Ernährung. Quellen sind getrennt auswählbar. |
| W44–47 | Wochenzonen gesamt und getrennt, Kraftzeit, Tagesbelastung, Stress, Erholung, Schlafdauer, Bedarf, Defizit, Effizienz, Regelmäßigkeit, Leistung, erholsamer Schlaf in Stunden oder Prozent, Bettzeit | Neu · Tagesminuten je Zone, Zonen 1–3, 4–5 und 1–5, protokollierte Kraftzeit und bestehende Wochenübersicht. Schlafleistung, Bettzeit, Defizit, Beständigkeit und Tief- plus REM-Dauer sowie Anteil über den Import. Tageswerte fehlen bei unvollständigem Zonensatz. |
| M01–02 | Onboarding, Streak, Schnellzugriffe auf Gewicht, Schritte und Energie, Gewohnheitskalender, Ruhetag, Mobility-Test | Neu · Einrichtung, Schnellzugriffe auf Gewicht, Wasser, Schritte und aktive Energie, Gewohnheitskalender mit Serien, Ruhetage und Mobility-Routine. Ein freiwilliger Beweglichkeitscheck für fünf Bewegungen passt die Routine nach deiner Einschätzung an. |
| W31, W38–42, D | Persönlicher Wochenplan, Vorwoche, Bearbeiten, Fortschritt, Zielmarke, Mittelwert, Restzeit und Zuordnung zu Aktivitäten | Neu · „Meine Woche“ zeigt unter anderem Krafttage, Schritte, Protein, Wasser, Zonen und frei definierbare Gewohnheiten mit 1–7 Tagen pro Woche. Frühere Ziele zählen nur für Tage, an denen die App den Zielstand tatsächlich gespeichert hat. |
| W31, W35 | Jahresrückblick und Auswahl der zu teilenden Momente | Neu · Jahresauswahl, Gewohnheitskalender, Momente auswählen, Vorschau und Teilen über das System. Es werden nur ausgewählte Angaben geteilt. |

### Schlaf, Erholung, Kreislauf und Gesundheit

| Beleg | Funktion | Stand in Edge |
|---|---|---|
| W19–22 | Schlafleistung mit Bedarfsdeckung, Regelmäßigkeit, Effizienz und hohem Schlafstress | Edge-Modell · Schlaf → Meine Schlafleistung fasst lokale Bedarfsdeckung, Effizienz, Übereinstimmung mit der Vornacht und den Zeitanteil ohne hohen Stress zusammen. Die WHOOP-Felder bleiben separat. |
| W20 | Nachtpuls, Dauer, Wach, Leicht, Tief, REM, erholsamer Schlaf, Normalbereiche | Vorhanden · Schlafdetail, Phasen und Verlauf mit eigener Auswertung |
| W21 | Grundbedarf, vorherige Belastung, Defizit, Aufwachereignisse und Bettzeit | Neu · Schlafplan mit persönlichem Grundbedarf, Belastungszuschlag, Nickerchengutschrift, Defizit und Zielzeiten, soweit berechnet. Wachphasen und Bettzeit in den Schlafdetails. Die Beiträge stammen aus dem eigenen Bedarfsmodell. |
| W19, W55 | Schlaf bearbeiten, Nickerchen und Schlaf manuell ergänzen | Vorhanden · Zeitkorrektur, Schlaf und Naps |
| W04, W30 | Empfohlene Bettzeit und aktiver Wecker mit Bearbeitung | Vorhanden · Schlafplan und Bandwecker mit Bestätigungszustand |
| W24–25 | Erholung, HRV, Ruhepuls, Atmung, Schlafleistung, 30-Tage-Vergleich, Wochenkurven | Neu · Eigene Erholungsanalyse mit Verlauf und persönlichen Basislinien. WHOOP-Erholung und Schlafleistung lassen sich über 30 Tage gemeinsam aus dem Import darstellen. |
| W06, W13–14 | Live-Puls, Zone, fünf Nachtwerte, individuelle Bereiche und druckbarer Gesundheitsbericht | Neu · Live-Puls, Zone und Gesundheitsbericht. Der Monitor zeigt Ruhepuls, HRV, Atemfrequenz, importierte SpO₂ und Hauttemperatur. Für die ersten drei Werte nutzt er die verfügbaren persönlichen Bereiche aus den lokalen Trends. Importierte Messwerte erhalten getrennte Vergleichsbereiche. |
| W13–14 | Sauerstoffsättigung in Prozent und Temperatur relativ zum Ausgangswert | Neu · Importierte SpO₂ in Prozent und absolute Hauttemperatur in °C. Bei ausreichend vielen WHOOP-Messungen erscheint die Abweichung vom persönlichen Median. Lokale Temperaturabweichung in °C oder σ bleibt getrennt. Keine Ableitung der Sättigung aus Sauerstoffabfällen. |
| W16–17, W22, W32 | Stress 0–3 im Tagesverlauf, Zoom, niedrig/mittel/hoch, Zeit je Stufe, Tag, außerhalb von Aktivität und Schlaf, typischer Wochentag | Edge-Modell · Gesundheit → Wohlbefinden → Kopf → Stressverlauf vom Band zeigt nach dem Synchronisieren den Baevsky-Index (SI) mit Stufen, Zeitanteilen, Tagesansicht und Zoom. Die WHOOP-Skala 0–3 bleibt ein separater Eingabeweg mit CSV, Kontextfiltern und Wochentagsvergleich ab drei Beobachtungen in acht Vorwochen. |
| W27–28, W33 | Tagesbelastung 0–21, Zonen 1–3 und 4–5, Kraftzeit, Schritte, Belastung und Erholung übereinander | Neu · Erholung und Belastung mit synchronisiertem Datum, zwei getrennten Skalen und markierten Unterbrechungen. Zonenbereiche und Schritte in der Wochenübersicht. |
| W02, W32, D | VO₂max und Entwicklung | Vorhanden · VO₂max-Schätzung und Verlauf aus geeigneten aufgezeichneten Einheiten. Die Eignungskriterien sind die von Edge. |
| W05, D | Healthspan, WHOOP Age, Alterungstempo und Wochenänderung | Edge-Modell · Gesundheit → 4 Wochen im Blick zeigt übertragene WHOOP-Werte und neun Begleitgrößen. Änderungen erfordern genau sieben Tage Abstand. PhenoAge berechnet ein eigenes laborbasiertes Alter mit datiertem Verlauf. |
| W05–06, W33 | Advanced Labs, Biomarker, Statusgruppen, Verlauf und Testzugang | Neu · Laborimport und manuelle Messungen mit Statusgruppen und aufklappbarem Verlauf pro Marker. Abweichende Einheiten erhalten keine Einordnung. Bestellungen und ärztliche Auswertung fallen unter die externen Angebote. |
| W07, D | LIFE, Blutdruckeinblicke, Herz-Screener, EKG, Vorhofflimmern | Extern · vorhandene EKG-Ansicht und Blutdruckimport ersetzen keine zugelassene Diagnostik. Hardware, Region und Zulassung prüfen |
| D | Zyklus, Schwangerschaft, hormonelle Einblicke und Coaching | Neu · explizit gewählter Schwangerschaftskalender mit Wochen, Tagen, allgemeinen Hinweisen und Rückkehr. Phasenprognosen pausieren. Die App leitet keine Schwangerschaft aus Messwerten ab. |
| W04, W24, D | Logbuch, Verhaltensauswahl, Gewohnheiten und Zusammenhang mit Erholung | Neu · Durchsuchbarer Katalog mit 14 Verhaltensweisen, eigenen Tags und explizitem Ja oder Nein für Gewohnheiten. Vergleich der Erholung mit Gruppengrößen und Hinweis auf fehlende Kausalität. |
| W34–35 | Humans, Kontakte, Suche, Feed, Erfolge, Sichtbarkeit und Teilen | Extern · kein gemeinsames soziales Netzwerk. Lokales Teilen einzelner Ergebnisse vorhanden |
| W09–11 | Shop, Bänder, Mitgliedschaften verschenken, Empfehlungen, Kontakte einladen | Extern · benötigt Händler, Konten und Einwilligungen |
| W10 | Konto, App, Schnittstellen, Gerät, Datenschutz und Support | Neu · Profil → Deine Daten öffnet nach einem Tipp das WHOOP-Konto oder die Exportanleitung im Browser. ZIP und CSV werden lokal eingelesen. Anmeldung und Exportanforderung bleiben bei WHOOP. Edge speichert keine WHOOP-Zugangsdaten. |

### Training und Planoptimierung

| Beleg | Funktion | Stand in Edge |
|---|---|---|
| M30–35, M61, M72–74 | Wochenkalender, Aktivstatus, Ruhetag, nächste Einheit, Tagesmenü, Dauer, Übungen, Intro und Deload | Neu · Tagesvorschau, Wochenvolumen, Muskelkater und leichtere Einheiten. Optionaler Sechswochenzyklus mit Einstieg und Entlastung. „Aktiv“, „Krank“ und „Im Urlaub“ steuern den geführten Kraftplan. Die Wochenplanung unterstützt Ziehen und Antippen. Speichern, Zurücksetzen und Entfernen liegen je nach Eintrag in den Trainingsoptionen oder im Menü der Tageskarte. Eine eigene Urlaubsvorlage entsteht dabei nicht. |
| M62–64 | Rückblick auf den Mesozyklus, Übungswahl automatisch anpassen oder Änderungen behalten, Schlaf der letzten sechs Wochen | Neu · Sechswochenrückblick mit Quellenabdeckung, Vorschläge für Übungswechsel und Satzreduktion, Vergleich, Beibehalten, Bestätigen und einmalige Rücknahme. |
| M65–68 | Gewicht, Körperfett-Schätzung, Aufbau, Erhalt, Rekompensation, Abnahme, 2–6 Tage, Upper/Lower oder Push/Pull | Neu · vier Trainingsziele, 2–6 Tage, Ganzkörper, Ober-/Unterkörper oder Push/Pull. Körperfett ist eine freiwillige Selbsteingabe. Ziele ändern die Trainingsplanung, die Ernährung wird separat eingestellt. |
| M69 Schritt 9 | Wochenplanung mit Verschieben, Dauer, Mobility, Cardio und Ruhetagen | Neu · Krafttage je Frequenz, Ausdauer, Mobility und Ruhetag mit Dauer, Ort und Vorschau. Krafttage und Zusatztermine lassen sich mit Vorschau verschieben. Krafttage teilen eine Dauer und einen Ort. |
| M69 Schritte 10–11 | Ort, Geräte, Fokus, Beschwerden, Alltagsaktivität, Arbeitshaltung, Coach-Wünsche und Planwechsel | Neu · Berufliche Haltung, Alltagsbelastung, Geräte, Übungsausschlüsse und konkrete Coach-Vorgaben wirken auf Übungsauswahl, Reihenfolge und Satzvolumen. Wunschtext bleibt eine Notiz. Vorschau, Bestätigung und Rücknahme sind gemeinsam gesichert. |
| M34–35, M81–85, M136–137 | Gespeicherte Einheiten, zusätzliche Einheit, Start aus Vorlage und Vorlagenmenü | Neu · eigene Vorlagen mit Versionsnummern, Tageskopien und Start über Gespeicherte Einheiten. |
| M36–38, M99–102 | Anleitung, Muskeln, bewegtes 3D-Modell, Trainerauswahl | Neu · 19 Grundübungen mit Anleitung und Muskelgruppen. 18 Bewegungen sind animiert, der Unterarmstütz ist statisch. Drei auswählbare 3D-Trainer einschließlich einer Ansicht mit hervorgehobenen Gelenken, drei Blickwinkel, Pause, Kurzform und Einzelpositionen. Für weitere Katalogübungen gibt es keine zugeordneten Modelle. |
| M40, M86, M104 | Wellness, Muskelkater nach Körperregion, Überspringen und spätere Anpassung | Neu · Der freiwillige Check-in ist später änderbar. Tagesform sowie einmaliger oder wiederkehrender Muskelkater beeinflussen die Übungsauswahl, Satzreduktion und Pausen. |
| M87, M97–98, M109 | Aufwärmen, Arbeitssätze, Wiederholungsbereich, Satzanzahl, RIR und Hilfetext | Neu · Satzziel 1–99, Wiederholungsbereiche, RPE mit Reservehilfe. Aufwärmsätze sind im Entwurf bearbeitbar. Beim Abschluss gelangen nur Arbeitssätze in den Verlauf. |
| M88–89 | kg/lb, verfügbare Gewichte je Gerät, Bereiche, Schritte und einzelne Werte | Neu · mehrere Geräteprofile je Übung mit kg und lb, Schritten, Einzelwerten und Bereichen. Das Standardprofil behält bestehende Einstellungen. |
| M90, M104 | Supersätze anlegen und mehrere Übungen verknüpfen | Neu · Übungen in eigener Reihenfolge gruppieren, innerhalb der Runde wechseln, danach pausieren und den Entwurf fortsetzen. Gruppen gelten für das laufende Training |
| M91–96, M105 | Auswahl, Tauschen, Empfehlung, Filter für Muskeln und Equipment, eigene Übung | Neu · Übungsname für Technik, Tauschpfeile für Ersatz und Plus zum Ergänzen. Suche nach Gerät und Muskel. Eigene Übungen mit Gerät, Muskeln, Gelenktyp, Körpergewicht, Zeit oder Wiederholungen und getrennter Eingabe pro Seite. Ein Seitenpaar zählt als ein Arbeitssatz. |
| M103–110 | Übungsliste, Aktionen, Entfernen, Zurücksetzen, Übernahme in Plan, RIR-Hilfe | Neu · Direkter Wechsel über die Übungsliste, Optionen je Übung, bestätigtes Entfernen, Zurücksetzen und Übernahme als neue Vorlage. RPE mit Reservehilfe. Bereits geleistete Arbeit wird nicht als Vorlagendaten gespeichert. |
| M75–80, M107–108 | Cardio starten, pausieren, fortsetzen, Mini-Player und parallele Einheiten | Neu · In der Mini-Leiste über die Wechselpfeile pausieren und eine weitere Einheit starten. Pausierte Entwürfe bleiben lokal erhalten. Nur eine Einheit belegt die Sensoren. Unterbrochene Einheiten werden nicht als durchgehendes Health-Training exportiert. |
| M110–120, M129–137 | Laufenden Versuch zurücksetzen, Tageskarte löschen, Vorlage erhalten | Neu · gesonderte Bestätigung für den Versuch, die Tageskarte und die Vorlage. Eine geänderte Vorlage überschreibt keine bestehende Tageskopie. |
| M121–127 | Frühere Tage, importiertes Cardio und abgeschlossene Einheit | Vorhanden · Frühere Tage, importiertes Cardio, Zusammenfassung und Verlauf. Die MCI-Detailseite war durch das Abo gesperrt. Der Vergleich endet am sichtbaren Einstieg. |
| M50–53 | Statistiken nach Muskel und Übung, Maximalkraft, Zeitraum 1W bis Max, Gewicht, Kalorien, Makros, Schritte, Aktivitäten | Neu · 7, 28, 90 oder 365 Tage und gesamter Verlauf. Gewicht und Wiederholungen je Seite, Haltezeit und Epley-Schätzung der Maximalkraft aus dem schwersten Satz bei 2–10 Wiederholungen mit Zusatzlast. Kein Schätzwert bei Körpergewichtsübungen. Die Schätzung ist kein gemessener Rekord. |
| W48–51 | Herkunft der Aktivität, geschätzte Muskel- und Ausdaueranteile, Übungen ergänzen, Kurve, Zonen 0–5, Kalorien, Durchschnittspuls, 30-Tage-Vergleich, Meilensteine, Bearbeiten und Löschen | Edge-Modell · „Kraft und Bewegung“ trennt übertragene Prozentpaare von der automatischen Schätzung aus vergleichbaren früheren Trainings. Zuordnung, Korrektur, Löschen, Zonen und 30-Tage-Vergleich bleiben erhalten. Geänderte Zeitgrenzen entfernen übertragene Anteile. |
| W52–55 | Nachtragen mit Zeitfenster und Trageort, alphabetische Suche, Belastung, Erholung, Schlaf und Nickerchen | Neu · Zeitfenster und Trageort je Aktivität, alphabetische Suche mit Filtern für Belastung und Erholung, 14 neue Erholungsaktivitäten. Schlaf und Nickerchen haben eigene Einstiege auf Heute. Der exakte Umfang des WHOOP-Katalogs ist unbekannt. |
| D | Automatische Erkennung, Strength Trainer, spätere Zuordnung, Rekorde und Übungsprogression | Edge-Modell · Eigene und verknüpfte Kraftprotokolle liefern relative Last je Übung über 30 lokale Vortage und eine Muskelkarte von vorn und hinten. Pulsabdeckung und dynamische Beschleunigung werden getrennt angezeigt, sofern gemessen. |
| D | MCI Mobility-Routine, Haltungsbezug, Training im Gym und zu Hause, Community und fachliche Betreuung | Neu · fünf angeleitete Bewegungen, 5/10/15 Minuten, Pause, Fortsetzen und Überspringen sowie Ort im Wochenplan. Die Routine erzeugt keinen Trainingseintrag. Keine automatische Haltungsanalyse oder menschliche Betreuung. |

### Ernährung

| Beleg | Funktion | Stand in Edge |
|---|---|---|
| M10–13 | Datum, Ziel, gegessen, übrig, Protein, Kohlenhydrate, Fett, Frühstück, Mittag, Abend und Snack | Vorhanden · Tagesübersicht und Mahlzeiten mit fehlenden oder unvollständigen Werten |
| M14–18, M21–22 | Smart Search mit Text, Kamera, Barcode und Sprache | Edge-Modell · Smart Search bietet Verlauf, Favoriten, Rezepte, Freitext, Barcode, Diktat und lokale iOS-Bilderkennung. Die Kamera liest Verpackungsangaben. Auf dem Tellerfoto kann man Stücke antippen oder Flächen mit einer gewogenen Referenz vergleichen. Die Menge bleibt editierbar. |
| M15–18 | Zuletzt, häufig, Favoriten, Rezept, schneller Eintrag und neues Lebensmittel | Neu · Zuletzt, Häufig ab zwei Einträgen, Favoriten, eigene Lebensmittel und Rezepte aus Einträgen oder eigenen Zutaten. Ausbeute und Anteile sind einstellbar. |
| M19–20 | Menge, Einheit, Marke, Energiewert, Makros, weitere Nährwerte, Favorit und Fehler melden | Neu · Lokale Korrektur mit Bestätigung und kopierbarer Fehlerbericht aus Barcode und Fehlerart. Die App verschickt keine Berichte und überschreibt die externe Quelle nicht. |
| M10–11 | Mahlzeit wiederholen | Neu · Vortagsvorschau, Bestätigung und vollständige Übernahme ohne Uhrzeit oder Notiz |
| M11–13 | Supplementliste, Wasserziel, Glasgröße, plus/minus, Gewicht und Rezepte | Neu · Supplementliste mit Tagesprotokoll und Archiv, Glasgröße, Wasserziel bis 6.000 ml, Gewicht über das Journal und Rezepte. |
| M12 | Zucker, Ballaststoffe, Salz, gesättigte Fette und anpassbare Übersicht | Neu · einstellbare Übersicht für Zucker, Ballaststoffe, gesättigte Fettsäuren, Natrium und Salz. Fehlende Werte bleiben unbekannt. Natrium und Salz sind getrennt. |
| M23–25 | Energie optimieren, Zielkalorien, Makrovorgaben, Balanced, Low Fat, Low Carb, High Protein, Keto und benutzerdefiniert | Neu · fünf Makroprofile und benutzerdefinierte Ziele mit Vorschau und editierbaren Grammwerten. Die Verteilungen sind Beispiele für das selbst gewählte Energiebudget. |
| M52, D | Wochenverlauf von Gewicht und Ernährung, personalisierte Kalorienberechnung | Neu · Gewichtstrend und Energieaufnahme im Wochenbereich. Personalisierter Vorschlag aus Profil, Tragedaten oder Ernährung und Gewicht. Bei automatischen Aufbauzielen zeigt ein Rückblick den aus drei Wochen rekonstruierten Vorschlag neben der Aufnahme und den Gewichtsangaben der Folgewoche. Die Vorhersagequalität ist offen. |
| D | Produktdatenbank, Umfang laut MCI über 2,3 Millionen Produkte | Extern · lokaler Verlauf und Open Food Facts mit Einwilligung. Datenbankabdeckung ungeprüft |

## Stand der Funktionsgruppen

Von 62 dokumentierten Gruppen sind 7 als vorhanden, 45 als neu, 6 als Edge-Modell und 4 als extern markiert. Auch bei den neuen Gruppen gelten die Einschränkungen in der Tabelle. Eine Gruppe kann mehrere Einzelfunktionen enthalten. Die Zahlen sagen daher nichts über den prozentualen Funktionsumfang oder die Genauigkeit aus.

## Welche Unterschiede noch relevant sind

Für die sechs Bereiche gibt es eigene lokale Wege. Messgenauigkeit, automatische Erkennung und Datenabdeckung unterscheiden sich von den Hersteller-Apps. Eine Übereinstimmung mit internen WHOOP- oder MCI-Modellen ist nicht belegt.

- **Stress** benötigt abgeschlossene Fünf-Minuten-Fenster mit mindestens 270 beobachteten Sekunden, Pulsabständen, Bewegungssignal und mindestens 80 % sauberen Intervallen. Trainingszeiten und auffällige Bewegung werden ausgeschlossen. Die Grafik zeigt körperliche Anspannung. Sie erlaubt keine psychologische Diagnose. Nach dem Löschen alter Rohdaten kann die Anzeige entfallen.
- **Schlafleistung** ist das geometrische Mittel der vier Prozentwerte. Die zeitliche Übereinstimmung stammt aus einem echten Paar aufeinanderfolgender Nächte. Der Stressanteil gilt nur für die auswertbare Zeit im Hauptschlaffenster. Mindestens 60 Minuten und 80 % des Fensters müssen vorliegen. Fehlt ein Bestandteil, bleibt der Gesamtwert offen.
- **PhenoAge** verwendet neun Laborwerte derselben bestätigten Nüchternblutentnahme und das Alter bei der Entnahme. Die App akzeptiert 20 bis 84 Jahre. Das Ergebnis hat eine andere Bedeutung als WHOOP Age und Alterungstempo. Quellen sind [Levine et al.](https://pmc.ncbi.nlm.nih.gov/articles/PMC5940111/) und [Liu et al.](https://doi.org/10.1371/journal.pmed.1002718).
- **Muskel- und Ausdaueranteile** brauchen mindestens drei ähnliche frühere Einheiten derselben Sportart mit bestätigten Anteilen, vollständigem Gewichtsvolumen und mindestens 80 % Pulsabdeckung. Die Schätzung entfällt bei mehr als 20 Prozentpunkten Spannweite oder mehr als 10 Punkten mittlerem absolutem Fehler beim abwechselnden Auslassen eines Vergleichs. Das prüft nur die Übereinstimmung innerhalb der Vergleichsgruppe.
- **Relative Last** vergleicht eine Übung mit dem Median von mindestens zwei vollständigen Einheiten derselben Art. Haltezeit, Körpergewichtswiederholungen und Gewichtsvolumen werden getrennt verglichen. Die Muskelkarte zeigt die Zuordnung der Übungen. Sie misst keine Muskelaktivierung.
- **Tellerfoto** setzt für Gramm eine bekannte Referenz im Bild, dasselbe Lebensmittel und annähernd gleiche Dicke voraus. Die Schätzung multipliziert das bekannte Gewicht mit dem Verhältnis der markierten Flächen. Bei gemischten Gerichten oder unterschiedlich hohen Portionen ist eine direkte Eingabe sinnvoll. Nährwerte werden aus dem Foto nicht abgeleitet.

Die drei neuen Berechnungsdateien liegen im lokalen Analytics-Projekt auf Basis von `b92686a20e4a9a1852d5e43c52d3e3b42f360e7b`. Dieser Arbeitsstand verwendet eine lokale Paketüberschreibung. Für einen unabhängigen Build braucht Edge noch den veröffentlichten Analytics-Stand mit festem Commit-Pin. Die Berechnungen laufen bei Bedarf. Bestehende Tagesergebnisse und deren Version bleiben unverändert.

## Typische Wege

### Werte aus einem WHOOP-Screenshot auf dem iPhone

Wähle zuerst den passenden Tag oder das Training. Tippe im Formular auf **WHOOP-Screenshot lesen** und wähle die vollständige Ansicht aus der Fotomediathek. Vergleiche Datum und Vorschlag mit dem Original. **Einsetzen** füllt die Felder aus. Du kannst sie korrigieren, bevor du auf **Speichern** tippst. Die App ordnet das Bild keinem Datum automatisch zu.

| Ansicht in WHOOP | Formular in Edge | Was erkannt werden kann |
|---|---|---|
| Gesundheit mit Altersanzeige und Skala | Gesundheit → 4 Wochen im Blick → Langzeitwerte | WHOOP Age und Alterungstempo |
| Schlafleistung mit den einzelnen Bestandteilen | Schlafplan → Schlafleistung und Schlafstress → WHOOP-Werte eintragen oder ändern | Hoher Schlafstress in Prozent |
| Aktivität mit beiden Belastungsanteilen | Abgeschlossenes Training → Kraft und Bewegung → Aus WHOOP übernehmen | Muskulär und Ausdauer, nur als vollständiges Paar mit zusammen 100 % |

Die Erkennung läuft lokal und kann bei einer anderen Anordnung oder schlecht lesbaren Zahlen scheitern. Die Handeingabe bleibt verfügbar. Im Tagesstress wechseln die Pfeile zwischen Kalendertagen. Die Balken zeigen Anteile an der ausdrücklich erfassten Zeit der gewählten Gruppe. Einzelne Messpunkte und Lücken werden zeitlich nicht aufgefüllt.

### Bedienwege im Vergleich

Ein Tipp zählt pro gewähltem Bedienelement ab der genannten Seite. Scrollen, Berechtigungen und Eingabeschritte sind separat. Vorbelegte Formulare wurden in den Referenz-Apps nicht abgeschickt.

| Einstieg | Weg | Tipps |
|---|---|---|
| WHOOP Startseite | Ring → Detail | 1 |
| WHOOP Startseite | Gesundheitsmonitor → Berichtsoption sichtbar | 1 und scrollen |
| WHOOP Startseite | Persönlichen Plan aufklappen → Meinen Plan ansehen | 2 |
| WHOOP Startseite | Hinzufügen → Aktivität wählen → Erholung | 3 |
| WHOOP Startseite | Aktivität → Menü | 2 |
| MCI Ernährung | Plus am Slot → zuletzt gegessen → Portion, abhängig vom Einführungsdialog | 2–3 |
| MCI Training | Plan optimieren → Einstieg in den geführten Zykluswechsel | 1 |
| Edge Heute | Wichtige Werte → Gesundheitsmonitor antippen → Wert wählen → Übernehmen | 3 |
| Edge Heute | Meine Woche → Vorwoche oder gewünschten Tag auswählen | 2 |
| Edge Meine Woche | Zonen 1–3 oder 4–5 → Minuten eintragen → Übernehmen | 2 und Eingabe |
| Edge Training | Übungsverlauf → Zeitraum wählen | 2 |
| Edge Live-Training | Supersatz anlegen → zweite Übung → Übernehmen | 3 |
| Edge Live-Training | Verfügbare Gewichte → Liste eintragen → Übernehmen | 2 und Eingabe |
| Edge Training | Woche planen → zwei Tage auswählen → Übernehmen | 4 |
| Edge geführter Satz | Zielzeile → Bereich → Übernehmen | 3 |
| Edge Ernährung | Von gestern übernehmen → Für heute hinzufügen | 2 |

## Wochenplan und Training in Edge

- **Meine Woche** liegt unter Heute am Muskelaufbauplan. Die Woche beginnt am lokalen Montag. Ein Häkchen steht für einen absolvierten Krafttag, eine Hantel für einen geplanten. Mehrere erfasste Krafttrainings mit demselben lokalen Startdatum zählen als ein Krafttag. Ein sonntags begonnenes und montags beendetes Training erscheint nach Abschluss in der Vorwoche. Das löst die Zählung der Krafttage. Die zugrunde liegenden Sitzungen bleiben getrennt.
- **Zielvergleich** nutzt tatsächlich gespeicherte Tagesziele. Tage vor der ersten Beobachtung bleiben ohne Zielvergleich. Ein unvollständiges Proteinprotokoll ist eine Untergrenze und kann einen Treffer belegen. Im Vorwochenmittel werden unvollständige Proteintage ausgelassen. Wasser stammt aus dem Journal. Die beiden Herzfrequenzbereiche haben separate, freiwillige Wochenziele. Ein Tag ohne vollständigen Zonensatz trägt keine Minuten bei. Die Zahl der verfügbaren Tage steht daneben.
- **Trainingsstatus** sitzt rechts am Kraftplan auf Heute und im Training. „Krank“ und „Im Urlaub“ pausieren nach Bestätigung die geführte Vorschau und den geführten Start. Der Grund bleibt auf dem Gerät. Vorlagen, laufende Einheiten, historische Daten und Wochenziele bleiben erhalten. Freies Training ist möglich. Der Kalender des Sechswochenzyklus läuft weiter.
- **Einheiten verschieben** liegt unter Training → Wochentag → Meine Woche. Eine geplante Einheit gedrückt halten und auf einen Tag ziehen oder die Einheit und dann den Zieltag antippen. „Übernehmen“ verschiebt den wiederkehrenden Termin. Bereits erfasste Aktivitäten bleiben an ihrem Datum. Ruhetage und Doppelbelegungen derselben Aktivitätsart sind gesperrt.
- **Trainingsphasen** unter Trainingsplan anpassen → Sechs Wochen ab heute. Woche 1 ist der Einstieg und Woche 6 die Entlastung. Pro Übung ist ein Arbeitssatz weniger vorgesehen, mindestens einer. Muskelkater und Wochenlimit können Übungen weiter einschränken. Automatische Steigerungen pausieren in diesen beiden Wochen. Nach 42 lokalen Kalendertagen gilt wieder das reguläre Volumen. Das ist eine frei wählbare Regel, keine aus Messwerten abgeleitete Empfehlung.
- **Supersätze** lassen sich ab zwei Übungen im laufenden Plan anlegen. Die aktive Übung beginnt die Gruppe. Nach dem Erfassen folgt die nächste offene Übung der Runde. Die Pause startet am Rundenende. Übungen mit erreichtem Satzziel werden im geführten Training übersprungen. Auflösen erhält die bereits erfassten Sätze.
- **Technik** öffnet sich beim Antippen des Übungsnamens mit Infosymbol in der Trainingsvorschau. Während des Trainings liegt die Anleitung bei den Übungsaktionen. Nur Übungen mit passender Anleitung bieten den Einstieg.
- **Eigene Übungen** öffnest du über das Plus in der Übungsauswahl beim Anlegen einer Vorlage oder im laufenden Training. Ein Hauptmuskel zählt im Wochenbudget voll, Nebenmuskeln zählen je einen halben Satz. Einseitige Übungen speichern links und rechts getrennt. Für das Wochenbudget zählt ein Paar einmal. Archivierte Übungen bleiben in Vorlagen und im Verlauf erhalten.
- **Verfügbare Gewichte** lassen sich mit Leerzeichen getrennt eingeben. Die Vorschau sortiert die Werte und entfernt Doppelungen. Eine leere Liste aktiviert nach Bestätigung wieder den Gewichtsschritt. Die automatische Steigerung setzt vergleichbare Sätze mit Anstrengungsangabe voraus und bleibt auf zehn Prozent begrenzt. Ist das bisherige Gewicht in der Liste nicht verfügbar, fragt Edge nach einem neuen Arbeitsgewicht. Eine direkte manuelle Eingabe bleibt möglich.
- **Übungsverlauf** erweitert den Zeitraum nur auf Abruf. Die Auswahl der Diagrammdauer hat keinen Einfluss auf die Datenbasis für Steigerungen. Private und laufende Einheiten bleiben im Diagramm ausgeblendet.

## Wie Edge Vergleiche bildet

- **Importierte Trainings** behalten Puls und Zonen aus dem WHOOP-Export. Eine zeitgleiche lokale Aufzeichnung ergänzt keine fremden Werte. Der 30-Tage-Vergleich kann Zone 0 separat in Minuten anzeigen, wenn Prozente für alle sechs Zonen und die Dauer vorliegen. Eine Restdauer wird nie als Zone 0 ausgelegt. Bei einer Änderung des Zeitfensters entfällt die alte Zuordnung.
- **Aktivitätsvergleich** unter Training → abgeschlossene Einheit → 30-Tage-Vergleich. Für jeden Wert siehst du die Anzahl passender früherer Messungen. Das Fenster beginnt 30 lokale Kalendertage vor dem Training und endet vor dessen Starttag. Einheiten mit anderer Sportart oder Aufzeichnungsquelle fallen aus dem Mittel. Meilensteine zählen abgeschlossene Einheiten der Sportart über alle Quellen bis einschließlich der gewählten Einheit.
- **Gesundheitsmonitor** unter Heute → Wichtige Werte. Für importierte Nachtwerte vergleicht Edge den aktuellen Wert mit mindestens 14 gültigen Messungen der vorherigen 28 Kalendertage. Der aktuelle Wert fließt nicht in seinen eigenen Bereich ein. Bei gleichbleibenden oder zu wenigen Werten bleibt die Einordnung aus. Der persönliche Bereich ist keine medizinische Referenz.
- **Labor** unter Gesundheit → Labor → Referenzbereiche und Verlauf. Der neueste Messwert bestimmt die Gruppe. Ein Tipp auf den Marker zeigt die Daten und Einheiten der früheren Messungen. Es gilt der Referenzbereich des jeweiligen Laborberichts.

## Bedienung und Gestaltung

- **Heute → Gewohnheiten** zeigt 30 lokale Tage für Wiegen und abgeschlossene Trainingstage. Jede Kachel öffnet den passenden Eintrag oder die Wochenübersicht. Die Flamme zählt aufeinanderfolgende Trainingstage bis heute, maximal 30+. Mehrere Trainings am selben Tag zählen einmal. Private Einheiten bleiben ausgeblendet. Gespeicherte Layouts können die Kacheln unter „Heute anpassen“ hinzufügen.
- **Heute → Eintragen** öffnet die Lebensmittelsuche. Der Kreis-Pfeil neben einer Mahlzeit öffnet den Verlauf für diesen Slot. Das Plus öffnet die Eingabe. Frühere Mahlzeiten lassen sich über die Monatsansicht auch außerhalb der laufenden Woche ansehen.
- **Training → Aktiv** öffnet die Statuswahl. Bei großer Schrift steht sie in der Trainingskarte. Ein ausdrücklich geplanter Ruhetag zeigt eine Mondgrafik und eine Vorschau der nächsten Einheit.
- **Statistiken** zeigt Zeitreihen für Training, Ernährung und Cardio. Jede Reihe verwendet dieselbe Quelle wie die konfigurierbaren Diagramme auf Heute.

- **Kalender** auf Heute, im Training, in Ernährung, in „Meine Woche“ und auf den Tagesdetails. Die Woche bleibt beim Scrollen unter der Überschrift stehen. Ganz oben erneut nach unten ziehen oder das Datum antippen, um den Monat zu öffnen. Seitlich wischen oder mit den Pfeilen blättern. Beim ersten Wischen nach oben im Seiteninhalt klappt der Monat wieder ein. Im Querformat lässt sich bei wenig Platz innerhalb des Monats bis zur letzten Woche scrollen. Auf „Heute“ lädt der Kreispfeil neben dem Datum die Daten neu. In den Messwertansichten sind nur verfügbare Tage auswählbar. Ein Haken ersetzt die Tageszahl bei einer abgeschlossenen öffentlichen Aktivität. In der Ernährung steht er für einen Tag mit mindestens einem Mahlzeiteneintrag. Der ausgewählte Tag kehrt die Hakenfarbe um. Die Punkte darunter zeigen Aktivitätsarten und geplante Termine an.
- **Heute** zeigt Schlaf, Erholung und Belastung in einem freistehenden Ring mit drei Spuren. Jede Spur und ihre Zeile öffnen die zugehörigen Details. Die Detailseiten zeigen einen einzelnen Ring und oben einen blauen, grünen oder orangen Verlauf. Bei erhöhtem Kontrast bleibt der Hintergrund einfarbig. Heute anpassen am Seitenende ändert die Auswahl und Reihenfolge erst nach Übernehmen. Das Ausblenden löscht keine Daten.
- **Gesundheit → 4 Wochen im Blick** zeigt vier Siebentageszeiträume bis gestern. Bearbeiten legt Auswahl und Reihenfolge fest. Mittelwerte geben die Zahl der Tage mit Messung an. Ein Vergleich setzt zwei vollständige Zeiträume ohne Wechsel der Berechnung voraus.
- **Heute → Werte vergleichen** und **Gesundheit → Werte vergleichen** öffnen dasselbe Diagrammpaar für 7, 30 oder 90 lokale Kalendertage. Die Beschriftung wählt die Reihe. Der Zeiger und die Tagestasten stellen für beide Kurven denselben Tag ein. Die Skalen sind unabhängig. Lücken sind keine Nullwerte. Die Suche findet „VO₂max“ auch mit „vo2“. Bei Trainingspuls und VO₂max zählt pro lokalem Starttag die letzte abgeschlossene, nicht private Einheit mit gültigem Wert. Die Werte können aus unterschiedlichen Einheiten stammen.
- **Schlaffenster** zeigt den Zeitraum zwischen Schlafbeginn und Aufwachen einschließlich Wachphasen. Die Schlafregelmäßigkeit vergleicht jeweils zwei aufeinanderfolgende Nächte anhand des gespeicherten SRI von −100 bis 100. Ein fehlender oder veralteter Vergleich bleibt leer. Die Zahl ist kein WHOOP-Schlafscore.
- **Heute → Jahresrückblick** zeigt Jahreswerte und Kalender. Serien zählen aufeinanderfolgende lokale Tage mit entsprechendem Eintrag. Fehlende Tage unterbrechen die Serie. Die Vorschau zeigt vor dem Öffnen des Systemdialogs genau den ausgewählten Text.
- **Meine Woche → Mobility-Routine öffnen → Beweglichkeitscheck** lässt dich fünf Bewegungen ausprobieren. Eingeschränkte und übersprungene Bewegungen entfallen nach deiner Bestätigung. Die angezeigte Zeit passt sich an. Die Auswahl gilt für diese Routine und bleibt nach dem Verlassen nicht gespeichert.
- **Training → Gespeicherte Einheiten** trennt Vorlagen, Tageskarten und Entwürfe. **Heute → Einheit ansehen → Trainingsplan anpassen** öffnet die Planung. Die letzte bestätigte Umstellung lässt sich zurücknehmen.
- **Ernährung → Woche** öffnet „Aufnahme & Verbrauch“, „Eiweiß & Belastung“ oder „Gewicht & Energieaufnahme“ am gestrigen Tag. Die gespeicherte Auswahl bleibt erhalten, bis du einen Wert wechselst. Für Nahrung zählen abgeschlossene Tage mit einem Eintrag ab 17 Uhr und lückenlosen Angaben zu Energie und zum gewählten Nährstoff. Ein fehlender Eiweißwert lässt zum Beispiel die protokollierten Kalorien unberührt. Die Wassermenge stammt unabhängig davon aus dem Journal.
- **Ernährung → Ziele → Kalorien im Rückblick** erscheint bei automatischen Aufbauzielen und einem Erwachsenenprofil. Dieselbe Rechenregel erhält die drei Wochen vor den letzten sieben abgeschlossenen Tagen. Die Folgewoche geht allein in den Vergleich ein. Pro Woche zählen mindestens sechs vollständige Ernährungstage. Das Gewichtsmittel braucht jeweils vier Tage mit Journalgewicht. Ein fehlender Wert erscheint als „—“. Nachträge können die rückblickende Berechnung verändern. Sie ist kein gespeichertes historisches Ziel und belegt keine Ursache der Gewichtsänderung.
- **Ernährung → Mahlzeit eintragen** bietet Rezepte, eigene Lebensmittel, Kamera und Verlauf. Bildvorschläge werden lokal auf dem iPhone erzeugt. Bei „50 g Müsli und 150 ml Milch“ öffnet „Mengen prüfen“ eine Vorschau. Die Bestätigung speichert beide Zutaten gemeinsam. Nur bei eindeutig passendem Namen und gleicher Einheit stammen Nährwerte aus eigenen Lebensmitteln oder Rezepten. Die Kamera übernimmt keine Energie- oder Nährstoffschätzung. Der Systemtastatur steht das Diktat gemäß ihren Geräteeinstellungen zur Verfügung.

### iOS-Prüfung

Referenz sind die lokalen MCI-Aufnahmen von Startseite, Training, Ernährung, Statistik und laufender Einheit. Edge verwendet eigene Zeichnungen, Übungsmodelle, Manrope, dunkle Verlaufskarten und eine schwebende Leiste mit vier Symbolen. Die Beschriftungen stehen für Screenreader und langes Drücken bereit. Geführte Hilfetouren behalten ihre fünf bisherigen Ziele. Eine gespeicherte Wahl für Hell, Dunkel oder System hat Vorrang. Ohne gespeicherte Wahl startet die App dunkel.

Der folgende lokale Test öffnet die vier Hauptseiten, Schlaf, Gesundheit, Mahlzeiteneingabe, Rezepte, Wertevergleich und Messwertsuche mit synthetischen Testdaten. Er prüft Navigation, Tippflächen und Layout in Hell und Dunkel sowie bei doppelter Schrift. Auf macOS schreibt er zusätzlich Bilder in den angegebenen Ausgabeordner.

```sh
EDGE_APPLE_CAPTURE="$(mktemp -d)" ./tool/flutter-local test --no-pub -j1 tool/apple_screens_test.dart
```

Der Widget-Test erfasst die Flutter-Darstellung. Für die Abnahme auf einem iPhone bleiben die tatsächliche UIKit-Darstellung, Transparenz reduzieren, VoiceOver, Kamerafreigabe und kurze Tippgesten im Scrollbereich zu prüfen.

## Verbleibende Aufgaben

1. **Messqualität · L.** Unabhängige Referenzdaten für Alterung, Tagesstress, Schlafleistung, Muskelbelastung, Maximalkraft und Trainingsplanung. Die nachfolgenden Prüfwerkzeuge decken einen Teil davon ab.
2. **Live-Aufzeichnung · L.** Wechsel zwischen Aktivitäten auf dem iPhone mit echtem Band und GPS prüfen. Ein Datensatz darf keine fremden Pulsintervalle enthalten.
3. **Übungsbibliothek · L.** Weitere geprüfte Anleitungen und Modelle außerhalb der 19 Grundübungen ergänzen.
4. **Tagesstress und Belastung · L.** Für den Tagesverlauf und die Muskelbelastung fehlen unabhängige Referenzdaten. Bewegte optische Pulsmessungen und nächtliche RR-Werte sind dafür nicht austauschbar.
5. **Erfassung · L.** Bilderkennung auf echten Lebensmitteln gegen gewogene Portionen bewerten. Externe Korrekturen bleiben beim Nutzer.

### Was nach einem Update erscheint

- Unter **Heute → Heute anpassen** lassen sich die Diagramme wählen. Bestehende Layouts bleiben erhalten.
- Unter **Schlaf → Schlafleistung und Defizit** stehen beide importierten Reihen nebeneinander. Neu eingelesene Puls- und Phasenfelder benötigen einen passenden Export. Bereits gespeicherte Trainingseinträge werden durch erneuten Import vor Änderungen geschützt.
- Unter **Gesundheit → Langzeitgesundheit → Langzeitwerte** liegen freiwillige Einträge. Sie ändern weder Profilalter noch Pulsschwellen. Gespeichert werden sie mit dem Journal.
- In der **Trainingsleiste** kann man eine Einheit pausieren und später fortsetzen. Die Sicherung enthält keine laufenden Entwürfe.

### Messqualität prüfen

[Analytics für Edge](https://github.com/Tomadm21/analytics/tree/8f5195358d51ab1399e3901e56a23cb16cbb839f) bündelt die zusätzlichen Berechnungen in `package:openstrap_analytics/edge.dart`. Das Paket und die Sperrdatei verweisen auf denselben Commit. Der Zweig `pulshain/night-quality-v142` enthält auch die bisherigen zusätzlichen Auswertungen aus `edge-estimates`.

Ab Version 142 beginnt und endet ein aus dem Puls erkanntes Schlaffenster an gültigen Messungen. Die Glättung berücksichtigt den zeitlichen Abstand der Messungen. Ein erhöhter Puls bei ruhigem Handgelenk zählt seltener als Wachphase. Bei niedrigem Nachtpuls prüft die Berechnung zuvor verworfene RR-Intervalle für die HRV erneut. Manuell gesetzte Zeitgrenzen bleiben erhalten. Ab Version 143 kann eine später beginnende und später endende bewegungsbasierte Erkennung eine längere Pulsschätzung ersetzen, wenn beide Zeiträume überlappen und alle Sekunden der früheren Aufzeichnung vorliegen. Nur Tage mit noch verfügbaren Rohdaten lassen sich neu berechnen.

| Auswertung | Was sich prüfen lässt | Was für einen echten Qualitätsvergleich fehlt |
|---|---|---|
| Stress | Baevsky-Index für vollständige Fünfminutenfenster in Ruhe. Messlücken, Bewegung und Trainingszeiten schränken die Abdeckung ein. Das ungeklärte Rohbyte für die Schrittfrequenz bleibt außen vor. | Zeitgleiche Referenzintervalle mit dokumentierter Aktivität. WHOOP 0–3 und Baevsky haben verschiedene Skalen. |
| Schlafleistung | Geometrisches Mittel aus Bedarfsdeckung, Effizienz, Übereinstimmung mit der Vornacht und Anteil ohne hohen Stress. Ohne alle vier Beiträge entfällt die Schätzung. | Mehrere identische Nachtfenster und unabhängige Schlafmessungen. |
| Kraft | Relative Last gegenüber dem Median früherer Einheiten. Die Aufteilung braucht mindestens drei passende, frühere Trainings mit WHOOP-Angaben. | Ein unabhängiger Prüfsatz nach der persönlichen Kalibrierung. Die Abweichung innerhalb der Kalibrierung ist kein Prognosefehler. |
| PhenoAge | Formel und Einheiten nach Levine et al. mit neun Laborwerten und Alter bei der Entnahme. | Eine gemeinsame Zielgröße mit WHOOP Age. Beides sind unterschiedliche Modelle. |
| Foto und Ernährung | Portionsgewicht über eine gewogene Referenz bei gleicher Dicke und Dichte. Barcode und eigene Lebensmittel lassen sich mit denselben Angaben je 100 g prüfen. | Gewogene Testportionen mit unabhängig dokumentiertem Nährwert und MCI-Ergebnis. |

Für die Abdeckung der Ruhefenster verwendet [band_replay_test.dart](../tool/band_replay_test.dart) dieselbe Datenbankabfrage und Auswertung wie der Stressverlauf. Der Test öffnet die Kopie schreibgeschützt. Er zählt Zeitfenster mit mindestens einem Datensatz des Hauptbands sowie Zeitfenster mit einer Schätzung. Die Quote beschreibt die Verfügbarkeit.

```sh
./tool/flutter-local test --no-pub -j1 --dart-define=EDGE_BAND_COPY=/pfad/zur/offline-kopie.db tool/band_replay_test.dart
```

Der lokale Vergleich in [whoop_agreement.py](../tool/whoop_agreement.py) liest eine offline vorliegende SQLite-Kopie im Lesemodus. Er verknüpft WHOOP-Exportwerte aus `whoop_context` nach lokalem Datum mit vollständig berechneten, finalisierten Bandtagen derselben gestempelten Algorithmusversion. Unbekannte Geräte und Quellen, fremde Berechnungen, unvollständige und übersprungene Tage bleiben außen vor. Keine Serververbindung. Keine Tagesdaten im Ergebnis.

```sh
python3 -B -m unittest tool.test_whoop_agreement
python3 -B tool/whoop_agreement.py /pfad/zur/offline-kopie.db
```

- **Ausgabe** umfasst Paarzahl, verfügbare Werte pro Seite, Mittelwert und Median der absoluten Differenzen sowie mittlere gerichtete Abweichung Edge minus WHOOP. Die Gruppen bleiben nach Gerät und Algorithmusversion getrennt. Ohne Paare bleibt das Ergebnis leer.
- **Abdeckung** unter `reference_coverage` zählt je Messgröße alle gültigen WHOOP-Exporttage. Sie werden getrennt nach Tagen mit Vergleichspaar, Tagen mit fehlendem Edge-Wert und Tagen ohne geeignete Edge-Berechnung ausgewiesen. Letztere können vor Beginn der Aufzeichnung liegen. Sie lassen sich keiner Gerätefamilie oder Algorithmusversion zuordnen.
- **Automatische Schlaffenster** werden getrennt für die reguläre Erkennung (`automatic_sleep_windows`) und die Erkennung anhand des Pulses (`hr_fallback_sleep_windows`) ausgewertet. Für Beginn und Ende stehen jeweils die mittlere Abweichung (Pulshain minus WHOOP) und der mittlere absolute Unterschied in Sekunden im Bericht. So heben sich zu frühe und zu späte Zeiten beim absoluten Unterschied nicht auf. Die Überlappung entspricht dem Verhältnis von Schnittmenge zu Vereinigungsmenge. Ein manueller Zeitraum oder eine fehlende Grenze schließt das Paar aus. Getrennte Intervalle zählen als null Prozent Überlappung.
- **Veränderung zum Vortag** steht je Messgröße unter `daily_changes`. Nur zwei direkt aufeinanderfolgende Kalendertage mit gültigen Wertepaaren derselben Gerätefamilie und Algorithmusversion bilden ein Intervall. Gleiche Richtung, Gegenrichtung, beidseitiger Stillstand und einseitiger Stillstand werden getrennt gezählt. Der mittlere absolute Unterschied der Tagesänderungen ergänzt den Vergleich der Werte. Ein gleichbleibender Abstand von fünf Punkten ergibt beispielsweise fünf Punkte Abweichung im Niveau und null Punkte bei der Veränderung.
- **Vergleichsgrenzen** sind unterschiedliche Tagesfenster, überlappende Kalibrierungshistorien und verschiedene Definitionen von Erholung und Belastung. Das Datum allein beweist kein identisches Schlaf- oder Aktivitätsfenster. Stress 0–3 und Nachtstress 0–100, SpO₂ und Abfallindex sowie Schlafleistung und Effizienz sind keine austauschbaren Paare.
- **Echte Validierung** verlangt unabhängig erhobene Referenzen, vorab definierte Toleranzen und getrennte Kalibrierungs- und Prüftage. Ruhepuls und RMSSD mit zeitgleichen Referenzintervallen, Schlafphasen mit annotierten Nächten und Belastung mit standardisierten Einheiten prüfen. Ausfälle und Abdeckung neben dem Fehler ausweisen.
- **Kraftplanung** lässt sich mit [strength_replay.dart](../tool/strength_replay.dart) auf einer lokalen Datenbankkopie rückblickend prüfen. Für jede Übung vergleicht der Test die Empfehlung mit dem ersten tatsächlich protokollierten Satz der nächsten Einheit. Als Vergleich dient die unveränderte Wiederholung des letzten Satzes. Gezählt werden exakte Treffer bei Gewicht und Wiederholungen, getrennt für zwei und drei geplante Sätze im Bereich 8–12 mit den Gewichtsschritten des Katalogs. Frühere Einstellungen, Tagesform und Geräteauswahl sind unbekannt. Die Szenarien rekonstruieren daher keine individuelle historische Empfehlung. Der Vergleich lässt private und laufende Einheiten aus. Er verwirft Übergänge mit Zeitüberschneidung oder über 28 Tagen Abstand. Ein Treffer belegt keine bessere Trainingswirkung. Die Ausgabe enthält nur Summen und keine Namen, Gewichte, Tagesdaten oder Notizen.

~~~sh
./tool/flutter-local test --no-pub -j1 tool/strength_replay_test.dart
./tool/flutter-local test --no-pub -j1 --dart-define=EDGE_STRENGTH_COPY=/pfad/zur/offline-kopie.db tool/strength_replay_test.dart
~~~

- **Ernährung** mit gewogenen Portionen, vollständigen Tagen und späterem Gewichtsverlauf prüfen. Trainingsverbrauch, Gesamtverbrauch und Aufnahme getrennt halten. Für Trendvergleiche keine späteren Gewichte in frühere Empfehlungen einspeisen.
- **Aussagekraft** Die Tests prüfen Rechenwege und den Umgang mit Datenlücken. Ein einzelnes Wertepaar erlaubt keine Aussage zur Gleichwertigkeit. Persönliche Ergebnisse bleiben außerhalb des Projekts.

## Herstellerquellen

[WHOOP-Mitgliedschaften und Geräte](https://www.whoop.com/us/en/membership/) · [Funktionen nach Tarif](https://www.whoop.com/us/en/thelocker/which-membership-is-right-for-you/) · [Strength Trainer](https://support.whoop.com/s/article/Track-Muscular-Load-with-Strength-Trainer?language=en_US) · [Coach](https://support.whoop.com/s/article/How-to-Use-the-AI-Powered-WHOOP-Coach?language=en_US) · [Journal](https://support.whoop.com/s/article/WHOOP-Journal-Overview?language=en_US) · [Wochenziele](https://support.whoop.com/s/article/Your-First-30-Days-Coaching-Moments?language=en_US) · [Zyklus](https://support.whoop.com/s/article/Menstrual-Cycle-Coaching?language=en_US) · [MCI im deutschen App Store](https://apps.apple.com/de/app/mci-personal-training-ai/id1645679272) · [MCI](https://mcisolutions.de/)
