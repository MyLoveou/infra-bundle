from __future__ import annotations

from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BOM = b"\xef\xbb\xbf"


def test_powershell_installer_has_exactly_one_bom() -> None:
    data = (ROOT / "scripts" / "install-infra.ps1").read_bytes()
    assert data.startswith(BOM)
    assert not data.startswith(BOM + BOM)


def test_shell_installer_has_no_bom() -> None:
    data = (ROOT / "scripts" / "install-infra.sh").read_bytes()
    assert not data.startswith(BOM)
