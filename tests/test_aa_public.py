"""Small contract checks without building or fetching packages."""

import importlib.util
import json
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("public_packaging", ROOT / "scripts/aa_public.py")
aa = importlib.util.module_from_spec(spec)
spec.loader.exec_module(aa)


@pytest.mark.parametrize(
    "name,data",
    [
        ("../leak", b""),
        ("trace.log", b""),
        ("input", b"/Users/example/work"),
        ("file", b"/home/example/secret"),
        ("file", b"originalLocalRepository"),
        ("file", b"/private/var/folders/random"),
        (".git/HEAD", b""),
    ],
)
def test_private_files_rejected(name, data):
    with pytest.raises(ValueError):
        aa.public(name, data)


def test_header_allows_only_consumed_fields(tmp_path):
    path = tmp_path / "header.json"
    item = {"appId": "demo", "file": "demo.png", "sha256": "0" * 64, "viewport": [0, 0, 100, 100]}
    path.write_text(
        json.dumps({"version": "1", "files": [dict(item, originalLocalRepository="private")]})
    )
    aa.header(path)
    assert json.loads(path.read_text()) == {"version": "1", "files": [item]}
    aa.public(path.name, path.read_bytes())


def test_document_exclusion_preserves_runtime():
    files = {"__main__.py": "1", "agent_authority/browser.py": "2"}
    assert aa.runtime_hash(files) == aa.runtime_hash({**files, "docs/BROWSER.md": "other"})
    assert aa.runtime_hash(files) != aa.runtime_hash({**files, "__main__.py": "other"})


@pytest.mark.parametrize(
    "job,pin,runner", [("arm", aa.MAC, "macos-15"), ("browser", aa.LINUX, "ubuntu-24.04")]
)
def test_manual_single_target(job, pin, runner):
    flow = (ROOT / f".github/workflows/aa-public-{job}.yml").read_text()
    assert f"ref: {pin}" in flow and "workflow_dispatch:" in flow
    assert flow.count("runs-on:") == 1
    if job == "arm":
        assert "default: macos-15" in flow
        assert "          - xcode-27" in flow
        assert (
            "runs-on: ${{ inputs.runner == 'xcode-27' && 'xcode-27' || "
            "inputs.runner == 'macos-26' && 'macos-26' || 'macos-15' }}"
        ) in flow
    else:
        assert f"runs-on: {runner}\n" in flow
    assert "contents: read" in flow
    if job == "arm":
        assert "path: |" in flow
        assert [line.strip() for line in flow.splitlines() if "shipping/" in line] == [
            "shipping/Agent-Authority-0.1.0-build5-macOS-arm64.pkg",
            "shipping/SHA256SUMS",
        ]
        assert ".dmg" not in flow and ".zip" not in flow and "intel" not in flow
    else:
        assert "path: shipping/" in flow
    assert "push:" not in flow and "pull_request:" not in flow


def test_host_boundary(monkeypatch):
    monkeypatch.setattr(aa.sys, "platform", "darwin")
    monkeypatch.setattr(aa.os, "geteuid", lambda: 501)
    monkeypatch.setattr(aa.platform, "machine", lambda: "x86_64")
    monkeypatch.setattr(aa, "output", lambda *args: "GenuineIntel")
    monkeypatch.setenv("GITHUB_ACTIONS", "true")
    for job in ("arm", "intel"):
        with pytest.raises(ValueError):
            aa.architecture(job)
    monkeypatch.setattr(aa.platform, "machine", lambda: "arm64")
    assert aa.architecture("arm") == "arm64"
    monkeypatch.delenv("GITHUB_ACTIONS")
    monkeypatch.delenv("CI", raising=False)
    with pytest.raises(ValueError):
        aa.architecture("arm")
    monkeypatch.setattr(aa.platform, "machine", lambda: "x86_64")
    assert aa.architecture("intel") == "x86_64"
    monkeypatch.setattr(aa, "output", lambda *args: "Apple")
    with pytest.raises(ValueError):
        aa.architecture("intel")


def test_payload_and_bom(tmp_path):
    app = tmp_path / aa.APP
    app.mkdir()
    (app / "AgentAuthorityMac").write_bytes(b"test")
    (app / "Info.plist").write_bytes(b"data")
    expected = aa.inventory(app, normalize=True)
    bom = (
        ".\t40755\t0\t0\n./Agent Authority.app\t40755\t0\t0\n"
        "./Agent Authority.app/AgentAuthorityMac\t100755\t0\t0\n"
        "./Agent Authority.app/Info.plist\t100644\t0\t0"
    )
    aa.verify_bom(bom, expected)
    for broken in (
        bom.replace("40755", "40700"),
        bom.replace("100755", "100644"),
        bom.replace("100644", "100600"),
        bom.replace("\t0\t0", "\t501\t20"),
        bom + "\n./extra\t100644\t0\t0",
        bom + "\n" + bom,
        bom.splitlines()[0],
    ):
        with pytest.raises(ValueError):
            aa.verify_bom(broken, expected)
    (app / "alias").symlink_to("Info.plist")
    with pytest.raises(ValueError):
        aa.inventory(app)
