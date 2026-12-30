"""Prepare the shared renderer and the native sidecar for the desktop bundle."""

import argparse
import json
import shutil
import subprocess
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
NATIVE = HERE.parent
SHARED = REPO / "agent_authority" / "browser_static"
CATALOG = NATIVE / "Sources/AuthorityCore/Resources/Strings.json"


def copy(source, destination):
    destination.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(source, destination)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--projection-program", required=True, type=Path)
    parser.add_argument(
        "--target", required=True, choices=("x86_64-apple-darwin", "aarch64-apple-darwin")
    )
    arguments = parser.parse_args()

    frontend = HERE / "frontend"
    copy(SHARED / "index.html", frontend / "index.html")
    for name in (
        "app.js",
        "style.css",
        "authority-showbox.mjs",
        "legacy-showbox.mjs",
        "showbox.css",
        "showbox.mjs",
    ):
        copy(SHARED / name, frontend / "static" / name)

    demo = subprocess.check_output([arguments.projection_program.resolve(), "--demo"], timeout=15)
    payload = json.loads(demo)
    if payload.get("schema") != "agent-authority-local-projection-v1" or not payload.get(
        "graph", {}
    ).get("isDemo"):
        raise ValueError("The local projection did not produce the Authority demo")
    (frontend / "static/authority-demo.json").write_text(
        json.dumps(payload, ensure_ascii=False, sort_keys=True) + "\n", encoding="utf-8"
    )

    web_catalog = json.loads((SHARED / "strings.json").read_bytes())
    native_catalog = json.loads(CATALOG.read_bytes())
    workflow_catalog = {
        key: value
        for key, value in native_catalog.items()
        if key.startswith(("workflow.", "diagnostic.workflow_"))
    }
    messages = {
        **workflow_catalog,
        **web_catalog,
        "desktop.local": {"de": "Lokaler Mac-Arbeitsbereich", "en": "Local Mac workspace"},
        "desktop.openReport": {"de": "Bericht öffnen …", "en": "Open report …"},
        "desktop.showboxRestoreFailed": {
            "de": "Gespeicherte Showbox-Kampagnen konnten nicht übernommen werden.",
            "en": "Saved Showbox campaigns could not be transferred.",
        },
        "desktop.nativeWriterBoundary": {
            "de": "Native Schreibtests belegen Prozessereignisse im gewählten Testumfang. Logische Identität und dauerhafte Wirkung bleiben unbekannt.",
            "en": "Native writer tests observe process events within the selected test scope. Logical identity and durable effects remain unknown.",
        },
        "desktop.sourceRuntimeMissing": {
            "de": "Die gebündelte Python-Laufzeit fehlt.",
            "en": "The bundled Python runtime is missing.",
        },
    }
    (frontend / "static/strings.json").write_text(
        json.dumps(messages, ensure_ascii=False) + "\n", encoding="utf-8"
    )

    sidecar = HERE / "sidecars" / f"AuthorityLocalProjection-{arguments.target}"
    copy(arguments.projection_program, sidecar)
    sidecar.chmod(0o755)
    copy(CATALOG, HERE / "resources/AuthorityCore/Strings.json")


if __name__ == "__main__":
    main()
