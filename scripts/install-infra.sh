#!/usr/bin/env bash
# 从 GitHub Release 安装 myloveou-infra 的某个功能。
# 用法：
#   ./scripts/install-infra.sh
#   ./scripts/install-infra.sh --feature platforms --version v0.5.0
#   ./scripts/install-infra.sh --feature all --no-prompt
set -euo pipefail

REPO="${INFRA_REPO:-MyLoveou/infra-bundle}"
PYTHON="${PYTHON:-python3}"
VERSION="latest"
FEATURE=""
CACHE_ROOT="${XDG_CACHE_HOME:-$HOME/.cache}/infra/wheels"
NO_PROMPT=0
FORCE=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --feature) FEATURE="${2:-}"; shift 2 ;;
    --version) VERSION="${2:-latest}"; shift 2 ;;
    --repo) REPO="${2:-}"; shift 2 ;;
    --python) PYTHON="${2:-python3}"; shift 2 ;;
    --cache) CACHE_ROOT="${2:-}"; shift 2 ;;
    --no-prompt) NO_PROMPT=1; shift ;;
    --force) FORCE=1; shift ;;
    -h|--help)
      sed -n '2,8p' "$0"
      exit 0
      ;;
    *) echo "未知参数：$1" >&2; exit 2 ;;
  esac
done

case "$FEATURE" in
  core|platforms|service|media|metadata|catalog|watermark|audio|system|novels|release|tools|schedule|all) ;;
  "")
    if [[ "$NO_PROMPT" -eq 1 ]]; then
      FEATURE="platforms"
    else
      echo "请选择要安装的功能："
      select choice in core platforms service metadata media catalog watermark audio system novels release tools schedule all; do
        FEATURE="$choice"
        break
      done
    fi
    ;;
  *) echo "不支持的功能：$FEATURE" >&2; exit 2 ;;
esac

case "$FEATURE" in
  core) PACKAGE="myloveou-infra-core" ;;
  platforms) PACKAGE="myloveou-infra-platforms" ;;
  service) PACKAGE="myloveou-infra-service" ;;
  media) PACKAGE="myloveou-infra-media" ;;
  metadata) PACKAGE="myloveou-infra-metadata" ;;
  catalog) PACKAGE="myloveou-infra-catalog" ;;
  watermark) PACKAGE="myloveou-infra-watermark" ;;
  audio) PACKAGE="myloveou-infra-audio" ;;
  system) PACKAGE="myloveou-infra-system" ;;
  novels) PACKAGE="myloveou-infra-novels" ;;
  release) PACKAGE="myloveou-infra-release" ;;
  tools) PACKAGE="myloveou-infra-tools" ;;
  schedule) PACKAGE="myloveou-infra-schedule" ;;
  all) PACKAGE="myloveou-infra[all]" ;;
esac

resolve_tag() {
  if [[ "$VERSION" != "latest" ]]; then
    if [[ "$VERSION" == v* ]]; then echo "$VERSION"; else echo "v$VERSION"; fi
    return
  fi
  if command -v gh >/dev/null 2>&1; then
    gh release view --repo "$REPO" --json tagName --jq .tagName
    return
  fi
  local headers=(-H 'User-Agent: infra-install')
  if [[ -n "${GITHUB_TOKEN:-}" ]]; then
    headers+=(-H "Authorization: Bearer $GITHUB_TOKEN")
  fi
  curl -fsSL "${headers[@]}" "https://api.github.com/repos/$REPO/releases/latest" |
    "$PYTHON" -c 'import json,sys; print(json.load(sys.stdin)["tag_name"])'
}

TAG="$(resolve_tag)"
WHEEL_VERSION="${TAG#v}"
TARGET_DIR="$CACHE_ROOT/$TAG"
mkdir -p "$TARGET_DIR"

if [[ "$FORCE" -eq 1 ]]; then
  rm -f "$TARGET_DIR"/*.whl
fi

if ! compgen -G "$TARGET_DIR/*.whl" >/dev/null; then
  if command -v gh >/dev/null 2>&1; then
    echo "[install-infra] 下载 release $TAG wheels（gh）..."
    gh release download "$TAG" --repo "$REPO" --pattern '*.whl' --dir "$TARGET_DIR" --clobber
  else
    if [[ -z "${GITHUB_TOKEN:-}" ]]; then
      echo "未找到 gh，且未设置 GITHUB_TOKEN。请先 gh auth login，或设置 GITHUB_TOKEN（需要 repo 读权限）" >&2
      exit 1
    fi
    echo "[install-infra] 下载 release $TAG wheels（GitHub API）..."
    RELEASE_JSON="$(curl -fsSL -H "Authorization: Bearer $GITHUB_TOKEN" -H 'User-Agent: infra-install' \
      "https://api.github.com/repos/$REPO/releases/tags/$TAG")"
    mapfile -t ASSETS < <(printf '%s' "$RELEASE_JSON" | "$PYTHON" -c '
import json,sys
for a in json.load(sys.stdin)["assets"]:
    if a["name"].endswith(".whl"):
        print(str(a["id"]) + "\t" + a["name"])
')
    if [[ "${#ASSETS[@]}" -eq 0 ]]; then
      echo "release $TAG 没有 wheel 资产" >&2
      exit 1
    fi
    for row in "${ASSETS[@]}"; do
      asset_id="${row%%$'\t'*}"
      asset_name="${row#*$'\t'}"
      echo "  - $asset_name"
      curl -fL --retry 3 -H "Authorization: Bearer $GITHUB_TOKEN" \
        -H 'Accept: application/octet-stream' \
        -o "$TARGET_DIR/$asset_name" \
        "https://api.github.com/repos/$REPO/releases/assets/$asset_id"
    done
  fi
fi

echo "[install-infra] pip install --find-links $TARGET_DIR ${PACKAGE}==${WHEEL_VERSION}"
"$PYTHON" -m pip install --upgrade --find-links "$TARGET_DIR" \
  --extra-index-url https://pypi.org/simple "${PACKAGE}==${WHEEL_VERSION}"

echo
echo "[install-infra] 完成：${PACKAGE}==${WHEEL_VERSION}"
echo "[install-infra] wheels 缓存：$TARGET_DIR"
