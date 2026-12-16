# pwman

Schließfach für iPhone

Ein nativer deutschsprachiger Passwortmanager ab iOS 17. Du kannst Zugänge suchen, als Favoriten markieren und Passwörter mit 12 bis 64 Zeichen generieren. Die App arbeitet offline. Sie benötigt weder ein Konto noch einen Server.

## Auf dem iPhone installieren

1. Entpacke das Projekt auf einem Mac mit Xcode 16 oder neuer. Öffne **Schliessfach.xcodeproj**.
2. Wähle das Target **Schliessfach**. Wähle unter **Signing & Capabilities** dein Apple-Team, aktiviere die automatische Signierung und ersetze die mitgelieferte Bundle-ID durch deine eigene eindeutige ID.
3. Verbinde dein iPhone mit dem Mac, aktiviere bei Bedarf den Entwicklermodus auf dem iPhone und wähle es in Xcode als Ziel. Starte die App mit **Product → Run**.
4. Richte auf dem iPhone einen Gerätecode ein. Beim ersten Öffnen legt die App nach der Systemauthentifizierung einen leeren Tresor an.

Für TestFlight brauchst du eine Mitgliedschaft im Apple Developer Program und einen App-Eintrag für die Bundle-ID in App Store Connect. Wähle ein generisches iOS-Gerät als Ziel, dann **Product → Archive** und im Organizer **Distribute App → App Store Connect**. Nach der Verarbeitung kannst du den Build in TestFlight zuweisen.

## Daten und Wiederherstellung

Der Tresor liegt als AES-256-GCM-Datei im geschützten App-Verzeichnis. Jeder Schreibvorgang verwendet einen frischen Nonce und ersetzt die Datei atomar. Titel, Benutzernamen, Websites und Notizen sind mitverschlüsselt. Der zufällige Geräteschlüssel liegt im iOS-Schlüsselbund mit `WhenPasscodeSetThisDeviceOnly` und `userPresence`. Bei jedem Öffnen fragt die App nach der iOS-Geräteauthentifizierung. Wer deinen Gerätecode kennt, kann deinen Tresor öffnen.

Beim Wechsel in den Hintergrund verwirft die App die geöffnete Sitzung und ungesicherte Entwürfe. Der App-Umschalter bekommt beim Verlassen eine Abdeckung. Kopierte Passwörter und Wiederherstellungsschlüssel laufen nach 30 Sekunden in der lokalen Zwischenablage ab. Eine andere App kann zuvor eingefügte Inhalte behalten.

**Sichere vor einem Gerätewechsel, dem Löschen der App oder dem Entfernen des Gerätecodes ein verschlüsseltes Backup.** Der Geräteschlüssel ist an dieses iPhone gebunden und der Tresor ist vom automatischen Gerätebackup ausgenommen. Unter **Tresoroptionen → Backup verwalten → Backup vorbereiten** erhältst du für jeden Export einen eigenen Wiederherstellungsschlüssel. Bewahre ihn getrennt von der Backupdatei auf. Auf dem Zielgerät öffnest du den neuen Tresor, gibst den Schlüssel unter **Wiederherstellen** ein und wählst die Datei aus. Der Import ergänzt neue IDs und behält bei vorhandenen IDs die lokale Version. Bei einem falschen Schlüssel oder einer beschädigten Datei wird der Import verworfen.

## Prüfen

Auf einem Mac im Projektverzeichnis:

```sh
swift test
xcodebuild -project Schliessfach.xcodeproj -scheme Schliessfach -configuration Debug -destination 'generic/platform=iOS Simulator' build
```

Der beiliegende GitHub-Actions-Workflow führt diese Prüfungen sowie einen Start auf einem iPhone-Simulator und einen unsignierten Release-Archivbuild für iPhone aus, wenn der Projektinhalt im Stamm eines Repositorys liegt. Bei Erfolg lässt sich die gebaute Simulator-App als Actions-Artefakt herunterladen.

**Gerätetest mit Beispieldaten:** Lege einen Testzugang an, generiere ein Passwort und sperre die App über das Menü. Brich das Entsperren einmal ab und öffne dann den Tresor erneut. Prüfe den App-Umschalter mit einem angezeigten Passwort und einem offenen Editor. Teste Face ID beziehungsweise Touch ID und den Gerätecode. Sichere ein Backup, importiere es auf einem zweiten Testgerät und vergleiche die Felder. Wiederhole den Import und prüfe, dass keine Duplikate entstehen. Versuche anschließend einen Import mit einem falschen Schlüssel.

Die erste Version bietet manuelles Kopieren und Einfügen. Eine systemweite AutoFill-Erweiterung und laufende Synchronisation gehören nicht zum Funktionsumfang. Ein unabhängiges Sicherheitsaudit steht aus.
