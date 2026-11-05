# infra-bundle

infra 的**安装入口**：元包 `myloveou-infra` + 安装脚本 + 版本矩阵 + 项目文档。

## 安装

```powershell
.\scripts\install-infra.ps1 -Feature platforms -Version v0.5.0
```

```bash
./scripts/install-infra.sh --feature platforms --version v0.5.0
```

脚本默认从 `MyLoveou/infra-bundle` 的 Release 下载 wheels；本仓 Release 汇总各仓产物（矩阵见 `versions.toml`）。

## 直接作为项目依赖

```bash
pip install myloveou-infra-core==0.5.0
pip install myloveou-infra-service==0.5.0
```

包间依赖使用 `~=0.5.0` 兼容区间。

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

## 文档

- [对外接口文档](docs/接口文档.md)
- [技术调研与决策记录](docs/技术调研与决策记录.md)
- [仓库拆分方案](docs/仓库拆分方案.md)
- [ComfyUI 集成方案](docs/ComfyUI集成方案.md)
- [拆仓前的 README（历史）](docs/README-legacy.md)

## 目录

```
config/    config.example.toml（服务配置示例）
docs/      文档与生成的目录产物
scripts/   install-infra.ps1 / install-infra.sh
versions.toml  版本矩阵
```