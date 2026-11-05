# ComfyUI 集成方案（暂停，待决策）

> 状态：**暂停**。2026-11-01 讨论记录，尚未评审、未实现任何代码。
> 暂停原因：用户对 ComfyUI 的模板/工作流机制还不熟悉，需要先消化，之后再决定是否推进。
> 恢复方式：读本文第 3、4 节确认决定与未决项，然后从第 8 节开始。

## 1. 目标

分两种使用方式，两者共用同一套产物契约：

- **B · 对话式改图**：AI 生成 → 看图 → 判断 → 再改（seed/角度/提示词），人在回路里选片。
- **C · 生产流水线**：把 ComfyUI 当成流水线里的一个工序，与小说抓取、图片处理、去水印、视频渲染组合。

## 2. 事实基线（2026-11-01 本机实测）

| 项 | 实测值 |
|---|---|
| 服务地址 | `http://127.0.0.1:8188`（`/api/*` 前缀同样可用） |
| ComfyUI | 0.42.4，前端 1.55.18，Python 3.12，torch 2.9.1+cu130 |
| 硬件 | RTX 5070 12 GB，D 盘剩余约 272 GB |
| 节点 | 3853 个节点类，其中 **504 个与视频相关**（Wan / Hunyuan / LTX / Cosmos / AnimateDiff / VHS 均在） |
| 已装模型 | `diffusion_models`: `moss_image_base_int8_convrot`、`qwen_image_edit_2511_int8_convrot`；`vae`: `flux2-vae_small`、`qwen_image_vae`；`loras`: Qwen-Image-Edit Lightning 4steps、multiple-angles |
| 视频模型 | **没有**（节点齐全，权重缺失） |
| `/object_info` 体积 | 全量 **5.7 MB**；单节点 `/object_info/{class}` 仅约 891 B |
| 已存工作流 | `workflows/碧蓝航线指挥官极简生成.json`，**56 KB**，基本可确定是 UI 格式 |
| 本地 API | 无 `/api/v2/*`（那是 Comfy Cloud 的接口） |

**两条硬约束**：

1. `/object_info` 全量绝不能进 LLM 上下文，只能按节点查、按关键词筛。
2. 已存 workflow 是 UI 格式（含 `nodes`/`links`），而 `/prompt` 只接受 **API 格式**（`{node_id: {class_type, inputs}}`）。

## 3. 已定的决定

| 决定 | 内容 |
|---|---|
| 形态 | 新建独立包 `myloveou-infra-comfy`（导入 `infra.comfy`）+ 独立 stdio MCP server，**不塞进 infra-service** |
| v1 工具范围 | Comfy 全套 + 本地后处理（`media.convert` / `metadata.probe`），不接 infra-service，不做视频 |
| AI 接口 | **模板 + 参数**，不允许让模型直接拼工作流；原始 API JSON 只作逃生通道 |
| 产物契约 | 每次运行一个目录 `runs/<时间>-<模板>-<短 id>/`，含 `input.json` / `output/` / `result.json` / `derived/` |
| 任务模型 | 图片同步等待（默认 300s 超时）；视频只 `submit` 返回 `prompt_id`，用 `comfy_job` 轮询 |
| 边界 | infra 只提供"工序"，具体配方（封面→推荐视频）留在下游项目或由 agent 现场组合 |

## 4. 未决问题（恢复前需要拍板）

1. **模板来源**：我写两个通用模板，还是用户把现有 workflow 在 UI 里「Save (API Format)」导出后按它参数化？（后者更贴合实际用法）
2. **视频是否进 v1**：进就需要先选模型（12 GB 显存：Wan 2.1 1.3B / LTX-Video 2B / Wan 2.2 5B 量化 / SVD）。
3. **是否连接远程 ComfyUI**：决定要不要做鉴权、白名单（默认只允许 `127.0.0.1`）。
4. **是否实现 UI 格式 → API 格式转换**：容易出错（seed 的 `control_after_generate`、动态输入节点），建议 v1 不做。

## 5. 设计要点（若继续）

```
packages/infra-comfy/
  src/infra/comfy/
    client.py      ComfyClient：system/models/nodes/queue/submit/history/view/upload/interrupt/free
    errors.py      上游错误 → InfraError
    templates.py   模板加载、参数校验（对占位符做 JSON Schema 校验）
    runner.py      submit / poll / wait / collect（超时、取消、落盘）
    cli.py         doctor / models / nodes / template / run / status / result / cancel / queue
    mcp.py         stdio MCP server（JSON-RPC，无第三方依赖）
    templates/     API 格式工作流 + 参数声明
  pyproject.toml   依赖：myloveou-infra-core（httpx）
```

MCP 工具清单（v1）：

| 工具 | 作用 | 关键参数 |
|---|---|---|
| `comfy_status` | 可用性、VRAM、队列长度、**能力探测**（有没有视频模型） | — |
| `comfy_models` | 列出某类模型文件 | `folder` |
| `comfy_node_info` | 查单个节点入参与可选值 | `class_type` |
| `comfy_find_nodes` | 按关键字筛节点 | `query`、`limit` |
| `comfy_templates` | 列模板与参数 schema | — |
| `comfy_run` | 按模板 + 参数提交 | `template`、`params`、`wait`、`timeout` |
| `comfy_job` | 查状态 / 取结果 | `prompt_id`、`output_dir` |
| `comfy_control` | 取消、清队、释放显存 | `action` |
| `comfy_upload` | 上传输入图 | `path`、`subfolder` |
| `media_convert` | 后处理：格式转换 | 复用 `infra.media` |
| `metadata_probe` | 后处理：尺寸 / EXIF | 复用 `infra.metadata` |

模板文件形态：

```json
{
  "meta": {
    "name": "qwen-image-edit",
    "title": "Qwen-Image-Edit 2511 图片编辑",
    "when_to_use": "已有图片，需要按提示词改风格 / 内容 / 角度时",
    "params": {
      "prompt": { "type": "string", "required": true },
      "image": { "type": "string", "required": true },
      "steps": { "type": "integer", "default": 4, "minimum": 1, "maximum": 50 },
      "seed": { "type": "integer", "default": -1 }
    }
  },
  "prompt": { "3": { "class_type": "LoadImage", "inputs": { "image": "{{image}}" } } }
}
```

产物契约：

```
runs/20261101-2130-qwen-edit-a1b2c3/
  input.json        参数快照（可复现）
  output/0001.png   ComfyUI 原始输出
  result.json       prompt_id / 模板 / 参数 / 耗时 / 尺寸 / 文件
  derived/          后处理产物（webp、裁剪、去水印）
```

## 6. 视频能力现状

- 节点齐、模型缺：要跑视频必须先下载视频模型 + 对应文本编码器。
- 12 GB 显存下的现实选择：Wan 2.1 1.3B（约 3 GB，480p/2–5s，最稳）、LTX-Video 2B（约 4 GB，快）、Wan 2.2 5B 量化（紧）、SVD（约 9 GB，仅首帧生视频）。
- 视频模板结构与图片模板相同，只是节点换成 `WanImageToVideo` / `CreateVideo` / `SaveVideo`，输出 mp4 + 首帧缩略图。
- 单次任务从"几秒"变"几分钟"，因此 `comfy_run` 必须支持异步：返回 `prompt_id`，由 `comfy_job` 轮询进度。

## 7. 可做场景（按当前环境标注）

| 类别 | 场景 | 现状 |
|---|---|---|
| 图片编辑 | 改风格、换背景、去物体、扩图、局部重绘 | 可用（Qwen-Image-Edit） |
| 一致性 | 同一角色多角度、电商多视角图 | 可用（multiple-angles LoRA） |
| 图片生成 | 文生图 | 可用（moss 基础模型，用法待确认） |
| 抠图 / 换底 | 商品白底图、人像换背景 | 节点在（rembg / SAM），模型待查 |
| 超分 / 修复 | 放大、老照片修复 | 节点与模型目录在 |
| 视频 | 图生视频、文生视频、视频风格化、补帧 | 节点在，**模型缺** |
| 音频 | 配音、视频配音效、口型同步 | 节点在（TTS / mmaudio），模型待查 |

## 8. 恢复时的下一步

1. 回答第 4 节的四个问题。
2. 准备模板：在 ComfyUI 里对已验证的 workflow 执行「Save (API Format)」导出。
3. 按阶段实施：
   - P0 `client.py` + CLI（doctor / models / nodes / history / queue）+ 假服务测试
   - P1 模板机制 + `run/wait/result` + 两个图片模板
   - P2 `mcp.py` + catalog / llms 接入 + 文档
   - P3（可选）视频模板包、`/api/v1/comfy/*` 门面
4. CI 不依赖 GPU：起一个假 ComfyUI（固定 `/system_stats`、`/object_info/{x}`、`/prompt`、`/history/{id}`）做集成测试。

## 9. 参考

- [ComfyUI Server Routes（HTTP / WebSocket）](https://docs.comfy.org/development/comfyui-server/comms_routes)
- 本机实例：`GET /object_info`、`GET /models/{folder}`、`POST /prompt`、`GET /history/{id}`、`GET /view`、`POST /upload/image`、`POST /interrupt`
