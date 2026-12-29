# Lab 105 : Sauvegarde, restauration et optimisation MySQL

## Prérequis
- Un serveur MySQL et un compte administrateur (`root`).
- Un terminal Linux (ou WSL sous Windows) pour `ls`, `gzip`, `chmod` et `cron`.

## Lancer le script
```bash
mysql -u root -p < lab105_sauvegarde_optimisation.sql
```
Le script supprime puis recrée `shop_db` : à utiliser uniquement sur une base de test.

## Étape 1 : Base de test
Création de `shop_db` avec les tables `customers` et `orders` (3 lignes chacune).

## Étape 2 : Stratégies de sauvegarde
| Type | Principe | Limite |
|---|---|---|
| Logique | Script SQL produit par `mysqldump` | Lente sur les grandes bases |
| Physique | Copie des fichiers de données (ex. Percona XtraBackup) | Moins portable |
| Incrémentale | Changements enregistrés dans le binary log | Restauration plus complexe |

Options utiles : `--single-transaction` (cohérence InnoDB), `--routines`, `--triggers`, `--add-drop-table`, `--databases`, `--ignore-table`.

Les commandes sont dans la partie 2 du fichier SQL. Ne pas garder les sauvegardes sur le même disque que le serveur.

## Étape 3 : Restauration
1. Préparer la cible (supprimer la base ou déplacer ses tables).
2. Importer : `mysql -u root -p < backup_shop_db.sql`
3. Vérifier avec `SELECT COUNT(*)`.

Erreurs courantes : « Table already exists » (`--add-drop-table`), « Access denied » (vérifier les droits), « Packet too large » (augmenter `max_allowed_packet`).

## Étape 4 : Automatisation
Enregistrer les identifiants dans `~/.my.cnf`, puis le protéger avec `chmod 600 ~/.my.cnf` :
```ini
[client]
user=root
password=votre_mot_de_passe
```

Script `backup_mysql.sh` :
```bash
#!/bin/bash
set -o pipefail   # détecte aussi un échec de mysqldump

DB_NAME="shop_db"
BACKUP_DIR="/var/backups/mysql"
DATE=$(date +%Y%m%d_%H%M%S)
BACKUP_FILE="${BACKUP_DIR}/${DB_NAME}_${DATE}.sql.gz"

mkdir -p "${BACKUP_DIR}" || exit 1

if mysqldump --single-transaction --databases "${DB_NAME}" | gzip > "${BACKUP_FILE}"; then
    echo "Sauvegarde réussie : ${BACKUP_FILE}"
    find "${BACKUP_DIR}" -name "${DB_NAME}_*.sql.gz" -mtime +7 -delete
else
    echo "Échec de la sauvegarde" >&2
    rm -f "${BACKUP_FILE}"
    exit 1
fi
```
```bash
chmod +x backup_mysql.sh
crontab -e
# Tous les jours à 2h :
0 2 * * * /chemin/vers/backup_mysql.sh >> /var/log/mysql_backup.log 2>&1
```
L'utilisateur du cron doit pouvoir écrire dans les dossiers de sauvegarde et de log, et le fichier `.my.cnf` doit être le sien.

Sécurité : chiffrer les sauvegardes, surveiller les logs, stocker une copie à distance (S3, NAS).

## Étape 5 : Optimisation avec EXPLAIN
- `type`, du meilleur au pire : `system`, `const`, `eq_ref`, `ref`, `range`, `index`, `ALL`.
- `key` : index utilisé ; `rows` : lignes estimées ; `Extra` : détails.

Index créés : simple (`customer_id`), composite (`customer_id, status`), couvrant (`status, customer_id, total`). Un index accélère les lectures mais ralentit les écritures.

## Étape 6 : Slow Query Log
Il enregistre les requêtes plus lentes que `long_query_time`. Comparer `Rows_examined` à `Rows_sent`. Avec seulement 3 lignes, la requête ne dépassera normalement pas 1 seconde et n'apparaîtra donc pas dans le log.

## Étape 7 : Schéma
- 1FN : valeurs atomiques.
- 2FN : pas de dépendance partielle à la clé.
- 3FN : pas de dépendance transitive.
- Dénormalisation : copier `customer_name` dans `orders` évite un `JOIN`, mais crée une redondance.
- Choisir le plus petit type adapté (ex. `TINYINT`).

## Remarques sur l'énoncé
- `RENAME DATABASE` n'existe pas dans MySQL : remplacé par `RENAME TABLE`.
- Sans `--databases`, le fichier ne sélectionne aucune base à la restauration.
- `mysqlpump` fait des sauvegardes logiques, pas physiques.
- `mysqldump` seul ne fait pas de sauvegarde incrémentale.
- La clé étrangère crée déjà un index sur `customer_id` : le premier `EXPLAIN` peut ne pas afficher `ALL`.
- Sur une table minuscule, MySQL peut préférer un scan complet même avec un index.
- L'index `(total, order_date)` ne supprime pas forcément le tri sur `order_date`.

## Pour aller plus loin
Tests réguliers de restauration, monitoring (Prometheus, Grafana), `innodb_buffer_pool_size`, réplication.
