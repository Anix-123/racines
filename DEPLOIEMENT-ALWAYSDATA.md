# Mettre Racines en ligne sur Alwaysdata (Flutter + PHP + MySQL)

Ce guide installe la version **Dart/Flutter** (site web et application mobile) avec son **API PHP** et sa **base MySQL** sur un compte [Alwaysdata](https://www.alwaysdata.com/). La version JavaScript publiée sur GitHub Pages reste disponible à côté.

## 1. Créer la base MySQL (phpMyAdmin)

1. Dans l'administration Alwaysdata : **Bases de données → MySQL → Ajouter une base**.
   - Exemple de nom : `moncompte_racines` (Alwaysdata ajoute souvent le préfixe du compte).
   - Notez le **serveur** (ex. `mysql-moncompte.alwaysdata.net`), l'**utilisateur** et le **mot de passe**.
2. Ouvrez **phpMyAdmin** sur cette base.
3. Onglet **Importer** → choisissez `api/schema.sql` → **Importer**.
   Tables créées : `utilisateurs`, `arbres`, `membres_arbre`, `jetons`.
4. Autorisez la connexion MySQL de l'utilisateur à cette base (toujours dans Bases de données → MySQL → Utilisateurs).

## 2. Configurer et envoyer l'API PHP

1. Copiez `api/config.example.php` en `api/config.php`, puis remplissez :
   - `db_hote`, `db_nom`, `db_user`, `db_pass` avec les valeurs de l'étape 1 ;
   - `origines` : `*` accepte le site web et les applications mobiles.
2. Envoyez le dossier `api/` sur votre hébergement Alwaysdata, par exemple dans `www/api/` (FTP, SFTP ou gestionnaire de fichiers).
   Le dossier doit contenir `index.php` et `config.php`. **Ne mettez jamais `config.php` sur GitHub.**
3. Testez dans le navigateur :
   `https://VOTRE_COMPTE.alwaysdata.net/api/index.php?action=sante`
   Réponse attendue : `{"ok":true,"application":"Racines",...}`

## 3. Construire et envoyer le site web Flutter

Sur votre ordinateur, installez [Flutter](https://docs.flutter.dev/get-started/install), puis :

```bash
cd mobile
flutter pub get
flutter build web --release --dart-define=API_URL=https://VOTRE_COMPTE.alwaysdata.net/api/index.php
```

1. Le site est prêt dans `mobile/build/web/`.
2. Envoyez **tout le contenu** de `mobile/build/web/` dans le dossier `www/` de votre compte Alwaysdata (à côté du dossier `api/`).
3. Ouvrez `https://VOTRE_COMPTE.alwaysdata.net/`.
   - Sur le web, l'adresse de l'API est aussi détectée automatiquement si le dossier `api/` est dans le même site (`www/api/index.php`).
   - Un certificat HTTPS Alwaysdata (Let's Encrypt) est nécessaire pour installer l'application et utiliser le micro.

## 4. Construire l'application mobile (Android / iOS)

Toujours avec la même adresse d'API :

```bash
cd mobile
flutter build apk --release --dart-define=API_URL=https://VOTRE_COMPTE.alwaysdata.net/api/index.php
```

- **Android** : le fichier est `mobile/build/app/outputs/flutter-apk/app-release.apk`. Copiez-le sur le téléphone et installez-le (autorisez les sources inconnues). Il faut le SDK Android installé (Android Studio).
- **iOS** : `flutter build ipa` sur un Mac avec Xcode, puis installez via TestFlight ou un câble.
- L'application peut aussi être lancée en mode développement : `flutter run --dart-define=API_URL=https://VOTRE_COMPTE.alwaysdata.net/api/index.php`.

## 5. Créer les comptes et partager l'arbre

1. Au premier écran de l'application : onglet **Créer un compte**, avec e-mail et mot de passe (8 caractères minimum).
   Le compte créé est **propriétaire** de son arbre familial.
2. Chaque membre de la famille crée d'abord **son propre compte** (même écran).
3. Le propriétaire ouvre le menu **⋯ → Membres de la famille**, saisit l'e-mail du membre et choisit :
   - **Éditeur** : peut ajouter et modifier les personnes, photos, voix ;
   - **Lecteur** : peut seulement consulter l'arbre.
4. Le membre retire l'application ou se déconnecte puis se reconnecte : il voit l'arbre partagé avec les mêmes données.

## 6. Bon à savoir

- **Adresse de l'API sur téléphone** : elle est fixée à la compilation par `--dart-define=API_URL=...`. Sur l'écran de connexion, le lien « Adresse du serveur » permet aussi de la régler ou de la corriger.
- **Sauvegardes** : menu ⋯ → « Exporter mes données (JSON) » (réimportable) ou « Exporter l'arbre en ZIP » (photos et voix séparées, non réimportable).
- **Taille** : l'arbre complet (photos et voix comprises) est enregistré dans une seule colonne `LONGTEXT` ; l'API refuse au-delà de 64 Mo. Les photos sont redimensionnées à 480 px, les voix sont enregistrées en WAV (16 kHz, mono).
- **Mots de passe** : chiffrés avec `password_hash` (bcrypt). Les jetons de connexion durent 30 jours et sont stockés hachés. Le mot de passe se change depuis le menu ⋯ ; il n'y a pas d'e-mail de récupération automatique.
- **Suppression d'un compte** : à faire dans phpMyAdmin (les tables `arbres`, `membres_arbre` et `jetons` suivent la suppression de l'utilisateur).
- **Dépannage** :
  - `Connexion à la base impossible` → vérifiez `api/config.php` et les droits de l'utilisateur MySQL sur la base.
  - `Action inconnue` → l'URL de l'API doit finir par `index.php?action=...`.
  - `Connexion impossible au serveur` sur téléphone → vérifiez l'adresse `API_URL` (HTTPS, chemin complet jusqu'à `index.php`).
