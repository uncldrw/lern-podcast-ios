# Lern-Podcast (iOS)

iPhone-App zum Podcast-Vertoner. Sie lädt die vertonten Kapitel einmal über das WLAN vom Mac und spielt sie danach komplett offline ab.

- Mitlaufendes Manuskript wie die Lyrics in Apple Music: der aktuelle Beitrag ist hervorgehoben, jeder Satz steht in einer eigenen Zeile, der aktuelle ist hell, die Ansicht scrollt mit. Tippen auf eine Zeile springt genau dorthin. Schriftgröße oben rechts in fünf festen Stufen.
- Player: Play in der Mitte, daneben ±5 s, dann ±15 s, außen Kapitel zurück/vor.
- Tempo-Regler von 0,5× bis 2,5× (Tonhöhe bleibt gleich), Tippen auf die Zahl setzt auf 1,0× zurück.
- Position pro Kapitel wird gespeichert. Springt man in ein anderes Kapitel und wieder zurück, geht es am Anfang der Zeile weiter, an der man war.
- Am Kapitelende geht es automatisch mit dem nächsten weiter.
- Sperrbildschirm und Kontrollzentrum: Play/Pause, ±15 s, Kapitel vor/zurück, Spulen, Tempo. Läuft auch im Hintergrund.

## Kapitel aufs iPhone holen

1. Am Mac den Podcast-Vertoner öffnen, oben auf „iPhone“ und den Schalter einschalten.
2. In der App oben rechts auf die Pfeile tippen und die angezeigte Adresse eintragen, z. B. `192.168.178.20:47822` (Port darf fehlen).
3. „Synchronisieren“. Beim ersten Mal fragt iOS nach dem Zugriff aufs lokale Netzwerk: erlauben.

Die App ist ein reiner Player: Erstellt, vertont und verwaltet wird alles am Mac. „Synchronisieren“ holt alle Versionen (z. B. v2, v3, v4), die am Mac Audio haben. Geladen wird nur, was fehlt oder sich wirklich geändert hat: Ändert sich nur die Versionsmarke `?v=`, vergleicht die App die SHA-256 aus dem optionalen Feld `hash` (sonst die Dateigröße per HEAD) und überspringt identische Dateien. „Neu laden“ im Sync-Fenster holt eine Version komplett neu. Eine Version, die es am Mac nicht mehr gibt, bleibt auf dem iPhone. Die Startseite ist eine native Liste, jede Version ein aufklappbarer Abschnitt. Der Player öffnet sich per Navigation (Zurück-Button oder vom linken Rand wischen). Der Mini-Player unten hat ±15 s, Play/Pause und nächstes Kapitel; das Fadenkreuz oben links springt in der Liste zum laufenden Kapitel. Lange Sätze werden im Manuskript an Satzzeichen in kürzere Zeilen geteilt; die aktuelle Zeile wandert immer nach oben. Abgleich über `GET /api/podcasts`; ältere Vertoner ohne diesen Endpunkt werden über `/api/scripts` als eine Version geladen.

## Aufs eigene iPhone installieren (kostenlose Apple-ID)

Einmalig:

1. `LernPodcast.xcodeproj` in Xcode öffnen.
2. Xcode › Einstellungen › Accounts › „+“ › Apple Account, mit deiner Apple-ID anmelden.
3. Links in der Projektnavigation „LernPodcast“ anklicken, Target „LernPodcast“, Reiter „Signing & Capabilities“.
4. „Automatically manage signing“ an lassen, bei „Team“ deinen Namen mit „(Personal Team)“ wählen.
5. Falls Xcode meldet, die Bundle-ID sei vergeben: bei „Bundle Identifier“ etwas Eigenes eintragen, z. B. `de.deinname.LernPodcast`.
6. iPhone per Kabel an den Mac, entsperren, „Diesem Computer vertrauen“ bestätigen.
7. Auf dem iPhone: Einstellungen › Datenschutz & Sicherheit › Entwicklermodus einschalten, iPhone neu starten, nach dem Neustart „Einschalten“ bestätigen. (Der Punkt erscheint erst, nachdem das iPhone einmal mit Xcode verbunden war.)

Installieren:

8. In Xcode oben in der Leiste als Ziel dein iPhone wählen (statt eines Simulators).
9. ⌘R drücken. Beim ersten Mal kann der Mac nach dem Schlüsselbund-Passwort fragen: „Immer erlauben“.
10. Startet die App nicht, sondern meldet „Nicht vertrauenswürdiger Entwickler“: auf dem iPhone Einstellungen › Allgemein › VPN & Geräteverwaltung › deine Apple-ID › „Vertrauen“. Danach die App antippen.

Gut zu wissen:

- Mit einer kostenlosen Apple-ID läuft die Signatur nach 7 Tagen ab, dann startet die App nicht mehr. Einfach iPhone anschließen und in Xcode erneut ⌘R. Geladene Kapitel und gespeicherte Positionen bleiben dabei erhalten.
- Nach der ersten Installation geht das auch ohne Kabel: Xcode › Window › Devices and Simulators › iPhone › „Connect via network“.
- Findet die App den Mac nicht: beide im selben WLAN? Freigabe am Mac an? In den iPhone-Einstellungen › Apps › Lern-Podcast „Lokales Netzwerk“ an? Die macOS-Firewall muss eingehende Verbindungen für den Podcast-Vertoner erlauben.

## Technik

- SwiftUI, iOS 18+, keine Abhängigkeiten. Neue Dateien im Ordner `LernPodcast/` landen automatisch im Projekt.
- Holt `/api/scripts`, `/audio/<id>.wav` und `/audio/<id>.json` von der WLAN-Freigabe des Podcast-Vertoners (Port 47822). Die `?v=`-Version der Audio-URL entscheidet, ob ein Kapitel neu geladen wird.
- Daten liegen in `Dokumente/Kapitel` der App, Positionen und Einstellungen in den UserDefaults.
- `Library.swift` Sync und Speicher, `Player.swift` AVPlayer, Sperrbildschirm, Positionen, `Lyrics.swift` Zeitmarken und Satzaufteilung (wie im Mac-Player), `PlayerView.swift` Player und Manuskript.
