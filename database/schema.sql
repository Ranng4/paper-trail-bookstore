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
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS supplier_offers (
  supplier_id BIGINT NOT NULL,
  book_no VARCHAR(32) NOT NULL,
  title VARCHAR(120) NOT NULL,
  publisher VARCHAR(100) NOT NULL,
  cost DECIMAL(8,2) NOT NULL CHECK (cost > 0),
  available INT NOT NULL CHECK (available BETWEEN 0 AND 100000),
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (supplier_id, book_no),
  INDEX (book_no),
  FOREIGN KEY (supplier_id) REFERENCES suppliers(id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS manual_shortages (
  book_id BIGINT NOT NULL PRIMARY KEY,
  supplier_id BIGINT,
  quantity INT NOT NULL CHECK (quantity BETWEEN 1 AND 100000),
  registered_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (book_id) REFERENCES books(id),
  FOREIGN KEY (supplier_id) REFERENCES suppliers(id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS purchase_orders (
  id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  book_id BIGINT NOT NULL,
  supplier_id BIGINT NOT NULL,
  quantity INT NOT NULL CHECK (quantity BETWEEN 1 AND 100000),
  unit_cost DECIMAL(8,2) NOT NULL CHECK (unit_cost > 0),
  status VARCHAR(12) NOT NULL DEFAULT 'ordered' CHECK (status IN ('ordered', 'received')),
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  received_at DATETIME,
  INDEX (book_id, status),
  FOREIGN KEY (book_id) REFERENCES books(id),
  FOREIGN KEY (supplier_id) REFERENCES suppliers(id),
  CHECK ((status = 'received') = (received_at IS NOT NULL))
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS orders (
  id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  customer_id BIGINT NOT NULL,
  request_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  address VARCHAR(240) NOT NULL,
  discount_percent TINYINT UNSIGNED NOT NULL CHECK (discount_percent IN (10,15,20,25)),
  subtotal DECIMAL(12,2) NOT NULL DEFAULT 0 CHECK (subtotal >= 0),
  total DECIMAL(12,2) NOT NULL DEFAULT 0,
  status VARCHAR(12) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','shipped')),
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  INDEX (customer_id, id),
  UNIQUE (customer_id, request_id),
  INDEX (status, id),
  FOREIGN KEY (customer_id) REFERENCES accounts(id),
  CHECK (total >= 0 AND total <= subtotal)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS order_lines (
  order_id BIGINT NOT NULL,
  book_id BIGINT NOT NULL,
  book_title VARCHAR(120) NOT NULL,
  quantity INT NOT NULL CHECK (quantity BETWEEN 1 AND 999),
  unit_price DECIMAL(8,2) NOT NULL CHECK (unit_price > 0),
  PRIMARY KEY (order_id, book_id),
  INDEX (book_id, order_id),
  FOREIGN KEY (order_id) REFERENCES orders(id),
  FOREIGN KEY (book_id) REFERENCES books(id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS shipments (
  order_id BIGINT NOT NULL PRIMARY KEY,
  carrier VARCHAR(80) NOT NULL,
  tracking_no VARCHAR(100) NOT NULL,
  shipped_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (order_id) REFERENCES orders(id),
  UNIQUE (carrier, tracking_no)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS balance_entries (
  id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  account_id BIGINT NOT NULL,
  order_id BIGINT UNIQUE,
  amount DECIMAL(12,2) NOT NULL CHECK (amount <> 0),
  balance_after DECIMAL(12,2) NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CHECK ((order_id IS NULL AND amount > 0) OR (order_id IS NOT NULL AND amount < 0)),
  FOREIGN KEY (account_id) REFERENCES accounts(id),
  FOREIGN KEY (order_id) REFERENCES orders(id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS inventory_movements (
  id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  book_id BIGINT NOT NULL,
  quantity_delta INT NOT NULL CHECK (quantity_delta <> 0),
  stock_after INT NOT NULL CHECK (stock_after >= 0),
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  INDEX (book_id, id),
  FOREIGN KEY (book_id) REFERENCES books(id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS quote_requests (
  id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  customer_id BIGINT NOT NULL,
  query_text VARCHAR(160) NOT NULL,
  note VARCHAR(400) NOT NULL DEFAULT '',
  reply VARCHAR(400),
  quoted_price DECIMAL(8,2) CHECK (quoted_price > 0),
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  replied_at DATETIME,
  FOREIGN KEY (customer_id) REFERENCES accounts(id),
  CHECK ((reply IS NULL) = (replied_at IS NULL))
) ENGINE=InnoDB;

CREATE OR REPLACE VIEW v_book_catalog AS
  SELECT b.*,
    COALESCE((SELECT GROUP_CONCAT(a.name ORDER BY a.position SEPARATOR '／')
      FROM book_authors a WHERE a.book_id = b.id), '') AS author_text
  FROM books b;

CREATE OR REPLACE VIEW v_pending_demand AS
  SELECT l.book_id, SUM(l.quantity) AS quantity, MIN(o.created_at) AS oldest_order
  FROM order_lines l JOIN orders o ON o.id = l.order_id
  WHERE o.status = 'pending'
  GROUP BY l.book_id;

CREATE OR REPLACE VIEW v_shortages AS
  SELECT b.id AS book_id, b.book_no, b.title, b.publisher, b.stock, b.min_stock,
    s.supplier_id, m.supplier_id AS preferred_supplier_id,
    GREATEST(COALESCE(m.quantity, 0), b.min_stock + COALESCE(d.quantity, 0) - b.stock) AS quantity,
    COALESCE(m.quantity, 0) AS manual_quantity,
    CAST(COALESCE(d.quantity, 0) AS SIGNED) AS pending_quantity,
    COALESCE((SELECT SUM(p.quantity) FROM purchase_orders p
      WHERE p.book_id = b.id AND p.status = 'ordered'), 0) AS incoming_quantity,
    COALESCE(m.registered_at, d.oldest_order) AS registered_at
  FROM books b
  LEFT JOIN manual_shortages m ON m.book_id = b.id
  LEFT JOIN v_pending_demand d ON d.book_id = b.id
  LEFT JOIN (SELECT book_no, MIN(supplier_id) AS supplier_id FROM supplier_offers GROUP BY book_no) s
    ON s.book_no = b.book_no
  WHERE GREATEST(COALESCE(m.quantity, 0), b.min_stock + COALESCE(d.quantity, 0) - b.stock) > 0;

CREATE OR REPLACE VIEW v_order_status AS
  SELECT o.*, a.name AS customer_name, s.carrier, s.tracking_no, s.shipped_at,
    CASE WHEN o.status = 'shipped' THEN 'shipped'
      WHEN EXISTS (SELECT 1 FROM order_lines l JOIN books b ON b.id = l.book_id
        WHERE l.order_id = o.id AND b.stock < l.quantity) THEN 'backorder'
      ELSE 'ready' END AS fulfillment
  FROM orders o JOIN accounts a ON a.id = o.customer_id
  LEFT JOIN shipments s ON s.order_id = o.id;

DROP TRIGGER IF EXISTS books_inventory_insert;
DROP TRIGGER IF EXISTS books_inventory_update;
DROP PROCEDURE IF EXISTS credit_account;
DROP PROCEDURE IF EXISTS receive_purchase;
DROP PROCEDURE IF EXISTS ship_order;

DELIMITER $$
CREATE TRIGGER books_inventory_insert AFTER INSERT ON books FOR EACH ROW
BEGIN
  IF NEW.stock > 0 THEN
    INSERT INTO inventory_movements (book_id, quantity_delta, stock_after)
      VALUES (NEW.id, NEW.stock, NEW.stock);
  END IF;
END$$

CREATE TRIGGER books_inventory_update AFTER UPDATE ON books FOR EACH ROW
BEGIN
  IF NEW.stock <> OLD.stock THEN
    INSERT INTO inventory_movements (book_id, quantity_delta, stock_after)
      VALUES (NEW.id, NEW.stock - OLD.stock, NEW.stock);
  END IF;
END$$

CREATE PROCEDURE credit_account(IN p_id BIGINT, IN p_amount DECIMAL(12,2))
BEGIN
  DECLARE v_balance DECIMAL(12,2);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
  START TRANSACTION;
  IF p_amount IS NULL OR p_amount <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'INVALID_AMOUNT';
  END IF;
  UPDATE accounts SET balance = balance + p_amount WHERE id = p_id AND role = 'customer';
  IF ROW_COUNT() = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'CUSTOMER_NOT_FOUND';
  END IF;
  SELECT balance INTO v_balance FROM accounts WHERE id = p_id;
  INSERT INTO balance_entries (account_id, amount, balance_after) VALUES (p_id, p_amount, v_balance);
  COMMIT;
END$$

CREATE PROCEDURE receive_purchase(IN p_id BIGINT)
BEGIN
  DECLARE v_book BIGINT DEFAULT NULL;
  DECLARE v_qty INT;
  DECLARE v_status VARCHAR(12);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
  START TRANSACTION;
  SELECT book_id, quantity, status INTO v_book, v_qty, v_status
    FROM purchase_orders WHERE id = p_id FOR UPDATE;
  IF v_book IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'PURCHASE_NOT_FOUND';
  END IF;
  IF v_status = 'received' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ALREADY_RECEIVED';
  END IF;
  UPDATE books SET stock = stock + v_qty WHERE id = v_book;
  DELETE FROM manual_shortages WHERE book_id = v_book AND quantity <= v_qty;
  UPDATE manual_shortages SET quantity = quantity - v_qty WHERE book_id = v_book;
  UPDATE purchase_orders SET status = 'received', received_at = CURRENT_TIMESTAMP WHERE id = p_id;
  COMMIT;
END$$

CREATE PROCEDURE ship_order(IN p_id BIGINT, IN p_carrier VARCHAR(80), IN p_tracking VARCHAR(100))
BEGIN
  DECLARE v_customer BIGINT DEFAULT NULL;
  DECLARE v_total DECIMAL(12,2);
  DECLARE v_status VARCHAR(12);
  DECLARE v_balance DECIMAL(12,2);
  DECLARE v_level TINYINT;
  DECLARE v_limit DECIMAL(12,2);
  DECLARE v_book BIGINT;
  DECLARE v_qty INT;
  DECLARE v_done BOOLEAN DEFAULT FALSE;
  DECLARE v_items CURSOR FOR SELECT book_id, quantity FROM order_lines WHERE order_id = p_id ORDER BY book_id;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = TRUE;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
  START TRANSACTION;
  SELECT customer_id, total, status INTO v_customer, v_total, v_status FROM orders WHERE id = p_id FOR UPDATE;
  IF v_customer IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ORDER_NOT_FOUND';
  END IF;
  IF v_status = 'shipped' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ALREADY_SHIPPED';
  END IF;
  IF v_total <= 0 OR NOT EXISTS (SELECT 1 FROM order_lines WHERE order_id = p_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'EMPTY_ORDER';
  END IF;
  IF CHAR_LENGTH(TRIM(COALESCE(p_carrier, ''))) = 0 OR CHAR_LENGTH(TRIM(COALESCE(p_tracking, ''))) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'INVALID_SHIPMENT';
  END IF;
  SELECT balance, credit_level, credit_limit INTO v_balance, v_level, v_limit
    FROM accounts WHERE id = v_customer AND role = 'customer' FOR UPDATE;
  IF v_done OR (v_level < 5 AND v_balance - v_total < -v_limit) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'INSUFFICIENT_BALANCE';
  END IF;
  OPEN v_items;
  items: LOOP
    FETCH v_items INTO v_book, v_qty;
    IF v_done THEN LEAVE items; END IF;
    UPDATE books SET stock = stock - v_qty WHERE id = v_book AND stock >= v_qty;
    IF ROW_COUNT() <> 1 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'INSUFFICIENT_STOCK';
    END IF;
  END LOOP;
  CLOSE v_items;
  UPDATE accounts SET balance = balance - v_total WHERE id = v_customer;
  INSERT INTO balance_entries (account_id, order_id, amount, balance_after)
    VALUES (v_customer, p_id, -v_total, v_balance - v_total);
  INSERT INTO shipments (order_id, carrier, tracking_no) VALUES (p_id, p_carrier, p_tracking);
  UPDATE orders SET status = 'shipped' WHERE id = p_id;
  COMMIT;
END$$
DELIMITER ;
