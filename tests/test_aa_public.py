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
    assert flow.count("runs-on:") == 1 and f"runs-on: {runner}\n" in flow
    assert "path: shipping/" in flow and "contents: read" in flow
    assert "push:" not in flow and "pull_request:" not in flow
