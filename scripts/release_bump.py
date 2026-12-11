"""给各仓 CI 加一步「用源码覆盖兄弟包」，避免测试跑在过期的发布轮子上。

顺带把所有仓的版本从 0.5.0 提升到 0.5.1，并同步 `__version__` 与 `versions.toml`。

用法：
    python scripts/release_bump.py --version 0.5.1          # 只改文件和 CI
    python scripts/release_bump.py --version 0.5.1 --check  # 只报告会改什么
"""

from __future__ import annotations

import argparse
import re
from pathlib import Path

WORKSPACE = Path(__file__).resolve().parents[2]

# (repo, 子目录, egg 名)；子目录为空表示包在仓库根
SIBLINGS: dict[str, list[tuple[str, str, str]]] = {
    "infra-platforms": [("infra-core", "", "myloveou-infra-core")],
    "infra-service": [
        ("infra-core", "", "myloveou-infra-core"),
        ("infra-platforms", "", "myloveou-infra-platforms"),
        ("infra-toolbox", "packages/infra-catalog", "myloveou-infra-catalog"),
    ],
    "infra-media": [("infra-core", "", "myloveou-infra-core")],
    "infra-toolbox": [("infra-core", "", "myloveou-infra-core")],
}

ANCHORS = ("      - run: ruff check .\n", "      - run: ruff check packages\n")


def _spec(repo: str, subdir: str, egg: str) -> str:
    url = f"git+https://x-access-token:${{GH_TOKEN}}@github.com/MyLoveou/{repo}.git@main"
    if subdir:
        return f'"{url}#subdirectory={subdir}&egg={egg}"'
    return f'"{url}#egg={egg}"'


def overlay_step(deps: list[tuple[str, str, str]]) -> str:
    specs = " \\\n            ".join(_spec(*dep) for dep in deps)
    return (
        "      - name: Overlay sibling packages from source\n"
        "        env:\n"
        "          GH_TOKEN: ${{ secrets.INFRA_TOKEN }}\n"
        "        run: |\n"
        "          pip install --force-reinstall --no-deps \\\n"
        f"            {specs}\n"
    )


def patch_ci(apply: bool) -> list[str]:
    changed: list[str] = []
    for repo, deps in SIBLINGS.items():
        path = WORKSPACE / repo / ".github" / "workflows" / "ci.yml"
        text = path.read_text(encoding="utf-8")
        text = re.sub(r"      - name: Overlay sibling packages from source\n(?:        .*\n)*?(?=      - run: ruff)", "", text)
        if "Overlay sibling packages" in text:
            continue
        anchor = next((item for item in ANCHORS if item in text), None)
        if anchor is None:
            raise SystemExit(f"{path} 里找不到 ruff 步骤，先看一眼再改")
        text = text.replace(anchor, overlay_step(deps) + anchor, 1)
        changed.append(str(path))
        if apply:
            path.write_text(text, encoding="utf-8", newline="\n")
    return changed


def bump_versions(version: str, apply: bool) -> list[str]:
    changed: list[str] = []
    pattern = re.compile(r'^version = "0\.5\.0"$', re.MULTILINE)
    names = set(SIBLINGS) | {"infra-audio", "infra-bundle", "infra-core"}
    candidates = [WORKSPACE / name / "pyproject.toml" for name in sorted(names)]
    candidates += sorted(WORKSPACE.glob("infra-*/packages/*/pyproject.toml"))
    for path in candidates:
        if not path.is_file() or "build" in path.parts:
            continue
        text = path.read_text(encoding="utf-8")
        updated = pattern.sub(f'version = "{version}"', text)
        if updated != text:
            changed.append(str(path))
            if apply:
                path.write_text(updated, encoding="utf-8", newline="\n")
    for path in sorted(WORKSPACE.glob("infra-*/**/__init__.py")):
        if "build" in path.parts or "node_modules" in path.parts:
            continue
        text = path.read_text(encoding="utf-8")
        updated = text.replace('__version__ = "0.5.0"', f'__version__ = "{version}"')
        if updated != text:
            changed.append(str(path))
            if apply:
                path.write_text(updated, encoding="utf-8", newline="\n")
    matrix = WORKSPACE / "infra-bundle" / "versions.toml"
    text = matrix.read_text(encoding="utf-8")
    updated = text.replace('version = "0.5.0"', f'version = "{version}"').replace(
        'tag = "v0.5.0"', f'tag = "v{version}"'
    )
    if updated != text:
        changed.append(str(matrix))
        if apply:
            matrix.write_text(updated, encoding="utf-8", newline="\n")
    return changed


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ci", action="store_true", help="给各仓 CI 加源码覆盖步骤")
    parser.add_argument("--version", help="把各包版本改成这个值（如 0.5.1）")
    parser.add_argument("--check", action="store_true", help="只报告，不写文件")
    args = parser.parse_args()
    if not args.ci and not args.version:
        parser.error("至少给一个 --ci 或 --version")
    apply = not args.check

    ci = patch_ci(apply) if args.ci else []
    files = bump_versions(args.version, apply) if args.version else []
    label = "将修改" if not apply else "已修改"
    print(f"{label} CI：{len(ci)} 个")
    for item in ci:
        print("  ", item)
    print(f"{label} 版本文件：{len(files)} 个")
    for item in files:
        print("  ", item)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
