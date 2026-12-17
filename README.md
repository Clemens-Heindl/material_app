# 81er Material App

**Version 1.2 Beta** · [**Neueste Version herunterladen**](https://github.com/Clemens-Heindl/material_app/releases/latest/download/81er-material-app.apk) · [Alle Versionen](https://github.com/Clemens-Heindl/material_app/releases)

Die 81er Material App verwaltet das Material der Pfadfindergruppe 81. Sie zeigt, welches Material es gibt, wo es gelagert ist, wer es gerade ausgeliehen hat und ob es beschädigt ist.

## Installation

Die neueste Android-Version gibt es [hier zum Download](https://github.com/Clemens-Heindl/material_app/releases/latest/download/81er-material-app.apk), ältere Versionen unter [Releases](https://github.com/Clemens-Heindl/material_app/releases). Die APK auf dem Handy öffnen. Eventuell muss dafür die Installation aus unbekannten Quellen erlaubt werden.

## Funktionen

- **Inventar:** Material ist in Kategorien eingeteilt, z. B. Zelte, Kochutensilien oder Werkzeuge. Jeder Gegenstand hat einen Namen, eine Beschreibung, einen Lagerort und eine Anzahl. Verbrauchsmaterial kann auch ohne feste Anzahl geführt werden.
- **Ausleihen und Zurückgeben:** Material kann persönlich oder für eine Stufe (Bieber, WiWö, GuSp, CaEx, RaRo) ausgeliehen und wieder zurückgegeben werden, einzeln oder mehrere Gegenstände auf einmal. Das Ausleihdatum wird gespeichert.
- **Schäden:** Zu jedem Gegenstand kann eine Schadensmeldung geschrieben und bearbeitet werden. Löschen, also als behoben markieren, dürfen nur Materialteam und Admins. Der Zustand ist dann Funktionsfähig, Beschädigt oder Defekt. Die Seite „Schäden“ zeigt alle beschädigten Gegenstände.
- **Stufen:** zeigt das Material, das die gewählten Stufen gerade ausgeliehen haben.
- **Mitglieder:** zeigt alle Mitglieder mit ihrer Rolle und ihren Stufen.

## Anmeldung und Rollen

Die App kann nur mit einer E-Mail-Adresse der Form `vorname.nachname@gruppe81.at` genutzt werden. Bei der Registrierung wird der Name automatisch aus der E-Mail-Adresse übernommen. Danach muss die E-Mail-Adresse über den Link in der Bestätigungs-E-Mail bestätigt werden.

| Rolle | Darf zusätzlich |
| --- | --- |
| **Standard** | Material persönlich oder für die eigenen Stufen ausleihen, Gegenstände anlegen und ihre Beschreibung ändern, Schadensmeldungen schreiben |
| **Materialteam** | Name, Anzahl und Lagerort von Gegenständen ändern, Schadensmeldungen löschen, Kategorien anlegen, bearbeiten und löschen (außer geschützte), Gegenstände löschen, für alle Stufen ausleihen, alles Material auf einmal zurückgeben |
| **Admin** | alles, was das Materialteam darf, und zusätzlich geschützte Kategorien bearbeiten und löschen sowie Rollen und Stufen der Mitglieder ändern |

Admins können die App vorübergehend mit den Rechten einer anderen Rolle nutzen. Dazu tippen sie in „Mitglieder“ auf sich selbst und wählen eine Ansicht. Ihre gespeicherte Rolle bleibt dabei Admin.

## Einrichtung für Entwickler

Der gesamte Quellcode liegt im Ordner [`code`](code). Alle Befehle werden dort ausgeführt.

1. [Flutter](https://docs.flutter.dev/get-started/install) installieren und `flutter pub get` ausführen.
2. In der Firebase Console des Projekts `er-material-app` unter *Authentication → Sign-in method* die Anmeldung mit **E-Mail/Passwort** aktivieren.
3. Die Sicherheitsregeln aus `code/firestore.rules` mit `firebase deploy --only firestore:rules` veröffentlichen.
4. Den ersten Admin von Hand festlegen: nach der eigenen Registrierung in Firestore im Dokument `users/<uid>` das Feld `permission` auf `Admin` setzen. Danach können Admins die Rollen der anderen in der App ändern.
5. Eine neue Version mit `flutter build apk --release` bauen, die APK aus `code/build/app/outputs/flutter-apk/app-release.apk` in `81er-material-app.apk` umbenennen und als GitHub Release veröffentlichen, z. B. mit `gh release create v<Version>-beta 81er-material-app.apk --title "Version <Version> Beta" --notes "…"`. Der Code dieser Version muss vorher auf GitHub gepusht sein. Die Datei muss immer gleich heißen, damit der Download-Link oben auf die neueste Version zeigt.

## Changelog

### 1.2 Beta

- Anmeldung mit `vorname.nachname@gruppe81.at` und E-Mail-Bestätigung über Firebase, inklusive „Passwort vergessen“
- Benutzer werden mit Name, E-Mail, Rolle und Stufen in Firestore gespeichert
- Drei Rollen (Standard, Materialteam, Admin) ersetzen das Admin-Passwort; Optionen ohne Berechtigung werden gar nicht erst angezeigt
- Neue Seite „Mitglieder“: Admins weisen dort Rollen und Stufen zu
- Admins können die App in der Ansicht einer anderen Rolle nutzen
- Ausleihen ist nur noch persönlich oder für die eigenen Stufen möglich (Materialteam und Admins: alle Stufen)
- Persönlich ausgeliehenes Material zeigt, wer es hat, z. B. „Max M.“
- Das Ausleihdatum wird gespeichert und als TT.MM angezeigt
- Schadensmeldungen zeigen, wer sie wann geschrieben hat; löschen dürfen sie nur noch Materialteam und Admins
- Normale Mitglieder können bei bestehenden Gegenständen nur noch die Beschreibung ändern
- Kategorien bearbeitet nur noch das Materialteam, geschützte Kategorien nur Admins
- Seite „Schäden“ übersichtlicher: Kategorie und Lagerort in einer Zeile, ohne Beschreibung und Menü
- „Abmelden“ befindet sich jetzt auf der Seite „Mitglieder“
- Neue Versionen gibt es als GitHub Release zum Download
- Firestore-Sicherheitsregeln: Zugriff nur für bestätigte Mitglieder, Prüfung aller gespeicherten Daten und der Berechtigungen

### 1.1 Beta

- Kategorien und Gegenstände anlegen, bearbeiten und löschen, geschützte Kategorien mit Admin-Passwort
- Lagerort und Anzahl pro Gegenstand, auch ohne feste Anzahl für Verbrauchsmaterial
- Material persönlich oder für eine Stufe ausleihen und zurückgeben, einzeln oder mehrere auf einmal
- Schadensmeldungen mit den Zuständen Funktionsfähig, Beschädigt und Defekt sowie eine Übersicht aller Schäden
- Stufenansicht mit Filter für das ausgeliehene Material
