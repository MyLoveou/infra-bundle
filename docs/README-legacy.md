# infra —— 通用二方基础设施

为其他项目（内部 / 二方）提供可复用的**二方包**与必要的**二方服务**，本仓库不承载具体业务。

## 定位

- 大部分能力是**无状态的纯方法**，以**二方包**形式提供，其他项目直接 `pip install` 后 `import` 使用；
- 只有**必须有状态 / 需集中调度**的部分（资源池、后台补量）才以**二方服务**（HTTP）形式提供。

| 形态 | 内容 | 使用方式 |
|---|---|---|
| **后端二方包** | `infra.core`（配置/日志/错误/网络代理）、`infra.platforms`（各站点适配器） | `from infra.platforms.xxx import XxxAdapter` |
| **后端二方服务** | `infra.pools`（资源池）、`infra.storage`（Redis）、`infra.api`（FastAPI + 后台补量） | HTTP `GET/POST /api/v1/...` |
| **前端二方包** | `@infra/vue`（Vue 3 通用方法、composables、组件） | npm 私有包 / git 依赖 |

> 站点适配器按需扩展（小说、视频、社交、电商……均可作为新的 `platforms` 适配器接入），不是只服务小说。

## 目录结构

```
packages/
  infra-core/           myloveou-infra-core      核心：config / logging / errors / network
  infra-platforms/      myloveou-infra-platforms 平台适配器
  infra-service/        myloveou-infra-service   资源池 + Redis + FastAPI
  infra-media/          myloveou-infra-media     图片放大 / 修复 / 锐化 CLI
  infra-metadata/       myloveou-infra-metadata  图片 / 视频元数据探测
  infra-watermark/      myloveou-infra-watermark 图片去水印（OpenCV / IOPaint / LaMa ONNX）
  infra-audio/          myloveou-infra-audio     音频 / 视频文案提取
  infra-system/         myloveou-infra-system    系统 / 多 GPU 信息
  infra-novels/         myloveou-infra-novels    可选小说工作流
  infra-catalog/        myloveou-infra-catalog   能力目录与静态浏览器
  infra-release/        myloveou-infra-release   一键发布 CLI
  infra/                myloveou-infra           元包（extras 聚合）
web/                    前端二方包：@infra/vue + playground
video/                  @infra/video 包 + reference app + JSON 渲染 CLI
tools/media/            本地超分工具二进制目录（默认不提交）
tests/                  测试
docs/                   接口文档 / 调研记录 / generated 能力目录
config/                 服务配置
```

## 在其它项目安装

Python 包通过 **GitHub Release wheels** 分发，不需要私有 PyPI。

推荐使用安装脚本：

```powershell
# 交互式选择功能
.\scripts\install-infra.ps1

# 直接指定
.\scripts\install-infra.ps1 -Feature platforms -Version v0.5.0
.\scripts\install-infra.ps1 -Feature service -Version v0.5.0
```

或手动安装：

```bash
gh release download v0.5.0 -R MyLoveou/infra -p "*.whl" -D .infra/wheels
pip install --find-links .infra/wheels --extra-index-url https://pypi.org/simple \
  "myloveou-infra-platforms==0.5.0"
```

私有仓库需要先 `gh auth login`，或设置 `GITHUB_TOKEN`（需要 repo 读权限）。

## 本地开发

```bash
git clone git@github.com:MyLoveou/infra.git
cd infra

pip install -e packages/infra-core \
  -e packages/infra-platforms \
  -e packages/infra-catalog \
  -e packages/infra-media \
  -e packages/infra-metadata \
  -e packages/infra-watermark \
  -e packages/infra-audio \
  -e packages/infra-system \
  -e packages/infra-novels \
  -e packages/infra-release \
  -e packages/infra-service \
  -e packages/infra

pip install -r requirements-dev.txt
pytest
```

启用能力目录自动更新钩子（提交前自动跑 `python -m infra.catalog` 并把 `docs/generated` 加入本次提交）：

```bash
git config core.hooksPath .githooks
```

CI 里仍保留 `python -m infra.catalog --check` 作为兜底。

临时沉淀（外部项目经验、一次性脚本）统一放 `D:\Project\temp`（跨项目独立仓），不要提交进本仓库。

作为库使用：

```python
import asyncio
from infra.platforms.fanqie.api import FanqieAdapter

async def main():
    adapter = FanqieAdapter()
    for book in await adapter.search("凡人修仙"):
        print(book["book_id"], book["book_name"])

asyncio.run(main())
```

启动服务：

```bash
cp config/config.example.toml config/config.toml
uvicorn infra.api.main:app --reload
```

服务默认监听 `127.0.0.1`，`api_key` 为空表示开发模式不鉴权。改为 `0.0.0.0` 或对外暴露前必须设置 `service.api_key`；浏览器直连时按需配置 `service.cors_origins`，限流可设置 `service.rate_limit_per_minute`。敏感配置也可用 `INFRA_SERVICE_API_KEY`、`INFRA_REDIS_URL` 等环境变量覆盖。

## 按功能安装

| 需要的能力 | 发行包 | 安装脚本参数 |
|---|---|---|
| 核心配置 / 日志 / 错误 / 网络 | `myloveou-infra-core` | `-Feature core` |
| 平台适配器 | `myloveou-infra-platforms` | `-Feature platforms` |
| 完整 HTTP 服务 | `myloveou-infra-service` | `-Feature service` |
| 图片放大 / 修复 / 锐化 CLI | `myloveou-infra-media` | `-Feature media` |
| 图片 / 视频元数据 | `myloveou-infra-metadata` | `-Feature metadata` |
| 图片去水印 | `myloveou-infra-watermark` | `-Feature watermark` |
| 音频 / 视频文案 | `myloveou-infra-audio` | `-Feature audio` |
| 系统 / 多 GPU 信息 | `myloveou-infra-system` | `-Feature system` |
| 可选小说工作流 | `myloveou-infra-novels` | `-Feature novels` |
| 能力目录 | `myloveou-infra-catalog` | `-Feature catalog` |
| 一键发布工具 | `myloveou-infra-release` | `-Feature release` |
| 全部 | `myloveou-infra[all]` | `-Feature all` |

安装脚本会下载对应 tag 的 wheels，再用：

```bash
pip install --find-links <wheels> --extra-index-url https://pypi.org/simple <package>==<version>
```

内部包从本地 wheels 解析，第三方依赖从 PyPI 拉取。私有仓库需要先 `gh auth login`，或设置 `GITHUB_TOKEN`。

前端按功能从子路径导入：

```bash
# 私有 npm
pnpm add @infra/vue vue vue-router

# 或从 GitHub Release 下载 tarball 后（文件名替换为实际版本）
pnpm add ./infra-vue-0.5.0.tgz

# 或直接从 GitHub 安装
pnpm add "git+ssh://git@github.com/MyLoveou/infra.git#path:/web/packages/vue" vue vue-router
```

```ts
import { createHttpClient } from '@infra/vue/core'
import { usePagedList } from '@infra/vue/composables'
import { AppListShell } from '@infra/vue/components'
import { vClickOutside } from '@infra/vue/directives'
```

## 发版

打 tag 后 GitHub Actions 先跑 lint / test / catalog check，再构建并上传：

- Python wheels
- `@infra/vue` 的 `.tgz`
- `@infra/video` 的 `.tgz`
- `install-infra.ps1` / `install-infra.sh`
- `SHA256SUMS`

```bash
git tag v0.5.0
git push origin v0.5.0
```

根目录 `VERSION` 是校验基准；发版前运行 `python scripts/check_versions.py v0.5.0` 检查所有包、catalog、web、video 是否一致。

## 前端二方包

```bash
cd web
pnpm install
pnpm test
pnpm build
pnpm dev          # playground，http://localhost:5175
```

- `@infra/vue`：Vue 3 通用方法（HTTP / 鉴权 / storage / async / query / format）、composables 与组件。
- 样式按需引入 `@infra/vue/style.css`；`vue` / `vue-router` 为 peer 依赖。
- 支持私有 npm 与 pnpm `git#path:` 依赖；详见 [`web/README.md`](web/README.md)。

## 视频生成（@infra/video）

`@infra/video` 提供 Remotion 模板 / 组件 / schema；`video/` 保留 reference app 与批量渲染 CLI，不进入 Python 服务。

```bash
cd video
pnpm install
pnpm render --data src/data/novels.example.json --out out --per-item
pnpm render --data src/data/products.example.json --out out
pnpm dev          # Remotion Studio
```

独立项目安装：

```bash
pnpm add @infra/video remotion react react-dom
```

```tsx
import { registerRoot } from 'remotion'
import { VideoRoot } from '@infra/video'

registerRoot(VideoRoot)
```

- 包源码：`video/packages/video`
- 模板注册表：`video/packages/video/src/templates/registry.ts`
- reference app：`video/src`
- 安装官方 skills：`cd video && pnpm skills`
- 文档：[`video/SKILLS.md`](video/SKILLS.md)、[`video/README.md`](video/README.md)

## 图片处理（infra.media）

本地图片放大 / 修复 / 锐化 / 格式转换，调用成熟二进制，不重新实现模型：

```bash
# 下载 / 校验工具
python -m infra.media bootstrap

# 检查工具
python -m infra.media doctor

# 动漫图片
python -m infra.media images --profile anime --input covers/ --output out/covers/ --scale 2

# 通用图片
python -m infra.media images --profile general --input images/ --output out/ --scale 4

# 人脸（需配置 GFPGAN）
python -m infra.media images --profile face --input faces/ --output out/faces/

# 老照片修复
python -m infra.media repair --profile old-photo --input photos/ --output out/photos/

# 格式转换：默认 ffmpeg，覆盖 jpg / png / webp / avif / gif / tiff / bmp / jxl
python -m infra.media convert --input images/ --output out/ --to webp --quality 85
python -m infra.media convert --input cover.png --output cover.avif --quality 70
python -m infra.media convert --input images/ --output out/ --to jpg --recursive --force
```

格式转换装了 ImageMagick 后自动支持 HEIC / ICO / SVG / PDF / PSD（`--backend magick` 可强制使用）；`--strip` 去掉元数据，每个输出写 `.infra.json` sidecar。

工具放入 `tools/media/`，配置见 `config/config.example.toml` 的 `[media]`；详见 [`tools/media/README.md`](tools/media/README.md)。

## 图片去水印（infra.watermark）

显式 mask 或矩形区域 + 图像修复，只替换 mask 区域：

```bash
# 检查 OpenCV / IOPaint / LaMa ONNX
infra-watermark doctor

# 单图，显式 mask
infra-watermark image --input in.jpg --output out.jpg --mask mask.png

# 矩形区域
infra-watermark image --input in.jpg --output out.jpg --rect 1200,40,1600,120

# 使用 LaMa ONNX（推荐）
infra-watermark image \
  --input in.jpg --output out.jpg --rect 1200,40,1600,120 \
  --backend lama-onnx --onnx-model ./lama_fp32.onnx

# 使用 IOPaint LaMa
infra-watermark image \
  --input in.jpg --output out.jpg --mask mask.png \
  --backend iopaint:lama

# 批量
infra-watermark batch \
  --input ./images --output ./out --mask-dir ./masks --recursive
```

默认 `--backend auto`：优先 IOPaint，其次 LaMa ONNX（需 onnxruntime + 模型），最后回退 OpenCV。输出旁边会写 `.infra.json` sidecar。当前只支持图片，自动 mask 检测尚未实现；详见 [`packages/infra-watermark/README.md`](packages/infra-watermark/README.md)。

## 音频文案提取（infra.audio）

从音频 / 视频提取文案，支持 TXT / SRT / VTT / JSON / JSONL：

```bash
# 检查 ffmpeg / faster-whisper
infra-audio doctor

# 单文件，输出 SRT
infra-audio transcribe \
  --input video.mp4 --output video.srt --format srt

# 纯文案
infra-audio transcribe \
  --input audio.mp3 --output audio.txt

# 批量
infra-audio batch \
  --input ./media --output ./transcripts --recursive --format srt
```

需要 `ffmpeg`；`faster-whisper` 通过 `pip install -e "packages/infra-audio[whisper]"` 安装。模型首次使用时自动下载，可用 `--model-dir` 固定缓存目录；`--device auto` 默认使用 CPU。详见 [`packages/infra-audio/README.md`](packages/infra-audio/README.md)。

## 系统与 GPU 信息（infra.system）

查询系统、CPU、内存、磁盘和核显 / 独显，重点区分：

```text
active_display  → 哪个 GPU 在驱动显示器
active_render   → 哪个 GPU 是 OpenGL / Vulkan 默认渲染器
active_compute  → 哪个 GPU 正在跑计算任务
```

```bash
infra-system info --json
infra-system gpu --json
infra-system gpu --deep
infra-system doctor
```

Windows 使用 CIM + `EnumDisplayDevices` + `nvidia-smi`；Linux 使用 `lspci` / sysfs / `glxinfo` / `switcherooctl`；macOS 使用 `system_profiler`。不依赖 `psutil` 或 `torch`。详见 [`packages/infra-system/README.md`](packages/infra-system/README.md)。

## 可选小说工作流（infra.novels）

可选业务工作流，通过 infra-service 搜索书名、选择候选、下载封面并生成资料卡：

```bash
# 需要已运行的 infra-service，或传 --infra-dir 自动启动
infra-novels --list 书单.txt --out 素材
infra-novels --auto --list 书单.txt --out 素材
infra-novels --from-json 素材/小说元数据.json --out 素材
```

输出：

```text
素材/小说元数据.json
素材/封面/
素材/封面索引.html
相关/书籍资料.md
相关/书籍链接.md
```

支持 `INFRA_API_URL`、`INFRA_API_KEY`、`INFRA_DIR`。详见 [`packages/infra-novels/README.md`](packages/infra-novels/README.md)。

## 资源元数据（infra.metadata）

探测本地图片 / 视频元数据，统一输出 JSON，适合接入本地资源管理器：

```bash
# 单文件
python -m infra.metadata probe media/demo.mp4

# 批量扫描，每行一个 JSON
python -m infra.metadata scan media/ --recursive --jsonl > metadata.jsonl

# 可选：计算 SHA256 / 输出图片 GPS
python -m infra.metadata probe cover.jpg --hash --gps
```

- 图片：Pillow 读取尺寸、EXIF、ICC、DPI 等信息。
- 视频：可选调用 `ffprobe`，读取流、音频、字幕、章节、旋转、HDR 等信息。
- 不依赖 GPU；视频缺少 `ffprobe` 时返回 `metadata_available=false`，不会中断批处理。
- 安装：`scripts/install-infra.ps1 -Feature metadata`。

## 一键发布（infra-release）

其他项目可复用同一套发布流程：测试 → 构建 → commit / push / tag → GitHub Release。

```bash
pip install -e packages/infra-release
# 或从 Release 安装
# scripts/install-infra.ps1 -Feature release -Version v0.5.0
```

在目标项目创建 `.infra-release.toml`：

```toml
[release]
tag_prefix = "v"
version_file = "VERSION"
test_commands = ["python -m pytest -q"]
build_commands = ["python -m build"]
assets = ["dist/*.whl", "dist/*.tgz"]

[git]
commit = true
push = true
tag = true
remote = "origin"
paths = ["VERSION", "CHANGELOG.md", "pyproject.toml"]

[github]
release = true
generate_notes = true
```

使用：

```bash
infra-release plan
infra-release pack
infra-release ship --tag v1.2.3 --dry-run
infra-release ship --tag v1.2.3 --yes
```

`ship` 默认只展示计划，必须 `--yes` 才执行；不会 force push，也不会覆盖已有 tag。详见 [`packages/infra-release/README.md`](packages/infra-release/README.md)。

## 项目能力目录

- 结构化源文件：`packages/infra-catalog/src/infra/catalog/project.json`
- 生成命令：`python -m infra.catalog`
- 静态浏览器：`docs/generated/index.html`
- 机器可读目录：`docs/generated/catalog.json`（全量）
- 精简目录：`docs/generated/catalog.min.json`（只留选择能力需要的字段，便于 `jq` / `grep`）
- **给 AI 的入口**：`docs/generated/llms.txt`（按 [llmstxt.org](https://llmstxt.org/) 组织，含每个能力的"何时用"与调用方式）
- MCP tool 定义：`docs/generated/mcp.json`（由 OpenAPI 生成，含 `inputSchema`，可直接喂给 MCP server）
- HTTP 契约：`docs/generated/openapi.json`
- 运行时接口：`GET /api/v1/capabilities`（无需 API Key）
- 校验生成物是否最新：`python -m infra.catalog --check`

能力条目除 `summary` 外可写 `when_to_use`（什么场景选它 / 别选它）和 `examples`（一条真实调用），这两个字段会进入 `llms.txt`，直接决定 AI 选得对不对。

## 平台适配进度

| 平台 | 能力 | 状态 |
|---|---|---|
| 番茄小说 | 搜索、章节正文、目录页、排行榜 | 已实现（移动端接口 + 字体解密；榜单走网页） |
| 起点中文网 | 搜索、目录、正文、排行榜 | 已实现（移动站 m.qidian.com） |
| 刺猬猫 | 搜索、书籍信息、目录 | 已实现（网页搜索/目录免登录；APP 目录需登录） |
| Pixiv | 小说/插画搜索、详情 | 已实现（/ajax/ JSON，需 cookie + 代理） |
| 抖音 / TikTok | token / device 生成 | 已实现（自包含，参考 f2） |

> 番茄搜索走移动端接口；详情/章节走 PC 页。部分 App-only 内容没有 PC 详情页，返回 `detail_available=false` 并保留搜索字段，不会让列表整体失败。

> 刺猬猫 APP 接口需要 API Key：设置环境变量 `CIWEIMAO_API_KEY`，或在 `config/config.toml` 的 `[ciweimao]` 下配置 `api_key`。

详见 `docs/技术调研与决策记录.md`；服务接口约定见 `docs/接口文档.md`。
