-- =====================================================================
-- Lab 105 : Sauvegarde, restauration et optimisation MySQL
-- Exécution : mysql -u root -p < lab105_sauvegarde_optimisation.sql
-- Les commandes shell sont en commentaire : à lancer dans le terminal.
-- ATTENTION : la partie 1 supprime puis recrée shop_db (base de test).
-- =====================================================================

-- ---------- 1. Base de test (setup_test_db.sql) ----------
DROP DATABASE IF EXISTS shop_db;
CREATE DATABASE shop_db;
USE shop_db;

CREATE TABLE customers (
    id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    email VARCHAR(100) UNIQUE NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE orders (
    id INT AUTO_INCREMENT PRIMARY KEY,
    customer_id INT NOT NULL,
    total DECIMAL(10, 2) NOT NULL,
    status ENUM('pending', 'shipped', 'delivered') DEFAULT 'pending',
    order_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (customer_id) REFERENCES customers(id)
);

INSERT INTO customers (name, email) VALUES
('Alice Martin', 'alice@example.com'),
('Bob Smith', 'bob@example.com'),
('Charlie Brown', 'charlie@example.com');

INSERT INTO orders (customer_id, total, status) VALUES
(1, 150.50, 'delivered'),
(2, 200.00, 'shipped'),
(3, 75.25, 'pending');

SELECT COUNT(*) FROM customers;
SELECT COUNT(*) FROM orders;

-- Base vide, utilisée par l'exemple de sauvegarde multiple
CREATE DATABASE IF NOT EXISTS analytics_db;

-- ---------- 2. Sauvegardes (terminal) ----------
-- Simple (--databases ajoute CREATE DATABASE et USE au fichier) :
--   mysqldump -u root -p --databases shop_db > backup_shop_db.sql
--   ls -lh backup_shop_db.sql
-- Optimisée :
--   mysqldump -u root -p --single-transaction --routines --triggers --add-drop-table --databases shop_db > backup_shop_db.sql
-- Une seule table :
--   mysqldump -u root -p shop_db customers > backup_customers_only.sql
-- Plusieurs bases :
--   mysqldump -u root -p --databases shop_db analytics_db > backup_multiple_dbs.sql
-- Compressée :
--   mysqldump -u root -p --databases shop_db | gzip > backup_shop_db.sql.gz
-- En excluant une table :
--   mysqldump -u root -p --ignore-table=shop_db.temp_logs shop_db > backup_no_logs.sql
-- Nom avec date et heure :
--   mysqldump -u root -p --databases shop_db > backup_shop_db_$(date +%Y%m%d_%H%M).sql

-- ---------- 3. Restauration ----------
-- Option 1 (DANGEREUX) :
--   DROP DATABASE IF EXISTS shop_db;
-- Option 2 : MySQL n'a pas RENAME DATABASE, on déplace les tables :
--   CREATE DATABASE shop_db_old;
--   RENAME TABLE shop_db.customers TO shop_db_old.customers,
--                shop_db.orders    TO shop_db_old.orders;
-- Restaurer (terminal) :
--   mysql -u root -p < backup_shop_db.sql
--   gunzip -c backup_shop_db.sql.gz | mysql -u root -p
-- Vérifier :
USE shop_db;
SELECT COUNT(*) FROM customers;
SELECT * FROM orders LIMIT 5;

-- ---------- 4. EXPLAIN et index ----------
EXPLAIN SELECT * FROM orders WHERE customer_id = 1;
SHOW INDEX FROM orders;
CREATE INDEX idx_orders_customer_id ON orders(customer_id);
EXPLAIN SELECT * FROM orders WHERE customer_id = 1;

-- Index composite
CREATE INDEX idx_orders_customer_status ON orders(customer_id, status);

-- ---------- 5. GROUP BY / ORDER BY et index couvrant ----------
EXPLAIN SELECT customer_id, SUM(total) AS total_spent
FROM orders
WHERE status = 'delivered'
GROUP BY customer_id
ORDER BY total_spent DESC;

CREATE INDEX idx_orders_status_customer ON orders(status, customer_id, total);

EXPLAIN SELECT customer_id, SUM(total) AS total_spent
FROM orders
WHERE status = 'delivered'
GROUP BY customer_id
ORDER BY total_spent DESC;

EXPLAIN FORMAT=JSON SELECT customer_id, SUM(total) AS total_spent
FROM orders
WHERE status = 'delivered'
GROUP BY customer_id
ORDER BY total_spent DESC;

-- ---------- 6. Slow Query Log ----------
SET GLOBAL slow_query_log = 'ON';
SET GLOBAL long_query_time = 1;
SET SESSION long_query_time = 1;  -- pour la session en cours
-- À activer sous Linux si le dossier existe et est accessible à MySQL :
-- SET GLOBAL slow_query_log_file = '/var/log/mysql/slow.log';

EXPLAIN SELECT * FROM orders WHERE total > 100 ORDER BY order_date DESC;
CREATE INDEX idx_orders_total_date ON orders(total, order_date);
EXPLAIN SELECT * FROM orders WHERE total > 100 ORDER BY order_date DESC;
SELECT * FROM orders WHERE total > 100 ORDER BY order_date DESC;

-- ---------- 7. Schéma : dénormalisation ----------
ALTER TABLE orders ADD COLUMN customer_name VARCHAR(100);

UPDATE orders o
JOIN customers c ON o.customer_id = c.id
SET o.customer_name = c.name;

SELECT * FROM orders;
