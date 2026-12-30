#!/usr/bin/env python3
"""Refresh verified installer slots in both READMEs; keep source downloads separate."""

import hashlib
import json
import os
import re
import urllib.request
from html import escape
from pathlib import Path

START = "<!-- AUTO-DOWNLOADS:START -->"
END = "<!-- AUTO-DOWNLOADS:END -->"
SLOTS = [
    ("macos-apple-silicon", "macOS Apple Silicon"),
    ("macos-intel", "macOS Intel"),
    ("windows", "Windows"),
    ("linux-desktop", "Linux Desktop"),
    ("debian-server", "Debian Server"),
]


def classify(name, product):
    n = name.lower()
    if any(
        x in n for x in ("source", "checksum", "sha256", "debug", "symbols", "sbom", "manifest")
    ):
        return []
    # A release ZIP qualifies only when named as a versioned product installer.
    product_prefix = re.escape(product.lower())
    if re.fullmatch(
        product_prefix + r"-v?[0-9]+(?:\.[0-9]+)+[a-z0-9.-]*"
        r"-windows-(?:x86_64|amd64|x64)-standalone\.zip",
        n,
    ):
        return ["windows"]
    if name == LEGACY:
        return ["macos-apple-silicon"]
    match = re.fullmatch(r"Agent-Authority-\d+\.\d+\.\d+-build\d+-macOS-(arm64|x86_64)\.pkg", name)
    if match:
        return ["macos-apple-silicon" if match[1] == "arm64" else "macos-intel"]
    if n.endswith((".exe", ".msi")) and re.search(r"(win|setup)", n):
        return ["windows"]
    if n.endswith((".appimage", ".deb", ".rpm")):
        return ["debian-server" if "server" in n else "linux-desktop"]
    return []


LEGACY = "Agent-Authority-0.1.0-build5-macOS-arm64.zip"
MAC_RELEASES = Path(__file__).with_name("macos-downloads.json")


def anonymous(url, size, sha, magic):
    if not 0 < size <= 512 * 1024 * 1024:
        raise ValueError("Unexpected release size")
    client = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    with client.open(url, timeout=90) as response:
        if response.status != 200 or not response.url.startswith("https://"):
            raise ValueError("Anonymous release unavailable")
        data = response.read(size + 1)
    if len(data) != size or not data.startswith(magic) or hashlib.sha256(data).hexdigest() != sha:
        raise ValueError("Release content mismatch")


def select(releases, product):
    approved = json.loads(MAC_RELEASES.read_text())
    found = {}
    for release in sorted(
        (r for r in releases if not r.get("draft") and r.get("published_at")),
        key=lambda r: r["published_at"],
        reverse=True,
    ):
        for asset in release.get("assets", []):
            if (
                asset.get("state") != "uploaded"
                or not asset.get("size")
                or not asset.get("browser_download_url")
            ):
                continue
            for key in classify(asset["name"], product):
                tag, url = release["tag_name"], asset["browser_download_url"]
                if key.startswith("macos-"):
                    name = asset["name"]
                    sha = approved.get(tag, {}).get(name)
                    if not sha or not re.fullmatch("[a-f0-9]{64}", sha):
                        continue
                    if (
                        url
                        != f"https://github.com/landjunge/AgentAuthority/releases/download/{tag}/{name}"
                        or asset.get("digest") != "sha256:" + sha
                    ):
                        raise ValueError("Unverified Mac download")
                    if key in found and (name == LEGACY or found[key][1].endswith(".pkg")):
                        continue
                    anonymous(url, asset["size"], sha, b"PK" if name == LEGACY else b"xar!")
                    found[key] = (tag, url)
                else:
                    found.setdefault(key, (tag, url))
    return found


def render(found, repo, branch, de=False):
    notes = []
    items = []
    for key, label in SLOTS:
        path = "assets/readme/download-" + key + ".svg"
        if key in found:
            if key == "windows":
                path = "assets/readme/download-windows-available.svg"
            version, url = found[key]
            if key.startswith("macos-"):
                ext = "pkg" if url.endswith(".pkg") else "zip"
                path = f"assets/readme/download-{key}-{ext}.svg"
                label += " · " + ext.upper()
                if ext == "pkg":
                    note = (
                        "Öffne das PKG und folge den Schritten im Installationsprogramm. "
                        "Die App wird unter <code>/Applications</code> installiert."
                        if de
                        else "Open the PKG and follow the installation steps. "
                        "The app installs in <code>/Applications</code>."
                    )
                else:
                    note = (
                        "Entpacke das ZIP und ziehe die App nach <code>/Applications</code>."
                        if de
                        else "Extract the ZIP and drag the app to <code>/Applications</code>."
                    )
                notes.append(f"<strong>{label}</strong> · {note}")
            items.append(
                '<a href="'
                + escape(url, quote=True)
                + '" title="'
                + escape(label + " " + version, quote=True)
                + '"><img src="'
                + path
                + '" alt="Download '
                + escape(label)
                + '" width="190" height="52"></a>'
            )
        else:
            status = (
                ("Nicht verfügbar" if de else "Unavailable")
                if key.startswith("macos-")
                else "In Vorbereitung / Coming soon"
            )
            items.append(
                '<img src="'
                + path
                + '" alt="'
                + escape(label)
                + (" · " if key.startswith("macos-") else ": ")
                + status
                + '" width="190" height="52">'
            )
    if notes:
        notes.append(
            "Vorabversion ohne Apple-Notarisierung. macOS kann den Start blockieren."
            if de
            else "Preview without Apple notarization. macOS may block launch."
        )
    source = "https://github.com/" + repo + "/archive/refs/heads/" + branch + ".zip"
    return (
        '<p align="center">\n  '
        + "\n  &nbsp;\n  ".join(items)
        + '\n</p>\n<p align="center"><a href="'
        + source
        + '">Quellcode herunterladen / Download source ZIP</a></p>'
        + "".join("\n<p>" + note + "</p>" for note in notes)
    )


def main():
    repo = os.environ["GITHUB_REPOSITORY"]
    branch = os.environ.get("SOURCE_BRANCH", "main")
    token = os.environ.get("GITHUB_TOKEN", "")
    headers = {"Accept": "application/vnd.github+json", "User-Agent": "installer-readme-refresh"}
    if token:
        headers["Authorization"] = "Bearer " + token
    request = urllib.request.Request(
        "https://api.github.com/repos/" + repo + "/releases?per_page=100", headers=headers
    )
    with urllib.request.urlopen(request, timeout=30) as response:
        releases = json.load(response)
    found = select(releases, repo.rsplit("/", 1)[-1])
    for page in (Path("README.md"), Path("README.de.md")):
        block = render(found, repo, branch, page.name == "README.de.md")
        original = page.read_text(encoding="utf-8")
        if original.count(START) != 1 or original.count(END) != 1:
            raise SystemExit("Missing or duplicate download markers: " + str(page))
        head, tail = original.split(START, 1)
        remainder = tail.split(END, 1)[1]
        updated = head + START + "\n" + block + "\n" + END + remainder
        if updated != original:
            page.write_text(updated, encoding="utf-8")
    print(
        "Updated download sections in both READMEs; verified asset metadata for",
        len(found),
        "platforms",
    )


if __name__ == "__main__":
    main()
