<?php
/**
 * Racines — API PHP / MySQL pour Alwaysdata.
 *
 * Toutes les réponses sont en JSON : { "ok": true, ... } ou { "erreur": "..." }.
 * Appeler les actions par l'URL : index.php?action=connexion, etc.
 * Importer d'abord schema.sql dans phpMyAdmin, puis copier config.example.php
 * en config.php avec les identifiants de la base.
 */

declare(strict_types=1);

error_reporting(E_ALL);
ini_set('display_errors', '0');

header('Content-Type: application/json; charset=utf-8');
header('X-Content-Type-Options: nosniff');

/* ---------- Configuration ---------- */

$configFichier = __DIR__ . '/config.php';
if (!is_file($configFichier)) {
    http_response_code(500);
    echo json_encode(['erreur' => 'Configuration manquante : copiez config.example.php en config.php.'], JSON_UNESCAPED_UNICODE);
    exit;
}
$config = require $configFichier;

$origines = trim((string) ($config['origines'] ?? '*'));
if ($origines === '*') {
    header('Access-Control-Allow-Origin: *');
} else {
    $liste = array_filter(array_map('trim', explode(',', $origines)));
    $origine = $_SERVER['HTTP_ORIGIN'] ?? '';
    if ($origine !== '' && in_array($origine, $liste, true)) {
        header('Access-Control-Allow-Origin: ' . $origine);
        header('Vary: Origin');
    }
}
header('Access-Control-Allow-Headers: Content-Type, Authorization, X-Jeton');
header('Access-Control-Allow-Methods: GET, POST, OPTIONS');

if (($_SERVER['REQUEST_METHOD'] ?? '') === 'OPTIONS') {
    http_response_code(204);
    exit;
}

/* ---------- Utilitaires ---------- */

function repondre(array $donnees, int $statut = 200): never
{
    http_response_code($statut);
    echo json_encode($donnees, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

function erreur(string $message, int $statut = 400): never
{
    repondre(['erreur' => $message], $statut);
}

function corps(): array
{
    $brut = file_get_contents('php://input');
    if ($brut === false || trim($brut) === '') {
        return [];
    }
    $donnees = json_decode($brut, true);
    if (!is_array($donnees)) {
        erreur('Données JSON invalides.', 400);
    }
    return $donnees;
}

function texte(array $src, string $cle, int $max = 190): string
{
    $valeur = isset($src[$cle]) && is_scalar($src[$cle]) ? trim((string) $src[$cle]) : '';
    if (mb_strlen($valeur) > $max) {
        $valeur = mb_substr($valeur, 0, $max);
    }
    return $valeur;
}

function maintenant(): string
{
    return gmdate('Y-m-d H:i:s');
}

/* ---------- Base de données ---------- */

function pdo(): PDO
{
    global $config;
    static $pdo = null;
    if ($pdo instanceof PDO) {
        return $pdo;
    }
    $dsn = sprintf(
        'mysql:host=%s;port=%d;dbname=%s;charset=utf8mb4',
        $config['db_hote'],
        (int) ($config['db_port'] ?? 3306),
        $config['db_nom']
    );
    try {
        $pdo = new PDO($dsn, $config['db_user'], $config['db_pass'], [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES => false,
        ]);
    } catch (PDOException $e) {
        erreur('Connexion à la base impossible. Vérifiez config.php.', 500);
    }
    return $pdo;
}

/* ---------- Jetons et utilisateur courant ---------- */

function jeton_depuis_requete(): string
{
    $jeton = '';
    if (!empty($_SERVER['HTTP_AUTHORIZATION'])) {
        $jeton = (string) $_SERVER['HTTP_AUTHORIZATION'];
    } elseif (function_exists('apache_request_headers')) {
        $entetes = apache_request_headers();
        foreach ($entetes as $cle => $valeur) {
            if (strcasecmp($cle, 'Authorization') === 0) {
                $jeton = (string) $valeur;
                break;
            }
        }
    }
    if ($jeton === '' && !empty($_SERVER['HTTP_X_JETON'])) {
        $jeton = (string) $_SERVER['HTTP_X_JETON'];
    }
    if (stripos($jeton, 'Bearer ') === 0) {
        $jeton = trim(substr($jeton, 7));
    }
    return trim($jeton);
}

function utilisateur_courant(): array
{
    $jeton = jeton_depuis_requete();
    if ($jeton === '') {
        erreur('Connexion requise.', 401);
    }
    $hash = hash('sha256', $jeton);
    $req = pdo()->prepare(
        'SELECT u.id, u.email, u.nom, j.expire_le
         FROM jetons j JOIN utilisateurs u ON u.id = j.utilisateur_id
         WHERE j.jeton_hash = ? LIMIT 1'
    );
    $req->execute([$hash]);
    $ligne = $req->fetch();
    if (!$ligne) {
        erreur('Session expirée ou invalide. Reconnectez-vous.', 401);
    }
    if (strtotime($ligne['expire_le'] . ' UTC') < time()) {
        $sup = pdo()->prepare('DELETE FROM jetons WHERE jeton_hash = ?');
        $sup->execute([$hash]);
        erreur('Session expirée. Reconnectez-vous.', 401);
    }
    return ['id' => (int) $ligne['id'], 'email' => $ligne['email'], 'nom' => $ligne['nom']];
}

function creer_jeton(int $utilisateurId): string
{
    global $config;
    $jeton = bin2hex(random_bytes(32));
    $jours = max(1, (int) ($config['duree_jeton_jours'] ?? 30));
    $expire = gmdate('Y-m-d H:i:s', time() + $jours * 86400);
    $req = pdo()->prepare('INSERT INTO jetons (utilisateur_id, jeton_hash, expire_le, cree_le) VALUES (?, ?, ?, ?)');
    $req->execute([$utilisateurId, hash('sha256', $jeton), $expire, maintenant()]);
    // Nettoyage des vieux jetons expirés de ce compte.
    $sup = pdo()->prepare('DELETE FROM jetons WHERE utilisateur_id = ? AND expire_le < ?');
    $sup->execute([$utilisateurId, maintenant()]);
    return $jeton;
}

/* ---------- Arbre de la famille ---------- */

function etat_vide(): array
{
    return ['persons' => [], 'unions' => [], 'rootId' => null, 'settings' => ['familyName' => '']];
}

/**
 * Arbre lié à l'utilisateur : d'abord un arbre partagé avec lui (il y
 * travaille comme membre), sinon celui dont il est propriétaire.
 */
function arbre_courant(int $utilisateurId): array
{
    $req = pdo()->prepare(
        "SELECT a.id, a.proprietaire_id, a.nom_famille, a.donnees, a.cree_le, a.maj_le, m.role
         FROM arbres a JOIN membres_arbre m ON m.arbre_id = a.id
         WHERE m.utilisateur_id = ?
         ORDER BY (m.role = 'proprietaire') ASC, a.id ASC
         LIMIT 1"
    );
    $req->execute([$utilisateurId]);
    $arbre = $req->fetch();
    if (!$arbre) {
        erreur("Aucun arbre n'est associé à ce compte.", 404);
    }
    return $arbre;
}

function arbre_en_reponse(array $arbre): array
{
    $donnees = json_decode((string) $arbre['donnees'], true);
    if (!is_array($donnees)) {
        $donnees = etat_vide();
    }
    return [
        'id' => (int) $arbre['id'],
        'nom_famille' => (string) $arbre['nom_famille'],
        'role' => (string) $arbre['role'],
        'cree_le' => (string) $arbre['cree_le'],
        'maj_le' => (string) $arbre['maj_le'],
        'donnees' => $donnees,
    ];
}

/* ---------- Actions ---------- */

function action_inscription(): never
{
    global $config;
    $corps = corps();
    $email = strtolower(texte($corps, 'email'));
    $motDePasse = isset($corps['mot_de_passe']) && is_string($corps['mot_de_passe']) ? $corps['mot_de_passe'] : '';
    $nom = texte($corps, 'nom', 80);
    $nomFamille = texte($corps, 'nom_famille', 120);

    if (!filter_var($email, FILTER_VALIDATE_EMAIL) || mb_strlen($email) > 190) {
        erreur('Adresse e-mail invalide.', 400);
    }
    if (strlen($motDePasse) < 8) {
        erreur('Le mot de passe doit contenir au moins 8 caractères.', 400);
    }
    if (strlen($motDePasse) > 200) {
        erreur('Le mot de passe est trop long.', 400);
    }

    $pdo = pdo();
    $verif = $pdo->prepare('SELECT id FROM utilisateurs WHERE email = ? LIMIT 1');
    $verif->execute([$email]);
    if ($verif->fetch()) {
        erreur('Un compte existe déjà avec cette adresse e-mail.', 409);
    }

    $hash = password_hash($motDePasse, PASSWORD_DEFAULT);
    $date = maintenant();
    try {
        $pdo->beginTransaction();
        $req = $pdo->prepare('INSERT INTO utilisateurs (email, mot_de_passe, nom, cree_le) VALUES (?, ?, ?, ?)');
        $req->execute([$email, $hash, $nom, $date]);
        $utilisateurId = (int) $pdo->lastInsertId();

        if ($nomFamille === '') {
            $nomFamille = $nom !== '' ? $nom : 'Ma famille';
        }
        $etat = etat_vide();
        $etat['settings']['familyName'] = $nomFamille;

        $req = $pdo->prepare('INSERT INTO arbres (proprietaire_id, nom_famille, donnees, cree_le, maj_le) VALUES (?, ?, ?, ?, ?)');
        $req->execute([$utilisateurId, $nomFamille, json_encode($etat, JSON_UNESCAPED_UNICODE), $date, $date]);
        $arbreId = (int) $pdo->lastInsertId();

        $req = $pdo->prepare("INSERT INTO membres_arbre (arbre_id, utilisateur_id, role) VALUES (?, ?, 'proprietaire')");
        $req->execute([$arbreId, $utilisateurId]);
        $pdo->commit();
    } catch (Throwable $e) {
        if ($pdo->inTransaction()) {
            $pdo->rollBack();
        }
        erreur("Création du compte impossible pour le moment.", 500);
    }

    $jeton = creer_jeton($utilisateurId);
    repondre([
        'ok' => true,
        'jeton' => $jeton,
        'utilisateur' => ['id' => $utilisateurId, 'email' => $email, 'nom' => $nom],
        'arbre' => [
            'id' => $arbreId,
            'nom_famille' => $nomFamille,
            'role' => 'proprietaire',
            'cree_le' => $date,
            'maj_le' => $date,
            'donnees' => $etat,
        ],
    ], 201);
}

function action_connexion(): never
{
    $corps = corps();
    $email = strtolower(texte($corps, 'email'));
    $motDePasse = isset($corps['mot_de_passe']) && is_string($corps['mot_de_passe']) ? $corps['mot_de_passe'] : '';
    if ($email === '' || $motDePasse === '') {
        erreur('Indiquez votre e-mail et votre mot de passe.', 400);
    }
    $req = pdo()->prepare('SELECT id, email, nom, mot_de_passe FROM utilisateurs WHERE email = ? LIMIT 1');
    $req->execute([$email]);
    $utilisateur = $req->fetch();
    if (!$utilisateur || !password_verify($motDePasse, (string) $utilisateur['mot_de_passe'])) {
        erreur('E-mail ou mot de passe incorrect.', 401);
    }
    $jeton = creer_jeton((int) $utilisateur['id']);
    $arbre = arbre_courant((int) $utilisateur['id']);
    repondre([
        'ok' => true,
        'jeton' => $jeton,
        'utilisateur' => ['id' => (int) $utilisateur['id'], 'email' => $utilisateur['email'], 'nom' => $utilisateur['nom']],
        'arbre' => arbre_en_reponse($arbre),
    ]);
}

function action_deconnexion(): never
{
    utilisateur_courant();
    $jeton = jeton_depuis_requete();
    $req = pdo()->prepare('DELETE FROM jetons WHERE jeton_hash = ?');
    $req->execute([hash('sha256', $jeton)]);
    repondre(['ok' => true]);
}

function action_moi(): never
{
    $utilisateur = utilisateur_courant();
    $arbre = arbre_courant($utilisateur['id']);
    repondre([
        'ok' => true,
        'utilisateur' => $utilisateur,
        'arbre' => arbre_en_reponse($arbre),
    ]);
}

function action_arbre_lire(): never
{
    $utilisateur = utilisateur_courant();
    $arbre = arbre_courant($utilisateur['id']);
    repondre(['ok' => true, 'arbre' => arbre_en_reponse($arbre)]);
}

function action_arbre_enregistrer(): never
{
    $utilisateur = utilisateur_courant();
    $corps = corps();
    $arbre = arbre_courant($utilisateur['id']);
    if (!in_array($arbre['role'], ['proprietaire', 'editeur'], true)) {
        erreur("Vous avez un accès en lecture seule à cet arbre.", 403);
    }
    if (!isset($corps['donnees']) || !is_array($corps['donnees'])) {
        erreur('Données de l\'arbre manquantes.', 400);
    }
    $donnees = $corps['donnees'];
    if (!isset($donnees['persons']) || !is_array($donnees['persons'])
        || !isset($donnees['unions']) || !is_array($donnees['unions'])) {
        erreur('Format de l\'arbre invalide.', 400);
    }
    $json = json_encode($donnees, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    if ($json === false) {
        erreur('Impossible d\'encoder les données de l\'arbre.', 400);
    }
    // Limite de sécurité (photos et voix comprises) : 64 Mo.
    if (strlen($json) > 64 * 1024 * 1024) {
        erreur("L'arbre est trop volumineux pour le serveur (limite 64 Mo).", 413);
    }

    $nomFamille = isset($corps['nom_famille']) ? texte($corps, 'nom_famille', 120) : (string) $arbre['nom_famille'];
    $date = maintenant();
    $req = pdo()->prepare('UPDATE arbres SET donnees = ?, nom_famille = ?, maj_le = ? WHERE id = ?');
    $req->execute([$json, $nomFamille, $date, (int) $arbre['id']]);

    repondre(['ok' => true, 'maj_le' => $date, 'nom_famille' => $nomFamille]);
}

function action_membres_lister(): never
{
    $utilisateur = utilisateur_courant();
    $arbre = arbre_courant($utilisateur['id']);
    $req = pdo()->prepare(
        'SELECT u.id, u.email, u.nom, m.role
         FROM membres_arbre m JOIN utilisateurs u ON u.id = m.utilisateur_id
         WHERE m.arbre_id = ?
         ORDER BY (m.role = \'proprietaire\') DESC, u.email ASC'
    );
    $req->execute([(int) $arbre['id']]);
    $membres = array_map(static function (array $m): array {
        return [
            'id' => (int) $m['id'],
            'email' => (string) $m['email'],
            'nom' => (string) $m['nom'],
            'role' => (string) $m['role'],
        ];
    }, $req->fetchAll());
    repondre(['ok' => true, 'role' => $arbre['role'], 'membres' => $membres]);
}

function action_membre_ajouter(): never
{
    $utilisateur = utilisateur_courant();
    $arbre = arbre_courant($utilisateur['id']);
    if ($arbre['role'] !== 'proprietaire') {
        erreur('Seul le propriétaire de l\'arbre peut ajouter des membres.', 403);
    }
    $corps = corps();
    $email = strtolower(texte($corps, 'email'));
    $role = texte($corps, 'role', 20);
    if (!in_array($role, ['editeur', 'lecteur'], true)) {
        $role = 'editeur';
    }
    if (!filter_var($email, FILTER_VALIDATE_EMAIL)) {
        erreur('Adresse e-mail invalide.', 400);
    }
    $req = pdo()->prepare('SELECT id, nom FROM utilisateurs WHERE email = ? LIMIT 1');
    $req->execute([$email]);
    $membre = $req->fetch();
    if (!$membre) {
        erreur("Aucun compte Racines n'utilise cette adresse. Demandez-lui d'abord de créer son compte.", 404);
    }
    $req = pdo()->prepare('SELECT role FROM membres_arbre WHERE arbre_id = ? AND utilisateur_id = ? LIMIT 1');
    $req->execute([(int) $arbre['id'], (int) $membre['id']]);
    $existant = $req->fetch();
    if ($existant && $existant['role'] === 'proprietaire') {
        erreur('Cette personne est déjà propriétaire de l\'arbre.', 409);
    }
    $req = pdo()->prepare(
        'INSERT INTO membres_arbre (arbre_id, utilisateur_id, role) VALUES (?, ?, ?)
         ON DUPLICATE KEY UPDATE role = VALUES(role)'
    );
    $req->execute([(int) $arbre['id'], (int) $membre['id'], $role]);
    repondre(['ok' => true, 'membre' => ['id' => (int) $membre['id'], 'email' => $email, 'nom' => (string) $membre['nom'], 'role' => $role]]);
}

function action_membre_retirer(): never
{
    $utilisateur = utilisateur_courant();
    $arbre = arbre_courant($utilisateur['id']);
    if ($arbre['role'] !== 'proprietaire') {
        erreur('Seul le propriétaire de l\'arbre peut retirer des membres.', 403);
    }
    $corps = corps();
    $id = isset($corps['utilisateur_id']) ? (int) $corps['utilisateur_id'] : 0;
    if ($id <= 0) {
        erreur('Membre manquant.', 400);
    }
    $req = pdo()->prepare('SELECT role FROM membres_arbre WHERE arbre_id = ? AND utilisateur_id = ? LIMIT 1');
    $req->execute([(int) $arbre['id'], $id]);
    $membre = $req->fetch();
    if (!$membre) {
        erreur('Ce membre n\'appartient pas à cet arbre.', 404);
    }
    if ($membre['role'] === 'proprietaire') {
        erreur('Le propriétaire ne peut pas être retiré.', 403);
    }
    $req = pdo()->prepare('DELETE FROM membres_arbre WHERE arbre_id = ? AND utilisateur_id = ?');
    $req->execute([(int) $arbre['id'], $id]);
    repondre(['ok' => true]);
}

function action_mot_de_passe_changer(): never
{
    $utilisateur = utilisateur_courant();
    $corps = corps();
    $ancien = isset($corps['ancien']) && is_string($corps['ancien']) ? $corps['ancien'] : '';
    $nouveau = isset($corps['nouveau']) && is_string($corps['nouveau']) ? $corps['nouveau'] : '';
    if (strlen($nouveau) < 8) {
        erreur('Le nouveau mot de passe doit contenir au moins 8 caractères.', 400);
    }
    $req = pdo()->prepare('SELECT mot_de_passe FROM utilisateurs WHERE id = ? LIMIT 1');
    $req->execute([$utilisateur['id']]);
    $ligne = $req->fetch();
    if (!$ligne || !password_verify($ancien, (string) $ligne['mot_de_passe'])) {
        erreur('Ancien mot de passe incorrect.', 401);
    }
    $req = pdo()->prepare('UPDATE utilisateurs SET mot_de_passe = ? WHERE id = ?');
    $req->execute([password_hash($nouveau, PASSWORD_DEFAULT), $utilisateur['id']]);
    // Toutes les autres sessions sont fermées.
    $req = pdo()->prepare('DELETE FROM jetons WHERE utilisateur_id = ?');
    $req->execute([$utilisateur['id']]);
    $jeton = creer_jeton($utilisateur['id']);
    repondre(['ok' => true, 'jeton' => $jeton]);
}

function action_sante(): never
{
    try {
        pdo()->query('SELECT 1');
    } catch (Throwable $e) {
        erreur('Base de données inaccessible.', 500);
    }
    repondre(['ok' => true, 'application' => 'Racines', 'version' => '1.0.0', 'date' => maintenant()]);
}

/* ---------- Routage ---------- */

$action = isset($_GET['action']) && is_string($_GET['action']) ? $_GET['action'] : '';
$actions = [
    'inscription' => 'action_inscription',
    'connexion' => 'action_connexion',
    'deconnexion' => 'action_deconnexion',
    'moi' => 'action_moi',
    'arbre_lire' => 'action_arbre_lire',
    'arbre_enregistrer' => 'action_arbre_enregistrer',
    'membres_lister' => 'action_membres_lister',
    'membre_ajouter' => 'action_membre_ajouter',
    'membre_retirer' => 'action_membre_retirer',
    'mot_de_passe_changer' => 'action_mot_de_passe_changer',
    'sante' => 'action_sante',
];

if (!isset($actions[$action])) {
    erreur('Action inconnue. Utilisez ?action=sante pour vérifier l\'API.', 404);
}

try {
    $actions[$action]();
} catch (Throwable $e) {
    error_log('Racines API: ' . $e->getMessage());
    erreur('Erreur interne du serveur.', 500);
}
