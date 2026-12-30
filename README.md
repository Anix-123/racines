# Racines — l'arbre de votre famille

[![Licence](https://img.shields.io/github/license/Anix-123/racines?label=licence)](LICENSE)
[![Langages : JS, Flutter, PHP](https://img.shields.io/badge/langages-JS%20%7C%20Flutter%20%7C%20PHP-orange)](#)
[![Site en ligne](https://img.shields.io/badge/site-en%20ligne-2ea44f)](https://anix-123.github.io/racines/)
[![Dernier commit](https://img.shields.io/github/last-commit/Anix-123/racines?label=mise%20%C3%A0%20jour)](https://github.com/Anix-123/racines/commits/main)

Application familiale en français pour construire l'arbre de votre famille et garder ses souvenirs : fiches, photos, voix des aînés, calendrier, lieux, calcul de parenté.

Le dépôt contient **deux versions** :

1. **Version web locale (JavaScript, à la racine)** — sans compte, données sur l'appareil, publiée sur GitHub Pages : <https://anix-123.github.io/racines/>.
2. **Version multiplateforme Dart/Flutter + API PHP/MySQL** — pour Alwaysdata, avec comptes e-mail / mot de passe et partage de l'arbre entre les appareils de la famille :
   - `mobile/` : application Flutter (web, Android, iOS, ordinateur) ;
   - `api/` : API REST en PHP et base MySQL (à gérer avec phpMyAdmin).
   Guide pas à pas : [docs/DEPLOIEMENT-ALWAYSDATA.md](docs/DEPLOIEMENT-ALWAYSDATA.md).

## Version web locale (racine)

**En ligne : <https://anix-123.github.io/racines/>**

Sur téléphone : ouvrez le lien, puis installez l'application (Chrome Android : menu ⋮ → « Installer l'application » ; iPhone Safari : Partager → « Sur l'écran d'accueil »). Les données restent sur chaque appareil.

### Fonctionnalités

- **Arbre généalogique** : parents, conjoints, enfants, dessin automatique par générations.
- **Fiches personnes** : dates et lieux de naissance et de décès, biographie, historique des modifications, photo.
- **Voix des aînés** : enregistrement audio directement depuis le navigateur (micro).
- **Calendrier** : anniversaires, mariages et commémorations du mois, avec les « grands jours ».
- **Lieux** : liste des personnes par lieu de naissance.
- **Quel lien ?** : calculateur de parenté en français.
- **Sauvegarde** : export JSON réimportable, export ZIP complet, import, effacement.
- **Hors-ligne** : installable, fonctionne sans Internet après le premier chargement.

### Lancer sur Windows

1. Installez [Node.js](https://nodejs.org) (version LTS).
2. Copiez le dossier du projet sur votre PC.
3. Ouvrez le dossier dans l'Explorateur, cliquez dans la barre d'adresse, tapez `cmd` puis Entrée.
4. Tapez `npm start` puis Entrée.
5. Ouvrez <http://localhost:3000> dans Chrome ou Edge.
6. Pour installer l'application : menu ⋯ → « Installer l'application ».

Pour arrêter le serveur : `Ctrl+C`. Sur macOS / Linux : `node server.js` (port réglable avec `PORT`).

### Structure de la version locale

| Fichier | Rôle |
| --- | --- |
| `index.html`, `styles.css`, `app.js` | Page et logique de la version web locale (données en IndexedDB) |
| `sw.js`, `manifest.webmanifest` | Mode hors-ligne et installation (PWA) |
| `server.js` | Petit serveur statique Node, sans dépendance |
| `icons/`, `tools/gen-icons.js` | Icônes et générateur d'icônes PNG |

## Version Dart/Flutter + PHP/MySQL

Toutes les fonctions de la version locale sont reprises dans l'application Flutter, avec en plus :

- **Comptes** : inscription et connexion par e-mail et mot de passe (mot de passe chiffré côté serveur).
- **Partage familial** : le propriétaire de l'arbre invite d'autres comptes comme éditeurs ou lecteurs.
- **Synchronisation** : les mêmes personnes, photos et voix sur tous les appareils connectés au même compte.
- **Hébergement** : le site web Flutter et l'API PHP dans le même dossier Alwaysdata, la base MySQL via phpMyAdmin.

Points d'entrée :

- `mobile/lib/` : code Dart (écrans, logique de parenté, arbre, calendrier, lieux, médias).
- `api/index.php` : API JSON (`inscription`, `connexion`, `arbre_lire`, `arbre_enregistrer`, `membres_lister`, `membre_ajouter`, `membre_retirer`, `mot_de_passe_changer`, `sante`).
- `api/schema.sql` : tables MySQL à importer dans phpMyAdmin.
- `api/config.example.php` : modèle de configuration (à copier en `api/config.php`, non versionné).

Voir [docs/DEPLOIEMENT-ALWAYSDATA.md](docs/DEPLOIEMENT-ALWAYSDATA.md) pour la mise en ligne complète.

## Données

- Version locale : personnes, photos et enregistrements dans l'IndexedDB du navigateur. Le menu ⋯ exporte en JSON ou en ZIP et réimporte le JSON.
- Version Dart : personnes, photos et voix dans l'arbre de la famille, enregistré dans la base MySQL via l'API. Exports JSON et ZIP depuis le menu ⋯ de l'application.
