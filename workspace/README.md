# 工作区清单（GitMove）

`workspace.toml` 是 infra 多仓工作区的声明，供 GitMove 作为 Member 管理：

- 9 个仓库：core / platforms / service / media / audio / toolbox / web / video / bundle
- 双盘资产备份：`e`（E:/backup/infra-restic）与 `d`（D:/Project/_backup/infra-restic）

## 使用

```powershell
# 把本文件复制到工作区根（D:\Project\infra\workspace.toml）
Copy-Item workspace\workspace.toml D:\Project\infra\ -Force

# 只读检查
gitmove-core -C D:\Project\infra ws status
gitmove-core -C D:\Project\infra audit --all

# 资产备份
gitmove-core -C D:\Project\infra asset backup
gitmove-core -C D:\Project\infra asset snapshots

# 跨仓修订（记录各成员 HEAD）
gitmove-core -C D:\Project\infra commit -m "..."

# MCP（stdio）
gitmove-core -C D:\Project\infra mcp
```

## 注意

- restic 密码在 `D:\Project\_archive\restic.pass`，**不在任何仓库里**；丢失密码等于备份不可恢复，请另行妥善保管。
- `workspace.lock.toml` 由 GitMove 生成，记录每个成员的精确 commit。