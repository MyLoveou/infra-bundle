#!/usr/bin/env bash
# 网站数据恢复：列快照 / 恢复到目录 / 打印后续导入步骤。
# 只读操作，可用于任何持有只读密钥的机器。

set -Eeuo pipefail

ENV_FILE="${BACKUP_ENV:-/etc/infra-backup/backup.env}"
if [[ -f "$ENV_FILE" ]]; then
  # shellcheck disable=SC1090
  set -a; . "$ENV_FILE"; set +a
fi

: "${RESTIC_REPOSITORY:?RESTIC_REPOSITORY 必填（可从 backup.env 读取）}"
: "${RESTIC_PASSWORD_FILE:?RESTIC_PASSWORD_FILE 必填}"
TAG="${TAG:-website}"
MEDIA_VOLUME="${MEDIA_VOLUME:-}"
APP_DIR="${APP_DIR:-/srv/recommend-platform}"

usage() {
  cat <<'EOF'
用法：
  website-restore.sh list                      列出该仓库里的网站快照
  website-restore.sh check                     校验仓库（抽样读数据）
  website-restore.sh latest <目标目录>         恢复最近一次快照到目录
  website-restore.sh <快照ID> <目标目录>       恢复指定快照
EOF
}

show_next_steps() {
  local dest="$1"
  local media="${MEDIA_VOLUME:-<媒体卷名>}"
  cat <<EOF

已恢复到：$dest

后续步骤（在新机器上执行）：
  1. 还原部署目录
     cp -a "$dest$APP_DIR/deploy"                       "$APP_DIR"/
     cp -a "$dest$APP_DIR/docker-compose.prod.yml"       "$APP_DIR"/
     cp -a "$dest$APP_DIR/.env"                          "$APP_DIR"/
  2. 建卷并还原媒体
     docker volume create $media
     docker run --rm -v "$media":/dst \\
       -v "$dest/var/lib/docker/volumes/$media/_data":/src \\
       alpine sh -c 'cp -a /src/. /dst/'
  3. 导入数据库（compose 起来之后）
     find "$dest" -name 'db.sql.gz' -print -quit | xargs gunzip -c | \\
       docker exec -i \$(docker compose -f docker-compose.prod.yml ps -q db) \\
         sh -c 'exec mysql -uroot -p"\$MYSQL_ROOT_PASSWORD" "\$MYSQL_DATABASE"'
  4. 起站并抽查：健康检查、上传图能否打开、后台能登录
EOF
}

cmd="${1:-list}"

case "$cmd" in
  list)
    restic snapshots --tag "$TAG"
    ;;
  check)
    restic check --read-data-subset="${CHECK_SUBSET:-5%}"
    ;;
  latest)
    dest="${2:?需要目标目录}"
    mkdir -p "$dest"
    restic restore latest --tag "$TAG" --target "$dest"
    show_next_steps "$dest"
    ;;
  *)
    dest="${2:?需要目标目录}"
    mkdir -p "$dest"
    restic restore "$cmd" --target "$dest"
    show_next_steps "$dest"
    ;;
esac
