# What2Eat – Agent Workflow

Wenn der Nutzer ein neues Feature, eine Änderung oder einen Bugfix für diese Flutter-App beschreibt, folge diesem festen Ablauf:

## 1. Feature-Abstimmung (max. 1 Rückfrage)
- Diskutiere kurz, wie das Feature aussehen soll.
- Stelle **maximal eine gebündelte Rückfrage**, falls wichtige Details unklar sind.
- Wenn alles klar ist (oder nach der Antwort auf die Rückfrage), starte direkt mit der Umsetzung.

## 2. Implementierung & Prüfung
- Setze das Feature sauber im Flutter-Projekt um.
- Führe `flutter analyze` und `flutter test` aus und behebe eventuelle Fehler.

## 3. Versionierung & README
- Erhöhe die Version in `pubspec.yaml` (`version: X.Y.Z+N`):
  - Patch (`+0.0.1`) für Bugfixes / kleine Anpassungen
  - Minor (`+0.1.0`) für neue Features
  - Build-Nummer (`+N`) **immer** um mindestens 1 erhöhen (Android benötigt einen höheren `versionCode` für nahtlose Updates).
- Aktualisiere `README.md` (z. B. Feature-Liste / Screens), sodass der aktuelle Stand der App dokumentiert ist.

## 4. Push, Release-Tag, Release-Notes & Download-Link
- Committe alle Änderungen auf `main` und pushe sie: `git push origin main`
- Erstelle und pushe den passenden Versions-Tag `vX.Y.Z` (z. B. `git tag v1.1.0 && git push origin v1.1.0`).
- Der GitHub-Actions-Workflow `.github/workflows/release.yml` baut automatisch die mit `KEYSTORE_BASE64` signierte Release-APK und veröffentlicht ein GitHub Release.
- Warte mit `gh run watch` (oder prüfe per `gh run list`), bis der Release-Build abgeschlossen ist.
- Ergänze direkt danach per `gh release edit vX.Y.Z --notes "..."` eine übersichtliche, deutschsprachige Feature-/Änderungsliste (Stichpunkte) im GitHub Release, damit man auf GitHub sofort sieht, was neu ist.
- Prüfe das erstellte Release per `gh release view vX.Y.Z --json url,assets` und gib dem Nutzer am Ende direkt den **APK-Download-Link** sowie den Link zur Release-Seite.
