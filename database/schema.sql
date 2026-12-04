CREATE TABLE IF NOT EXISTS accounts (
  id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  username VARCHAR(32) NOT NULL UNIQUE,
  password_hash VARCHAR(255) NOT NULL,
  role VARCHAR(12) NOT NULL CHECK (role IN ('customer', 'staff', 'supplier')),
  name VARCHAR(100) NOT NULL,
  address VARCHAR(240) NOT NULL DEFAULT '',
  balance DECIMAL(12,2) NOT NULL DEFAULT 0,
  credit_level TINYINT UNSIGNED NOT NULL DEFAULT 1 CHECK (credit_level BETWEEN 1 AND 5),
  credit_limit DECIMAL(12,2) NOT NULL DEFAULT 0 CHECK (credit_limit >= 0),
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CHECK (role = 'customer' OR (balance = 0 AND credit_level = 1 AND credit_limit = 0)),
  CHECK (credit_level IN (3,4) OR credit_limit = 0),
  CHECK (credit_level = 5 OR balance >= -credit_limit)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS sessions (
  token_hash CHAR(64) CHARACTER SET ascii COLLATE ascii_bin PRIMARY KEY,
  account_id BIGINT NOT NULL,
  expires_at DATETIME NOT NULL,
  INDEX (expires_at),
  FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS suppliers (
  id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  account_id BIGINT NOT NULL UNIQUE,
  name VARCHAR(100) NOT NULL UNIQUE,
  contact VARCHAR(80) NOT NULL,
  email VARCHAR(200) NOT NULL,
  phone VARCHAR(40) NOT NULL,
  FOREIGN KEY (account_id) REFERENCES accounts(id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS books (
  id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  book_no VARCHAR(32) NOT NULL UNIQUE,
  title VARCHAR(120) NOT NULL,
  publisher VARCHAR(100) NOT NULL,
  category VARCHAR(40) NOT NULL,
  price DECIMAL(8,2) NOT NULL CHECK (price > 0),
  summary VARCHAR(800) NOT NULL DEFAULT '',
  contents TEXT,
  cover_style VARCHAR(16) NOT NULL DEFAULT 'ink',
  cover_url VARCHAR(300) NOT NULL DEFAULT '',
  stock INT NOT NULL DEFAULT 0 CHECK (stock >= 0),
  min_stock INT NOT NULL DEFAULT 0 CHECK (min_stock BETWEEN 0 AND 100000),
  shelf VARCHAR(40) NOT NULL DEFAULT '',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  INDEX (category, id),
  CHECK (cover_style IN ('ink', 'fern', 'ochre', 'brick', 'plum', 'blue', 'sand', 'slate'))
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS book_authors (
  book_id BIGINT NOT NULL,
  position TINYINT UNSIGNED NOT NULL CHECK (position BETWEEN 1 AND 4),
  name VARCHAR(80) NOT NULL,
  PRIMARY KEY (book_id, position),
  UNIQUE (book_id, name),
  FOREIGN KEY (book_id) REFERENCES books(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS book_keywords (
  book_id BIGINT NOT NULL,
  position TINYINT UNSIGNED NOT NULL CHECK (position BETWEEN 1 AND 10),
  keyword VARCHAR(40) NOT NULL,
  PRIMARY KEY (book_id, position),
  UNIQUE (book_id, keyword),
  FOREIGN KEY (book_id) REFERENCES books(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS book_volumes (
  book_id BIGINT NOT NULL,
  volume_no SMALLINT UNSIGNED NOT NULL CHECK (volume_no > 0),
  title VARCHAR(120) NOT NULL,
  PRIMARY KEY (book_id, volume_no),
  FOREIGN KEY (book_id) REFERENCES books(id) ON DELETE CASCADE
