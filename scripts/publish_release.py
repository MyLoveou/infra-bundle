"""跨仓一键发版：校验 → 跑门禁 → 推送并打 tag → 等各仓 Release 出齐 → 再发 bundle。

版本号只认 ``versions.toml`` 的 ``version``；发布说明放在 ``docs/releases/vX.Y.Z.md``。
bundle 排在最后，因为它的 release job 要下载其余各仓同一 tag 的 wheel 汇总。

用法::

    python scripts/publish_release.py --dry-run          # 只检查，不推送
    python scripts/publish_release.py --yes              # 跑门禁后推送并打 tag
    python scripts/publish_release.py --yes --skip-gates # 跳过本地 ruff/pytest
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
import time
import tomllib
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

# 发布顺序：被依赖的在前，bundle 最后
ORDER = ["infra-core", "infra-platforms", "infra-audio", "infra-media", "infra-toolbox", "infra-service", "infra-bundle"]

GATES = {
    "infra-core": ["ruff check .", "pytest -q"],
    "infra-platforms": ["ruff check .", "pytest -q"],
    "infra-audio": ["ruff check .", "pytest -q"],
    "infra-media": ["ruff check packages", "pytest -q"],
    "infra-toolbox": ["ruff check packages", "pytest -q"],
    "infra-service": ["ruff check .", "pytest -q"],
    "infra-bundle": ["ruff check scripts", "pytest -q"],
}


class ReleaseError(RuntimeError):
    """发版前置条件不满足。"""


def run(cmd: str, cwd: Path) -> str:
    result = subprocess.run(
        cmd, check=False, cwd=cwd, shell=True, capture_output=True, text=True,
        encoding="utf-8", errors="replace",
    )
    if result.returncode != 0:
        raise ReleaseError(f"{cwd.name}: `{cmd}` 失败\n{result.stdout[-2000:]}{result.stderr[-2000:]}")
    return result.stdout


def load_matrix() -> tuple[str, str, dict[str, list[str]]]:
    data = tomllib.loads((ROOT / "infra-bundle" / "versions.toml").read_text(encoding="utf-8"))
    version = str(data["version"])
    repos = data["repos"]
    packages: dict[str, list[str]] = {repo: [] for repo in repos.values()}
    for package, repo in data["packages"].items():
        packages.setdefault(repo, []).append(package)
    return version, str(data["tag"]), packages


def pyproject_candidates(repo_dir: Path) -> list[Path]:
    found = [repo_dir / "pyproject.toml"] if (repo_dir / "pyproject.toml").exists() else []
    found.extend(sorted((repo_dir / "packages").glob("*/pyproject.toml")))
    return found


def declared_name_and_version(path: Path) -> tuple[str, str]:
    data = tomllib.loads(path.read_text(encoding="utf-8"))
    return str(data["project"]["name"]), str(data["project"]["version"])


def check_repo(repo: str, version: str, tag: str, packages: list[str]) -> None:
    repo_dir = ROOT / repo
    if not repo_dir.is_dir():
        raise ReleaseError(f"缺少成员仓目录：{repo_dir}")
    if run("git status --porcelain", repo_dir).strip():
        raise ReleaseError(f"{repo} 工作区不干净，先提交改动")
    branch = run("git rev-parse --abbrev-ref HEAD", repo_dir).strip()
    if branch != "main":
        raise ReleaseError(f"{repo} 当前分支是 {branch}，发布只允许从 main 执行")
    if run(f"git tag --list {tag}", repo_dir).strip():
        raise ReleaseError(f"{repo} 本地已存在 tag {tag}")
    if run(f"git ls-remote --tags origin refs/tags/{tag}", repo_dir).strip():
        raise ReleaseError(f"{repo} 远程已存在 tag {tag}")
    for path in pyproject_candidates(repo_dir):
        name, found = declared_name_and_version(path)
        if name in packages and found != version:
            raise ReleaseError(f"{path.relative_to(ROOT)} 版本是 {found}，应为 {version}")


def run_gates(repo: str) -> None:
    repo_dir = ROOT / repo
    for cmd in GATES.get(repo, []):
        print(f"  · {repo}: {cmd}", flush=True)
        run(cmd, repo_dir)


def push_and_tag(repo: str, tag: str) -> None:
    repo_dir = ROOT / repo
    run("git push -q origin HEAD", repo_dir)
    run(f"git tag {tag}", repo_dir)
    run(f"git push -q origin {tag}", repo_dir)


def api(url: str, token: str) -> dict:
    request = urllib.request.Request(
        url,
        headers={"Authorization": f"Bearer {token}", "Accept": "application/vnd.github+json"},
    )
    with urllib.request.urlopen(request, timeout=30) as response:
        return json.load(response)


def expected_wheels(packages: list[str], version: str) -> set[str]:
    return {f"{name.replace('-', '_')}-{version}-py3-none-any.whl" for name in packages}


def wait_release(repo: str, tag: str, version: str, packages: list[str], token: str, timeout: float = 900) -> None:
    wanted = expected_wheels(packages, version)
    if repo == "infra-bundle":
        wanted.add("SHA256SUMS")
    deadline = time.monotonic() + timeout
    last = "尚未出现"
    while time.monotonic() < deadline:
        try:
            release = api(f"https://api.github.com/repos/MyLoveou/{repo}/releases/tags/{tag}", token)
            names = {asset["name"] for asset in release["assets"]}
            missing = wanted - names
            if not missing:
                print(f"  ✓ {repo}: Release 已就绪（{len(names)} 个附件）", flush=True)
                return
            last = f"缺少 {sorted(missing)}"
        except urllib.error.HTTPError as exc:
            last = f"HTTP {exc.code}"
        except urllib.error.URLError as exc:
            last = str(exc.reason)
        time.sleep(15)
    raise ReleaseError(f"{repo} 的 {tag} Release 未在 {timeout:.0f}s 内出齐：{last}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--yes", action="store_true", help="不做交互确认")
    parser.add_argument("--dry-run", action="store_true", help="只检查前置条件，不推送")
    parser.add_argument("--skip-gates", action="store_true", help="跳过本地 ruff/pytest")
    args = parser.parse_args()

    version, tag, packages = load_matrix()
    notes = ROOT / "infra-bundle" / "docs" / "releases" / f"{tag}.md"
    if not notes.exists():
        raise ReleaseError(f"缺少发布说明：{notes.relative_to(ROOT)}")

    token_file = ROOT / ".tools" / "gh.token"
    token = token_file.read_text(encoding="utf-8").strip() if token_file.exists() else ""

    print(f"准备发布 {tag}（{len(ORDER)} 个仓）")
    print(f"发布说明：{notes.relative_to(ROOT)}")
    for repo in ORDER:
        check_repo(repo, version, tag, packages.get(f"MyLoveou/{repo}", []))
        print(f"  ✓ {repo}: 干净、在 main、版本 {version}、tag 未被占用")

    if args.dry_run:
        print("\n--dry-run：前置检查全部通过，未推送。")
        return 0

    if not args.skip_gates:
        print("\n跑本地门禁：")
        for repo in ORDER:
            run_gates(repo)

    if not args.yes:
        answer = input(f"\n确认推送提交并创建 {tag}？输入 y 继续：").strip().lower()
        if answer != "y":
            print("已取消。")
            return 1

    for repo in ORDER[:-1]:
        print(f"\n[{repo}] 推送并打 tag")
        push_and_tag(repo, tag)

    if not token:
        print("\n缺少 .tools/gh.token，跳过 Release 就绪等待；请确认前 6 个仓已出 Release 后再手动发 bundle。")
        return 0

    print("\n等待各仓 Release 出齐（每 15s 查一次）：")
    for repo in ORDER[:-1]:
        wait_release(repo, tag, version, packages.get(f"MyLoveou/{repo}", []), token)

    print("\n[infra-bundle] 推送并打 tag（触发汇总发布）")
    push_and_tag("infra-bundle", tag)
    wait_release("infra-bundle", tag, version, packages.get("MyLoveou/infra-bundle", []), token)

    print(f"\n{tag} 已发布：https://github.com/MyLoveou/infra-bundle/releases/tag/{tag}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
