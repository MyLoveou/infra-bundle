#!/usr/bin/env bash
# 网站数据备份：MySQL dump + 上传媒体卷 + 部署配置 → restic 仓库。
# 设计：不写死服务器路径与凭据，全部走 backup.env；仓库是标准 restic，脱离本脚本也能恢复。

set -Eeuo pipefail

ENV_FILE="${BACKUP_ENV:-/etc/infra-backup/backup.env}"
if [[ ! -f "$ENV_FILE" ]]; then
  echo "[backup] 找不到配置文件：$ENV_FILE" >&2
  exit 2
fi
# shellcheck disable=SC1090
set -a; . "$ENV_FILE"; set +a

: "${APP_DIR:?APP_DIR 必填}"
: "${RESTIC_REPOSITORY:?RESTIC_REPOSITORY 必填}"
: "${RESTIC_PASSWORD_FILE:?RESTIC_PASSWORD_FILE 必填}"

COMPOSE_FILE="${COMPOSE_FILE:-docker-compose.prod.yml}"
DB_SERVICE="${DB_SERVICE:-db}"
DB_NAME="${DB_NAME:-recommend_platform}"
MEDIA_VOLUME="${MEDIA_VOLUME:?MEDIA_VOLUME 必填}"
KEEP_DAILY="${KEEP_DAILY:-14}"
KEEP_WEEKLY="${KEEP_WEEKLY:-8}"
KEEP_MONTHLY="${KEEP_MONTHLY:-12}"
STATUS_FILE="${STATUS_FILE:-/var/lib/infra-backup/website-status.json}"
STAGE_DIR="${STAGE_DIR:-/var/lib/infra-backup/stage}"
TAG="${TAG:-website}"

STAGE=""
STARTED_AT="$(date -Is)"
finish() {
  local code=$?
  [[ -n "$STAGE" && -d "$STAGE" ]] && rm -rf "$STAGE"
  if (( code != 0 )); then
    mkdir -p "$(dirname "$STATUS_FILE")"
    printf '{"tool":"website","status":"error","exit":%d,"started_at":"%s","finished_at":"%s","host":"%s"}\n' \
      "$code" "$STARTED_AT" "$(date -Is)" "$(hostname -s)" > "$STATUS_FILE"
    echo "[backup] 失败，已写入状态文件：$STATUS_FILE" >&2
  fi
  exit "$code"
}
trap finish EXIT

log() { echo "[backup] $*"; }

command -v restic >/dev/null || { echo "[backup] 未安装 restic" >&2; exit 2; }
command -v docker >/dev/null || { echo "[backup] 未安装 docker" >&2; exit 2; }

cd "$APP_DIR"

CONTAINER="$(docker compose -f "$COMPOSE_FILE" ps -q "$DB_SERVICE" || true)"
if [[ -z "$CONTAINER" ]]; then
  log "数据库服务 $DB_SERVICE 未运行（docker compose -f $COMPOSE_FILE ps -q $DB_SERVICE 为空）"
  exit 3
fi

STAGE="$(mkdir -p "$STAGE_DIR" && mktemp -d "$STAGE_DIR/run-$(date +%Y%m%d-%H%M%S).XXXX")"
DUMP="$STAGE/db.sql.gz"

log "导出 MySQL：$DB_NAME"
# 密码用容器内已有的 MYSQL_ROOT_PASSWORD，不落在宿主机配置里
docker exec -e DUMP_DB="$DB_NAME" "$CONTAINER" sh -c \
  'exec mysqldump --single-transaction --quick --routines --events -uroot -p"$MYSQL_ROOT_PASSWORD" "$DUMP_DB"' \
  2> "$STAGE/mysqldump.err" | gzip -1 > "$DUMP"

if ! gzip -t "$DUMP" 2>/dev/null; then
  log "dump 不是有效 gzip，中止（见 $STAGE/mysqldump.err）"
  cat "$STAGE/mysqldump.err" >&2 || true
  exit 4
fi
DUMP_BYTES="$(stat -c %s "$DUMP")"
if (( DUMP_BYTES < 1024 )); then
  log "dump 过小（${DUMP_BYTES} 字节），疑似失败，中止"
  exit 4
fi
log "dump 完成：$(numfmt --to=iec "$DUMP_BYTES" 2>/dev/null || echo "$DUMP_BYTES")"

MEDIA_MOUNT="$(docker volume inspect -f '{{ .Mountpoint }}' "$MEDIA_VOLUME")"
if [[ ! -d "$MEDIA_MOUNT" ]]; then
  log "媒体卷目录不存在：$MEDIA_MOUNT"
  exit 5
fi
log "媒体卷：$MEDIA_MOUNT"

CONFIG_PATHS=()
[[ -d "$APP_DIR/deploy" ]] && CONFIG_PATHS+=("$APP_DIR/deploy")
[[ -f "$APP_DIR/$COMPOSE_FILE" ]] && CONFIG_PATHS+=("$APP_DIR/$COMPOSE_FILE")
[[ -f "$APP_DIR/.env" ]] && CONFIG_PATHS+=("$APP_DIR/.env")

log "写入 restic 仓库：$RESTIC_REPOSITORY"
SNAP_RAW="$STAGE/restic-backup.json"
restic backup --json --tag "$TAG" --host "$(hostname -s)" \
  "$DUMP" "$MEDIA_MOUNT" "${CONFIG_PATHS[@]}" > "$SNAP_RAW"

SNAPSHOT_ID="$(sed -n 's/.*"snapshot_id":"\([a-f0-9]*\)".*/\1/p' "$SNAP_RAW" | head -n1)"
SNAP_FILES="$(sed -n 's/.*"total_files_processed":\([0-9]*\).*/\1/p' "$SNAP_RAW" | head -n1)"

if [[ "${PRUNE_ON_RUNNER:-0}" == "1" ]]; then
  log "按保留策略清理（prune 由本机执行）"
  restic forget --tag "$TAG" --keep-daily "$KEEP_DAILY" --keep-weekly "$KEEP_WEEKLY" \
    --keep-monthly "$KEEP_MONTHLY" --prune
else
  log "跳过 prune（PRUNE_ON_RUNNER=0，保留策略交给本机）"
fi

mkdir -p "$(dirname "$STATUS_FILE")"
printf '{"tool":"website","status":"ok","started_at":"%s","finished_at":"%s","host":"%s","snapshot":"%s","files":%s,"dump_bytes":%s,"media_mount":"%s"}\n' \
  "$STARTED_AT" "$(date -Is)" "$(hostname -s)" "${SNAPSHOT_ID:-unknown}" "${SNAP_FILES:-0}" "$DUMP_BYTES" "$MEDIA_MOUNT" \
  > "$STATUS_FILE"
log "完成，快照 ${SNAPSHOT_ID:-unknown}，状态写入 $STATUS_FILE"
