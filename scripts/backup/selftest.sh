#!/usr/bin/env bash
# 离线自测：用 docker / restic 的桩验证 website-backup.sh 的控制流与状态文件。
# 不接触真实仓库、不需要 docker；断言正常路径与"dump 过小"失败路径。
set -Eeuo pipefail

SCRIPTS="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d /tmp/backup-selftest.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT

mkdir -p "$WORK/bin" "$WORK/app/deploy" "$WORK/vol/_data" "$WORK/out"
echo "SELECT 1;" > "$WORK/vol/_data/a.txt"
echo "secret" > "$WORK/app/.env"
echo "services: {}" > "$WORK/app/docker-compose.prod.yml"
echo "server {}" > "$WORK/app/deploy/nginx.conf"

cat > "$WORK/bin/docker" <<EOF
#!/usr/bin/env bash
case "\$1" in
  compose) echo cid123 ;;
  exec)
    printf 'CREATE TABLE t (id int, payload text);\n'
    i=0
    while [ \$i -lt 4000 ]; do
      printf "INSERT INTO t VALUES (%d, 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa');\n" \$i
      i=\$((i+1))
    done
    echo "mysqldump: [Warning] stub" >&2
    ;;
  volume) echo "$WORK/vol" ;;
  *) echo "unexpected docker \$*" >&2; exit 9 ;;
esac
EOF

cat > "$WORK/bin/restic" <<EOF
#!/usr/bin/env bash
echo "\$*" >> "$WORK/restic-calls.log"
case "\$1" in
  backup) echo '{"message_type":"summary","snapshot_id":"deadbeefcafe1234","total_files_processed":42,"total_bytes_processed":123456}' ;;
  forget) echo "forget ok" ;;
  *) echo "unexpected restic \$*" >&2; exit 9 ;;
esac
EOF

chmod +x "$WORK/bin/docker" "$WORK/bin/restic"

cat > "$WORK/backup.env" <<EOF
APP_DIR=$WORK/app
COMPOSE_FILE=docker-compose.prod.yml
DB_SERVICE=db
DB_NAME=recommend_platform
MEDIA_VOLUME=recommend-platform_media_prod
RESTIC_REPOSITORY=$WORK/out
RESTIC_PASSWORD_FILE=$WORK/restic.pass
KEEP_DAILY=3
STATUS_FILE=$WORK/status.json
STAGE_DIR=$WORK/stage
EOF

echo "password" > "$WORK/restic.pass"

echo "== 正常路径 =="
PATH="$WORK/bin:$PATH" BACKUP_ENV="$WORK/backup.env" "$SCRIPTS/website-backup.sh"
echo "status: $(cat "$WORK/status.json")"

python3 - "$WORK/status.json" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
assert data["status"] == "ok", data
assert data["snapshot"] == "deadbeefcafe1234", data
assert data["files"] == 42, data
assert data["dump_bytes"] > 1024, data
print("status.json 校验通过")
PY

echo "== restic 调用参数 =="
cat "$WORK/restic-calls.log"

echo "== 失败路径：dump 过小 =="
cat > "$WORK/bin/docker" <<EOF
#!/usr/bin/env bash
case "\$1" in
  compose) echo cid123 ;;
  exec) printf 'x' ;;
  volume) echo "$WORK/vol" ;;
esac
EOF
chmod +x "$WORK/bin/docker"
set +e
PATH="$WORK/bin:$PATH" BACKUP_ENV="$WORK/backup.env" "$SCRIPTS/website-backup.sh" >/dev/null 2>&1
code=$?
set -e
echo "exit=$code"
python3 - "$WORK/status.json" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
assert data["status"] == "error", data
assert data["exit"] == 4, data
print("失败状态校验通过")
PY
