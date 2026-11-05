# infra-bundle

infra 的**安装入口**：元包 `myloveou-infra` + 安装脚本 + 版本矩阵。

## 安装

```powershell
.\scripts\install-infra.ps1 -Feature platforms -Version v0.5.0
```

```bash
./scripts/install-infra.sh --feature platforms --version v0.5.0
```

脚本默认从 `MyLoveou/infra-bundle` 的 Release 下载 wheels。本仓 Release 汇总了各仓的产物（`versions.toml` 记录矩阵），因此消费者只需要记住这一个仓库。

## 直接作为项目依赖

每个包也可以独立安装（从各自仓库的 Release）：

```bash
pip install myloveou-infra-core==0.5.0
pip install myloveou-infra-service==0.5.0
```

包间依赖使用兼容区间 `~=0.5.0`，`pip` 会自动解析传递依赖。

## 仓库矩阵

| 仓库 | 包 |
|---|---|
| infra-core | core |
| infra-platforms | platforms |
| infra-service | service |
| infra-media | media / metadata / watermark |
| infra-audio | audio |
| infra-toolbox | system / catalog / release / novels |
| infra-web | @infra/vue |
| infra-video | @infra/video |
| infra-bundle | myloveou-infra（本仓） |

完整映射见 `versions.toml`。
