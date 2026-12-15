# Anfahrtskarte

Android-App für die ambulante Pflege: Für jeden Klienten werden Parkplatz, Eingang, Fotos und Hinweise festgehalten. Die App navigiert mit Sprachansagen zum Parkplatz und führt danach zu Fuß bis zur richtigen Tür.

Alle Daten (Klienten, Fotos) bleiben nur im privaten Speicher der App auf dem Handy. Es gibt keinen Server und kein Konto.

## Funktionen

- Klientenliste mit Suche und den Filtern „Neu“ und „Unvollständig“
- Parkplatz und Eingang per GPS („Hier stehe ich“) oder auf der Karte setzen. Auf der Karte kann man nach einer Adresse suchen oder Koordinaten bzw. einen Google-Maps-Link einfügen.
- „Hier stehe ich + Foto“: Punkt per GPS setzen und gleich die Stelle fotografieren
- Weg vom Parkplatz zur Tür aufzeichnen, mit Fotostellen und kurzen Hinweisen („Hier links durch das Tor“)
- Fotos mit der Kamera oder aus der Galerie, jeweils mit Art (Hausansicht, Weg, Eingang, Klingel …)
- Klingel, Etage, Aufzug, Schlüssel, Code der Schlüsselbox (wird verdeckt angezeigt), Hinweise
- Eigene Navigation:
  - Autofahrt zum Parkplatz mit Abbiegehinweisen, deutschen Sprachansagen, Ankunftszeit und Neuberechnung, wenn man abweicht
  - Am Parkplatz Wechsel auf Fußweg zum Eingang. Gibt es einen aufgezeichneten Weg, führt die App genau diesen entlang und zeigt an jeder Fotostelle das Foto mit Ansage.
  - Am Eingang: Klingel, Etage, Schlüssel und Code auf einen Blick
  - Läuft weiter, wenn der Bildschirm aus ist (Benachrichtigung „Navigation läuft“)
- Alternativ: mit Google Maps fahren
- **Tourenplaner**: Patienten nach Ort auswählen und in der Reihenfolge antippen, per Griff verschieben, als Stammtour speichern. „Tour starten“ führt zum ersten Patienten; an der Tür bringt „Fertig – weiter“ zum nächsten, mit angesagter Ankunftszeit. Überspringen ist möglich. Während der Navigation sperrt sich die App nicht.
- **Abgleich mit dem NAS**: Klienten und Fotos werden mit AES-256-GCM verschlüsselt per SMB (Android: smbj) auf dem NAS abgelegt (`<Freigabe>/arrivo/`); FTP geht auch, wird aber z. B. von der WD My Cloud nur für Benutzer mit Zugriff auf alle Freigaben erlaubt und automatisch auf andere Handys geholt: beim Öffnen, nach Änderungen und alle 5 Minuten, nur wenn das NAS erreichbar ist. Der Teamschlüssel wird per QR-Code übertragen. Bei gleichzeitigen Änderungen gewinnt die neuere. Tests: `flutter test --run-skipped test/abgleich_test.dart` (FTP-Testserver auf Port 2121) und `cd android && ./gradlew :app:testDebugUnitTest` (Samba-Testserver auf Port 4450).

## Dienste

| Zweck | Dienst |
|---|---|
| Karte | OpenStreetMap-Kacheln (tile.openstreetmap.org) |
| Route Auto und zu Fuß | OSRM-Server der FOSSGIS (routing.openstreetmap.de) |
| Adresssuche | Nominatim (nominatim.openstreetmap.org) |

Diese Dienste sind kostenlos und für geringe, private Nutzung gedacht. Für eine App mit vielen Nutzern braucht man eigene Server oder einen bezahlten Anbieter.

## Bauen

```bash
flutter pub get
flutter test
flutter build apk --release --split-per-abi
```

Die APK für aktuelle Handys liegt danach unter `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`.

## Bekannte Grenzen

- Keine Stauinfos, keine Spurempfehlungen
- Ohne Internet gibt es keine Karte und keine Route
- Signiert mit einem Test-Schlüssel, nur zum direkten Installieren gedacht, nicht für den Play Store

## Arbeitszeit

Auf der Startseite: „Dienst beginnen“, „Pause“/„Weiter“ und „Beenden“. Während des Dienstes
zählt Arrivo per GPS die **gefahrenen** Kilometer (unter ca. 11 km/h, also zu Fuß, zählt nichts).
Die Monatsübersicht (Kalender-Symbol oder Tippen auf die Dienst-Karte) zeigt Stunden und Kilometer;
Dienste lassen sich korrigieren oder nachtragen. Export über das Download-Symbol als PDF
(mit Unterschriftszeilen) oder CSV für Excel. Die Daten bleiben nur auf dem Handy (`zeit.json`)
und werden nicht mit dem NAS abgeglichen.
