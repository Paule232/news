# Arrivo – Updates über das NAS verteilen

Übersicht, wie neue Versionen von Arrivo auf alle Handys kommen.
Diese Datei kann man in einem neuen Chat hochladen oder hineinkopieren.
Sie enthält **keine Passwörter**. Die stehen nur in Arrivo und beim Nutzer.

---

## 1. Wie es grundsätzlich funktioniert

1. Claude baut im Chat eine neue Version und schickt die Datei `Arrivo-0.9.x.apk`.
2. Der Nutzer lädt sie aufs Handy und kopiert sie mit der App **Material Files**
   in den Ordner **`update`** auf dem NAS (WD My Cloud „WD2“, Freigabe `arrivo`).
3. Jedes Handy mit Arrivo prüft beim Abgleich mit dem NAS, ob im Ordner `update`
   eine **neuere Version** liegt. Das passiert beim Öffnen, nach Änderungen und alle 5 Minuten.
4. Ist eine neuere da, erscheint in Arrivo eine **blaue Karte „Update auf 0.9.x“**.
   Antippen → Arrivo lädt die Datei vom NAS → Android fragt „Installieren?“ → fertig.
5. Unterwegs (mobile Daten) klappt das über das **WireGuard-VPN, das in Arrivo
   eingebaut ist**. Es gilt nur für Arrivo selbst, nicht für andere Apps.

**Wichtig:**
- Arrivo liest die Version **aus dem Dateinamen**. Er muss genau so aussehen:
  `Arrivo-0.9.14.apk`. Nicht `Arrivo-0.9.14(1).apk` und nicht `app-release.apk`.
- Alte Versionen dürfen im Ordner liegen bleiben. Arrivo nimmt immer die höchste.
  Zum Aufräumen kann man sie trotzdem löschen.
- Jede neue Version muss mit **derselben Signatur** gebaut sein, sonst lässt sie sich
  nicht über die alte installieren. Dafür lädt der Nutzer zu Beginn eines Chats die Datei
  `arrivo-signatur.keystore` hoch. Sie gehört **nie** ins Git und nie an andere.

---

## 2. Material Files einmalig einrichten (auf dem Handy des Nutzers)

1. Im Play Store **„Material Files“** (Entwickler: Hai Zhang) installieren, öffnen,
   Zugriff auf Dateien erlauben.
2. Oben links auf das Menü (☰) → **„Speicher hinzufügen“** → **„SMB-Server“**.
3. Ausfüllen:
   - **Host:** IP-Adresse der WD im Heimnetz (z. B. `192.168.178.62`)
   - **Port:** leer lassen
   - **Pfad:** `arrivo`
   - **Anmeldung:** „Passwort“
   - **Benutzername:** `arrivo`
   - **Passwort:** dasselbe wie in Arrivo (nicht in den Chat schreiben!)
   - **Domäne:** leer lassen
   - **Name:** z. B. `WD2 Arrivo`
4. Speichern. Ab jetzt steht „WD2 Arrivo“ im Menü.
5. Zum Test öffnen. Man sieht u. a. den Ordner **`update`**.
   Fehlt er: unten rechts **+** → **Ordner** → Name `update`.

Material Files erreicht das NAS **im Heim-WLAN**. Unterwegs nur, wenn das
WireGuard-VPN der FRITZ!Box auf dem Handy eingeschaltet ist
(der Tunnel in Arrivo gilt nur für Arrivo).

---

## 3. Jedes Mal bei einem neuen Update

1. Die APK im Chat antippen und herunterladen. Sie landet im Ordner **Download**.
2. In Material Files über das Menü **Download** öffnen.
3. Lange auf `Arrivo-0.9.x.apk` drücken → oben **Kopieren**.
4. Im Menü **WD2 Arrivo** öffnen → Ordner **update**.
5. Unten **Einfügen**.
6. **Namen prüfen.** Hat das Handy etwas angehängt, z. B. `(1)`: lange drücken →
   **Umbenennen** → genau `Arrivo-0.9.x.apk`.
7. Auf dem eigenen Handy kann man die APK auch direkt aus „Download“ installieren.
8. Die anderen Handys melden sich selbst mit der blauen Update-Karte.
   Kommt sie nicht: Arrivo öffnen → Einstellungen → **Abgleich mit NAS** →
   **„Jetzt abgleichen“**.

Beim allerersten Update fragt Android einmal, ob Arrivo Apps installieren darf →
**Zulassen**.

---

## 4. Hinweise für Claude (technisch)

- Code: `anfahrt_app/lib/abgleich/abgleich.dart` (`_updateSuchen`, `updateInstallieren`),
  Ordner: `Zugang.updateOrdner` in `lib/abgleich/abgleicher.dart` (bei SMB: `update`
  in der Freigabe), Installation über `System.apkInstallieren` (Kotlin, MainActivity).
- Version erkennt `versionAusDatei(name)` aus `Arrivo-<x.y.z>.apk`, verglichen mit der
  eigenen Version (`versionVergleichen`).
- Bei jedem Build Version erhöhen: `pubspec.yaml` **und** `userAgent` in `lib/geo.dart`.
  APK: `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` →
  `build/Arrivo-0.9.x.apk`, Signatur mit `apksigner verify --print-certs` prüfen
  (SHA-256 beginnt mit `95:68:AD:DC`). Mehr in `CLAUDE.md`.
- Der Nutzer möchte das Hochladen aufs NAS **selbst** machen (kein Knopf in Arrivo dafür).
- Das NAS schläft manchmal: Der erste Zugriff kann in eine Zeitüberschreitung laufen,
  Arrivo versucht es nach 5 Sekunden automatisch noch einmal.
