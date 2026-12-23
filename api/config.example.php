<?php
// Configuration de la base MySQL (Alwaysdata : MySQL → Bases de données).
// Copiez ce fichier en « config.php » et remplissez les valeurs de votre compte.
// Ne commitez jamais config.php : il est ignoré par .gitignore.

return [
    'db_hote' => 'mysql-VOTRE_COMPTE.alwaysdata.net',
    'db_nom'  => 'VOTRE_COMPTE_racines',
    'db_user' => 'VOTRE_COMPTE',
    'db_pass' => 'MOT_DE_PASSE_BASE',
    'db_port' => 3306,

    // Durée de validité d'une connexion (jeton), en jours.
    'duree_jeton_jours' => 30,

    // Origines autorisées pour l'application (séparées par des virgules).
    // « * » accepte tous les appareils (application mobile + site web).
    'origines' => '*',
];
