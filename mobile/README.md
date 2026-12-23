# Racines — application Dart/Flutter

Application multiplateforme (web, Android, iOS, ordinateur) pour l'arbre familial Racines.
Elle utilise l'API PHP + MySQL du dossier `../api/`.

## Lancer

```bash
flutter pub get
flutter run --dart-define=API_URL=https://VOTRE_COMPTE.alwaysdata.net/api/index.php
```

## Construire

```bash
# Site web (à envoyer sur Alwaysdata)
flutter build web --release --dart-define=API_URL=https://VOTRE_COMPTE.alwaysdata.net/api/index.php

# Application Android (APK)
flutter build apk --release --dart-define=API_URL=https://VOTRE_COMPTE.alwaysdata.net/api/index.php
```

## Organisation du code

| Fichier | Rôle |
| --- | --- |
| `lib/main.dart` | Démarrage, thème, choix entre connexion et application |
| `lib/models.dart` | Personnes, unions, arbre (mêmes clés JSON que la version web) |
| `lib/relations.dart` | Graphe familial et noms de parenté en français |
| `lib/api.dart` | Client HTTP de l'API PHP |
| `lib/store.dart` | Session, arbre courant, enregistrement automatique |
| `lib/media.dart` | Photo, enregistrement voix WAV, export JSON/ZIP, import |
| `lib/screens/` | Écrans : connexion, arbre, fiche, formulaire, calendrier, lieux, membres |
| `lib/widgets.dart` | Thème, avatar, chips, champ de date |

Guide de mise en ligne : `../DEPLOIEMENT-ALWAYSDATA.md`.
