-- Racines — base de données MySQL / MariaDB
-- À importer dans phpMyAdmin (onglet « Importer ») sur la base Alwaysdata.

SET NAMES utf8mb4;
SET FOREIGN_KEY_CHECKS = 0;

CREATE TABLE IF NOT EXISTS `utilisateurs` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `email` VARCHAR(190) NOT NULL,
  `mot_de_passe` VARCHAR(255) NOT NULL,
  `nom` VARCHAR(80) NOT NULL DEFAULT '',
  `cree_le` DATETIME NOT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uniq_email` (`email`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `arbres` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `proprietaire_id` INT UNSIGNED NOT NULL,
  `nom_famille` VARCHAR(120) NOT NULL DEFAULT '',
  `donnees` LONGTEXT NOT NULL,
  `cree_le` DATETIME NOT NULL,
  `maj_le` DATETIME NOT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_proprietaire` (`proprietaire_id`),
  CONSTRAINT `fk_arbres_proprietaire` FOREIGN KEY (`proprietaire_id`) REFERENCES `utilisateurs` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `membres_arbre` (
  `arbre_id` INT UNSIGNED NOT NULL,
  `utilisateur_id` INT UNSIGNED NOT NULL,
  `role` ENUM('proprietaire','editeur','lecteur') NOT NULL DEFAULT 'editeur',
  PRIMARY KEY (`arbre_id`, `utilisateur_id`),
  KEY `idx_membres_utilisateur` (`utilisateur_id`),
  CONSTRAINT `fk_membres_arbre` FOREIGN KEY (`arbre_id`) REFERENCES `arbres` (`id`) ON DELETE CASCADE,
  CONSTRAINT `fk_membres_utilisateur` FOREIGN KEY (`utilisateur_id`) REFERENCES `utilisateurs` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `jetons` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `utilisateur_id` INT UNSIGNED NOT NULL,
  `jeton_hash` CHAR(64) NOT NULL,
  `expire_le` DATETIME NOT NULL,
  `cree_le` DATETIME NOT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uniq_jeton` (`jeton_hash`),
  KEY `idx_jetons_utilisateur` (`utilisateur_id`),
  CONSTRAINT `fk_jetons_utilisateur` FOREIGN KEY (`utilisateur_id`) REFERENCES `utilisateurs` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

SET FOREIGN_KEY_CHECKS = 1;
