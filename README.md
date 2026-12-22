# Racines — l'arbre de votre famille

Application web multiplateforme (PWA) en français pour construire l'arbre de votre famille et garder ses souvenirs. Toutes les données restent sur l'appareil : aucun serveur, aucun compte.

**En ligne : <https://anix-123.github.io/racines/>**

- Sur téléphone : ouvrez le lien, puis installez l'application (Chrome Android : menu ⋮ → « Installer l'application » ; iPhone Safari : Partager → « Sur l'écran d'accueil »).
- Les données restent sur chaque appareil : celles d'un appareil ne sont pas partagées avec un autre.

## Fonctionnalités

- **Arbre généalogique** : parents, conjoints, enfants, dessin automatique par générations.
- **Fiches personnes** : dates et lieux de naissance et de décès, biographie, historique des modifications, photo.
- **Voix des aînés** : enregistrement audio directement depuis le navigateur (micro).
- **Calendrier** : anniversaires, mariages et commémorations du mois, avec les « grands jours » (dizaines d'années, noces d'argent, d'or…).
- **Lieux** : liste des personnes par lieu de naissance.
- **Quel lien ?** : calculateur de parenté en français (père, grand-mère, belle-sœur, etc.).
- **Sauvegarde** : export JSON réimportable, export de tout l'arbre en ZIP (personnes, photos, voix, liens), import, effacement.
- **Hors-ligne** : installable sur téléphone et ordinateur, fonctionne sans Internet après le premier chargement.

## Lancer sur Windows (hors ligne, sur votre PC)

1. Installez [Node.js](https://nodejs.org) (version LTS).
2. Copiez le dossier du projet sur votre PC.
3. Ouvrez le dossier dans l'Explorateur, cliquez dans la barre d'adresse, tapez `cmd` puis Entrée.
4. Tapez `npm start` puis Entrée.
5. Ouvrez <http://localhost:3000> dans Chrome ou Edge.
6. Pour installer l'application : menu ⋯ → « Installer l'application ».

Pour arrêter le serveur : `Ctrl+C` dans la fenêtre noire.

## Lancer sur macOS / Linux

```bash
node server.js
```

Puis ouvrez <http://localhost:3000>. Le port se change avec la variable `PORT`.

## Structure

| Fichier | Rôle |
| --- | --- |
| `index.html` | Page d'accueil et coquille de l'application |
| `styles.css` | Thème et mise en page (ordinateur et téléphone) |
| `app.js` | Toute la logique : stockage IndexedDB, arbre, parenté, calendrier, lieux, export ZIP |
| `sw.js` | Service worker (cache hors-ligne) |
| `manifest.webmanifest` | Manifeste PWA |
| `server.js` | Petit serveur statique Node, sans dépendance |
| `icons/` | Icônes de l'application |
| `tools/gen-icons.js` | Régénère les icônes PNG : `node tools/gen-icons.js` |

Aucune dépendance à installer : l'application utilise HTML, CSS et JavaScript natifs.

## Données

Les personnes, photos et enregistrements sont stockés dans l'IndexedDB du navigateur (base `racines-db`), sur votre appareil. Le menu ⋯ permet d'exporter une sauvegarde JSON ou un ZIP complet de l'arbre, et de réimporter une sauvegarde JSON.
