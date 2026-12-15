CREATE TABLE IF NOT EXISTS pokit_clothing_catalog (
  id INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  model VARCHAR(20) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  slot VARCHAR(8) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  kind VARCHAR(9) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  component TINYINT UNSIGNED NOT NULL,
  collection VARCHAR(128) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  drawable SMALLINT UNSIGNED NOT NULL,
  textures SMALLINT UNSIGNED NOT NULL,
  label VARCHAR(80) DEFAULT NULL,
  category VARCHAR(40) DEFAULT NULL,
  image_url VARCHAR(512) DEFAULT NULL,
  active TINYINT(1) NOT NULL DEFAULT 1,
  UNIQUE KEY catalog_identity (model, kind, component, collection, drawable),
  KEY catalog_page (model, slot, active, id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS pokit_clothing_scan_stage (
  scan_id VARCHAR(72) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  model VARCHAR(20) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  slot VARCHAR(8) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  kind VARCHAR(9) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  component TINYINT UNSIGNED NOT NULL,
  collection VARCHAR(128) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  drawable SMALLINT UNSIGNED NOT NULL,
  textures SMALLINT UNSIGNED NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (scan_id, model, kind, component, collection, drawable)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
