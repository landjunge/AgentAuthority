"""Public links must refer to independently approved, anonymously readable assets."""

import hashlib
import importlib.util
import io
import json
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]


def load(name):
    spec = importlib.util.spec_from_file_location(name, ROOT / "scripts" / (name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


downloads = load("update_installer_downloads")
prune = load("prune_old_installers")
REPO = "landjunge/AgentAuthority"
LEGACY = "Agent-Authority-0.1.0-build5-macOS-arm64.zip"


def release(tag, name, data):
    return {
        "tag_name": tag,
        "published_at": tag,
        "assets": [
            {
                "name": name,
                "state": "uploaded",
                "size": len(data),
                "digest": "sha256:" + hashlib.sha256(data).hexdigest(),
                "browser_download_url": f"https://github.com/{REPO}/releases/download/{tag}/{name}",
            }
        ],
    }


def test_mac_formats():
    for name in (
        "renamed.dmg",
        "Agent-Authority-1.0.0-build7-macOS-arm64.zip",
        "Other-macOS-intel.pkg",
        "Agent-Authority-1.0.0-build7-macOS-universal.pkg",
    ):
        assert not downloads.classify(name, "AgentAuthority")
    assert downloads.classify(LEGACY, "AgentAuthority") == []


def test_verified_downloads(tmp_path, monkeypatch):
    catalog = tmp_path / "approved.json"
    monkeypatch.setattr(downloads, "MAC_RELEASES", catalog)
    data = b"xar!fixture"
    releases = [release("v1", LEGACY, b"PKfixture")]
    for tag, cpu in [("v2", "arm64"), ("v3", "x86_64")]:
        releases.append(release(tag, f"Agent-Authority-0.1.0-build5-macOS-{cpu}.pkg", data))
    assert not prune.plan(releases)["delete"]
    catalog.write_text("{}")
    assert downloads.select(releases, "AgentAuthority") == {}
    catalog.write_text(
        json.dumps(
            {
                r["tag_name"]: {r["assets"][0]["name"]: r["assets"][0]["digest"][7:]}
                for r in releases
            }
        )
    )

    class Client:
        body = data

        def open(self, url, timeout):
            reply = io.BytesIO(self.body)
            reply.status = 200
            reply.url = url
            return reply

    client = Client()
    monkeypatch.setattr(downloads.urllib.request, "build_opener", lambda *args: client)
    found = downloads.select(releases, "AgentAuthority")
    assert len(found) == 2
    for de in (False, True):
        block = downloads.render(found, REPO, "master", de)
        assert block.count(".pkg") == 2 and block.count("-pkg.svg") == 2
        assert block.count("· PKG") == 4 and "/Applications" in block
        assert ("Öffne" if de else "Open the PKG") in block
        assert LEGACY not in block
    for body in (b"PKfixture", b"xar!changed", b"xar!fixturE"):
        client.body = body
        with pytest.raises(ValueError):
            downloads.select(releases, "AgentAuthority")
    client.body = b"PKfixture"
    legacy = downloads.select(releases[:1], "AgentAuthority")
    assert not legacy
    assert LEGACY not in downloads.render(legacy, REPO, "master")
    client.body = data
    releases[1]["assets"][0]["browser_download_url"] = "https://example.invalid/other"
    with pytest.raises(ValueError):
        downloads.select(releases, "AgentAuthority")
