# Arrivo – Hinweise für Claude

Arrivo (Ordner `anfahrt_app/`) ist eine private Android-App (Flutter). Sie hilft
Pflegekräften im ambulanten Dienst, neue Klienten zu finden: Parkplatz, Eingang,
Fußweg mit Fotostellen, Tourenplanung, Navigation, Arbeitszeit. Entwickelt wird sie
von einem einzelnen Nutzer (kein Programmierer) für seine Frau und deren Kolleginnen.

Die Arbeit liegt auf dem Branch `claude/practical-hawking-xuupcw` (noch nicht in
`main`). Ein neuer Branch für weitere Arbeit startet von dort:
`git fetch origin claude/practical-hawking-xuupcw && git checkout -b <neu> FETCH_HEAD`.

## Mit dem Nutzer

- Immer auf **Deutsch** antworten, einfach und ohne Fachchinesisch, Schritt für Schritt.
- Er testet auf echten Handys und schickt Screenshots. Fertige APKs bekommt er per
  Datei (SendUserFile); er legt sie selbst mit der App „Material Files“ auf sein NAS.
- **Nichts, was Geld kostet** (kein Mietserver, keine kostenpflichtigen Dienste/Keys).
- **Datenschutz:** Klientendaten bleiben auf den Handys bzw. verschlüsselt auf seinem
  NAS. Keine Diagnosen in der App. Nachnamen sind gewünscht. Persönliche Daten nie an
  fremde Dienste schicken. Passwörter/QR-Codes nie im Chat wiederholen oder erbitten
  (das NAS-Passwort war einmal auf einem Screenshot – er soll es ändern).
- Die offizielle App des Pflegedienstes heißt „MD Care Control“; Arrivo ist bewusst
  eigenständig und übernimmt keine Daten daraus.

## Werkzeuge & Bauen

Flutter 3.50.3 / Dart 3.14, Android-SDK unter `/opt/dev/android`, JDK 21, AGP 9.3 mit
eingebautem Kotlin. Material kommt aus `package:material_ui/material_ui.dart`
(nicht `package:flutter/material.dart`).

```bash
export ANDROID_HOME=/opt/dev/android PATH=/opt/dev/android/cmdline-tools/latest/bin:/opt/dev/flutter/bin:$PATH
bash anfahrt_app/tool/maven_proxy.sh      # Maven Central liefert hier oft 429 → lokaler Zwischenspeicher :8765
bash anfahrt_app/tool/signatur.sh <keystore>   # Signatur einrichten (siehe unten)
cd anfahrt_app
flutter analyze        # erwartet: nur 1 Info (navigation.dart, use_null_aware_elements)
flutter test           # Bild-Tests (Tag „bild“) und NAS-Tests („nas“) sind standardmäßig übersprungen
flutter build apk --release --split-per-abi
cp build/app/outputs/flutter-apk/app-arm64-v8a-release.apk build/Arrivo-<version>.apk
```

- Fehlen Flutter/SDK (Umgebung ohne Setup-Skript): `bash anfahrt_app/tool/einrichten.sh`
  (als root, ~10 Min., ~6 GB). Der Maven-Proxy stirbt manchmal → `tool/maven_proxy.sh` erneut.
- **Version** bei jedem Build erhöhen: `pubspec.yaml` (`version: 0.9.x+N`) **und**
  `userAgent` in `lib/geo.dart`. Dateiname der APK: `Arrivo-0.9.x.apk` (die Handys
  lesen die Version aus dem Namen).
- **Signatur:** Release wird mit `~/.android/debug.keystore` signiert. Der Nutzer hat die
  Datei `arrivo-signatur.keystore` und lädt sie zu Beginn hoch → `tool/signatur.sh`
  prüft den SHA-256 (`95:68:AD:DC:…:DD:BA`) und kopiert sie. **Ohne diese Datei keine
  Updates bauen** (andere Signatur = Update lässt sich nicht installieren). Die Datei
  **nie** ins Git legen.
- Bild-Tests zur Sichtkontrolle: `flutter test --run-skipped --update-goldens test/<x>.dart`,
  Ergebnis in `test/bilder/`. FontLoader nur in `setUpAll` (in `runAsync` hängt er).

## Aufbau (lib/)

- `model.dart` – `Klient` (Anrede, Nachname, Adresse, `adrPunkt`, Parkplatz `park`,
  Eingang `ein`, Fotos mit Typ/Notiz/Standort, Fußweg `pfad`), `Store` (JSON auf dem Handy).
  Fotos vom Typ „Weg“ mit Standort = Fotostellen; Reihenfolge = Reihenfolge in `fotos`.
- `tour.dart` + `screens/tour.dart` – Tourenplaner, Stammtouren.
- `screens/navigation.dart` + `screens/navi_karte.dart` – Navigation (OSRM von
  routing.openstreetmap.de, Karte MapLibre/OpenFreeMap, Satellit Esri), erst Auto, dann zu Fuß.
- `geo.dart` – Routing, Adresssuche (Nominatim + Photon, mehrstufig), Hilfsfunktionen.
- `zeit.dart`, `zeit_export.dart`, `screens/zeit.dart` – Arbeitszeit, Pausen, GPS-km, PDF/CSV.
  Bleibt nur auf dem Handy.
- `standort.dart` – gemeinsamer GPS-Verteiler (Geolocator kann nur einen Strom).
- `abgleich/` – verschlüsselter Abgleich (AES-GCM, Datei „ARV1…“) über SMB auf seinem
  WD-NAS (Freigabe `arrivo`), WireGuard nur für Arrivo (Kotlin `ArrivoVpn.kt`),
  App-Updates aus dem Ordner `update` der Freigabe.
- `sicherheit.dart`, `screens/sperre.dart` – 4-stellige PIN / Fingerabdruck.

## Ideen für später

- Zweite App für **Außendienstler** (eigener Name/Paket, auf Arrivo-Code aufbauend):
  Termine/Zeitfenster, Besuchsbericht, Fahrtenbuch (finanzamtstauglich), Ansprechpartner.
  Offene Fragen an den Nutzer: Branche, Einzelperson/Team, Fahrtenbuch nötig, vorhandenes CRM.
- Arrivo: Tachostand zusätzlich zu GPS-km, Touren abgleichen, verwaiste Fotos auf dem NAS aufräumen.
