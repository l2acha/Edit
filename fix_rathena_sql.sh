#!/usr/bin/env bash
set -e

RATHENA_DIR="/root/rathena"
CONF_DIR="$RATHENA_DIR/conf"
DB_NAME="ragnarok"
DB_USER="ragnarok"
DB_PASS="123456"
DB_HOST="127.0.0.1"
DB_PORT="3306"

echo "==> 1) Ensure MariaDB user/database privileges"
mysql -u root <<EOF
CREATE DATABASE IF NOT EXISTS ${DB_NAME};
DROP USER IF EXISTS '${DB_USER}'@'localhost';
CREATE USER '${DB_USER}'@'localhost' IDENTIFIED BY '${DB_PASS}';
GRANT ALL PRIVILEGES ON ${DB_NAME}.* TO '${DB_USER}'@'localhost';
FLUSH PRIVILEGES;
EOF

echo "==> 2) Backup existing config files"
cp -f "$CONF_DIR/inter_athena.conf" "$CONF_DIR/inter_athena.conf.bak.$(date +%Y%m%d-%H%M%S)" || true
cp -f "$CONF_DIR/login_athena.conf" "$CONF_DIR/login_athena.conf.bak.$(date +%Y%m%d-%H%M%S)" || true
cp -f "$CONF_DIR/char_athena.conf" "$CONF_DIR/char_athena.conf.bak.$(date +%Y%m%d-%H%M%S)" || true
cp -f "$CONF_DIR/map_athena.conf" "$CONF_DIR/map_athena.conf.bak.$(date +%Y%m%d-%H%M%S)" || true

echo "==> 3) Force inter-server userid/passwd"
sed -i 's/^userid: .*/userid: '"$DB_USER"'/' "$CONF_DIR/login_athena.conf"
sed -i 's/^passwd: .*/passwd: '"$DB_PASS"'/' "$CONF_DIR/login_athena.conf"

sed -i 's/^userid: .*/userid: '"$DB_USER"'/' "$CONF_DIR/char_athena.conf"
sed -i 's/^passwd: .*/passwd: '"$DB_PASS"'/' "$CONF_DIR/char_athena.conf"

sed -i 's/^userid: .*/userid: '"$DB_USER"'/' "$CONF_DIR/map_athena.conf"
sed -i 's/^passwd: .*/passwd: '"$DB_PASS"'/' "$CONF_DIR/map_athena.conf"

echo "==> 4) Rewrite SQL section in inter_athena.conf"
python3 - <<'PY'
from pathlib import Path
p = Path("/root/rathena/conf/inter_athena.conf")
text = p.read_text(encoding="utf-8", errors="ignore")

# Normalize line endings
text = text.replace("\r\n", "\n")

replacements = {
    "userid:": "userid: ragnarok",
    "passwd:": "passwd: 123456",
    "use_sql_db:": "use_sql_db: yes",
    "db_hostname:": "db_hostname: 127.0.0.1",
    "db_port:": "db_port: 3306",
    "db_username:": "db_username: ragnarok",
    "db_password:": "db_password: 123456",
    "db_database:": "db_database: ragnarok",
}

lines = text.split("\n")
out = []
seen = set()

for line in lines:
    stripped = line.strip()
    replaced = False
    for key, value in replacements.items():
        if stripped.startswith(key):
            out.append(value)
            seen.add(key)
            replaced = True
            break
    if not replaced:
        out.append(line)

# Append any missing keys
missing = [v for k, v in replacements.items() if k not in seen]
if missing:
    out.append("")
    out.append("// Auto-added SQL settings")
    out.extend(missing)

p.write_text("\n".join(out), encoding="utf-8")
PY

echo "==> 5) Import SQL files"
mysql -u root "$DB_NAME" < "$RATHENA_DIR/sql-files/main.sql"
mysql -u root "$DB_NAME" < "$RATHENA_DIR/sql-files/logs.sql"

echo "==> 6) Quick DB login test"
mysql -u "$DB_USER" -p"$DB_PASS" -e "SHOW DATABASES;" >/dev/null

echo "==> 7) Restart rAthena"
cd "$RATHENA_DIR"
./athena-start stop || true
sleep 2
./athena-start start

echo
echo "========== DONE =========="
echo "If successful, you should see:"
echo "  login-server started"
echo "  char-server started"
echo "  map-server started"
echo
echo "Useful check:"
echo "  grep -nE 'use_sql_db|db_host|db_hostname|db_port|db_user|db_username|db_pass|db_password|db_database|userid:|passwd:' /root/rathena/conf/inter_athena.conf /root/rathena/conf/login_athena.conf /root/rathena/conf/char_athena.conf /root/rathena/conf/map_athena.conf"
