CREATE TABLE IF NOT EXISTS pokit_wardrobe_accounts (
  id INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  account_name VARCHAR(32) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  password_hash VARCHAR(255) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  game_hash CHAR(64) CHARACTER SET ascii COLLATE ascii_bin DEFAULT NULL,
  link_hash CHAR(64) CHARACTER SET ascii COLLATE ascii_bin DEFAULT NULL,
  link_expires_at DATETIME DEFAULT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY (account_name),
  UNIQUE KEY (game_hash),
  UNIQUE KEY (link_hash)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS pokit_wardrobe_outfits (
  id INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  account_id INT UNSIGNED NOT NULL,
  label VARCHAR(80) NOT NULL,
  model VARCHAR(20) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  pieces_json TEXT NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY outfit_name (account_id, label),
  CONSTRAINT pokit_wardrobe_outfits_account_fk
    FOREIGN KEY (account_id) REFERENCES pokit_wardrobe_accounts(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS pokit_wardrobe_codes (
  outfit_id INT UNSIGNED NOT NULL PRIMARY KEY,
  code_hash CHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  expires_at DATETIME NOT NULL,
  UNIQUE KEY (code_hash),
  CONSTRAINT pokit_wardrobe_codes_outfit_fk
    FOREIGN KEY (outfit_id) REFERENCES pokit_wardrobe_outfits(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
