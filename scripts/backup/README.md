# 网站数据备份脚本

服务器上每日运行：MySQL 逻辑导出 + 上传媒体卷 + 部署配置 → restic 仓库（云端）。
仓库是**标准 restic**，脱离本脚本也能 `restic restore`。

## 部署（服务器，Ubuntu）

```bash
# 1. 装 restic（或从 GitHub Releases 下静态二进制）
sudo apt update && sudo apt install -y restic

# 2. 放脚本
sudo install -m 755 website-backup.sh website-restore.sh /usr/local/bin/
sudo mkdir -p /etc/infra-backup /var/lib/infra-backup
sudo install -m 600 backup.env.example /etc/infra-backup/backup.env
sudo editor /etc/infra-backup/backup.env      # 填 APP_DIR / 仓库地址 / 卷名

# 3. restic 密码（离线保管一份，别只留在这台机器上）
head -c 32 /dev/urandom | base64 > /tmp/restic.pass
sudo install -m 600 /tmp/restic.pass /etc/infra-backup/restic.pass
rm -f /tmp/restic.pass

# 4. 初始化仓库（只做一次）
sudo RESTIC_PASSWORD_FILE=/etc/infra-backup/restic.pass \
     restic -r "$(grep ^RESTIC_REPOSITORY /etc/infra-backup/backup.env | cut -d= -f2-)" init

# 5. 手动跑一次，确认能出快照
sudo BACKUP_ENV=/etc/infra-backup/backup.env /usr/local/bin/website-backup.sh
cat /var/lib/infra-backup/website-status.json

# 6. 启用每日定时
sudo cp infra-backup.service infra-backup.timer /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now infra-backup.timer
systemctl list-timers infra-backup.timer
```

## 恢复演练（必须真做一次）

```bash
# 在任意机器（本机也行，只要有只读密钥）
export RESTIC_REPOSITORY=s3:...
export RESTIC_PASSWORD_FILE=./restic.pass
./website-restore.sh list
./website-restore.sh check
./website-restore.sh latest /tmp/restore-drill
```

演练判据（缺一不可）：

1. `list` 能看到最近一次快照，时间接近预期；
2. `check` 通过；
3. `latest` 恢复出 `db.sql.gz` 与媒体目录，`gzip -t` 通过；
4. 把 `db.sql.gz` **真的导进一个临时 MySQL**，表数量与线上一致（`SELECT COUNT(*) FROM information_schema.tables WHERE table_schema=...`）；
5. 抽查一张上传图能从恢复出的媒体目录打开。

## 自测（不需要 docker / restic）

```bash
bash scripts/backup/selftest.sh
```

用 docker 与 restic 的桩跑两条路径：正常（断言快照 ID、文件数、dump 大小、restic 入参）
与失败（dump 过小 → 退出码 4 且状态文件记 error）。依赖 `bash` + `python3`。

## 设计约束

- 只依赖 `restic`、`docker`、coreutils；不引入 Python。
- 数据库密码不从宿主机配置读取：脚本在容器内用容器自己的 `MYSQL_ROOT_PASSWORD`。
- prune 默认不在服务器做（`PRUNE_ON_RUNNER=0`），避免占服务器上行带宽；由本机开机时执行。
- 每次运行写 `website-status.json`（成功/失败、快照 ID、dump 字节数），供本机 viewer 与启动器读取。
- 失败退出码：2 配置/工具缺失、3 数据库未运行、4 dump 失败或过小、5 媒体卷目录缺失。

## 本机侧（viewer，开机跑）

```bash
export RESTIC_REPOSITORY=s3:...
export RESTIC_PASSWORD_FILE=./restic.pass
restic snapshots --tag website --latest 1          # 上次备份时间
restic check --read-data-subset=5%                 # 每周
restic forget --tag website --keep-daily 14 --keep-weekly 8 --keep-monthly 12 --prune
```

启动器接入时只需要读 `website-status.json`（或直接 `restic snapshots`），显示"上次备份多久前 / 最近是否失败"。
