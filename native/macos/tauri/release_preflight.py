#!/usr/bin/env python3
"""Check the existing Tauri package role and audit a pinned native release plan."""

import argparse
import hashlib
import importlib.util
import json
import os
import re
import sys
import tempfile
import tomllib
from pathlib import Path

ROOT = Path(__file__).resolve().parent
REPOSITORY = ROOT.parents[2]


def require_config(valid, message):
    if not valid:
        raise ValueError(message)


def read_object(path):
    value = json.loads(path.read_bytes())
    require_config(isinstance(value, dict), f"Expected a JSON object in {path.name}.")
    return value


def merge(base, overlay):
    if not isinstance(overlay, dict):
        return overlay
    updated = dict(base) if isinstance(base, dict) else {}
    for key, value in overlay.items():
        if value is None:
            updated.pop(key, None)
        else:
            updated[key] = merge(updated.get(key), value)
    return updated


def effective_configuration(root, cli_overlay):
    config = read_object(root / "tauri.conf.json")
    plain = root / "tauri.macos.conf.json"
    json5 = root / "tauri.macos.conf.json5"
    toml = root / "Tauri.macos.toml"
    if plain.exists():
        config = merge(config, read_object(plain))
    elif json5.exists():
        raise ValueError("The macOS JSON5 override needs a bundle-role check before packaging.")
    elif toml.exists():
        config = merge(config, tomllib.loads(toml.read_text(encoding="utf-8")))
    if cli_overlay is not None:
        config = merge(config, json.loads(cli_overlay))
    require_config(isinstance(config, dict), "The effective Tauri configuration must be an object.")
    return config


def require_stage(config, contract):
    identifier = config.get("identifier")
    name = config.get("productName")
    executable = config.get("mainBinaryName")
    pattern = re.escape(contract["stageIdentifierPrefix"]) + "[a-z0-9-]+"
    if (
        not isinstance(identifier, str)
        or re.fullmatch(pattern, identifier) is None
        or (
            name is not None
            and (
                not isinstance(name, str)
                or name.lower() == contract["productionBundleName"].lower()
            )
        )
        or (
            executable is not None
            and (
                not isinstance(executable, str)
                or executable.lower() == contract["productionExecutableName"].lower()
            )
        )
    ):
        raise ValueError(contract["productionBlocked"])


def bundle_hook(root, cli_overlay):
    # Tauri runs this before writing a bundle, including for a bundler-only run.
    config = effective_configuration(root, cli_overlay)
    require_stage(config, read_object(root / "release-contract.json"))


def source_plan(repository, role, expected_revision=None):
    # The normal AppKit packager owns clean revision checks and bounded extraction.
    spec = importlib.util.spec_from_file_location(
        "authority_appkit_packager", ROOT.parent / "scripts/build_app.py"
    )
    build_app = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(build_app)

    revision = build_app.clean_source_revision(repository)
    if expected_revision is not None and revision != expected_revision:
        raise ValueError("The checked-out revision does not match the requested release source.")
    with tempfile.TemporaryDirectory(prefix="agent-authority-tauri-preflight-") as temporary:
        scratch = Path(temporary)
        scratch.chmod(0o700)
        pinned = build_app.create_source_snapshot(repository, revision, scratch)
        root = pinned / "native/macos/tauri"
        contract = read_object(root / "release-contract.json")
        config = effective_configuration(root, os.environ.get("TAURI_CONFIG"))
        if role == "stage":
            require_stage(config, contract)
        requirements = [
            {**item, "source_sha256": digest(pinned / item["reference"])}
            for item in contract["productionPrerequisites"]
            if role != "local-product" or item["scope"] == "local_product"
        ]
        archive_sha256 = digest(scratch / "source.tar")
        build_app.verify_source_revision(repository, revision)
    return {
        "schema": "agent-authority-tauri-release-plan-v1",
        "source_commit": revision,
        "source_archive_sha256": archive_sha256,
        "requested_role": role,
        "configured_bundle_identifier": config.get("identifier"),
        "result": "stage" if role == "stage" else "blocked",
        "production_prerequisites": requirements,
    }


def digest(path):
    with path.open("rb") as source:
        return hashlib.file_digest(source, "sha256").hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--bundle-hook", action="store_true", help=argparse.SUPPRESS)
    action.add_argument("--stage", action="store_true")
    action.add_argument("--local-product", dest="role", action="store_const", const="local-product")
    action.add_argument("--production", dest="role", action="store_const", const="production")
    parser.add_argument("--expect-revision")
    args = parser.parse_args()
    if args.bundle_hook and args.expect_revision:
        parser.error("--expect-revision applies to a release plan.")
    try:
        if args.bundle_hook:
            bundle_hook(ROOT, os.environ.get("TAURI_CONFIG"))
            return 0
        plan = source_plan(REPOSITORY, args.role or "stage", args.expect_revision)
    except (OSError, ValueError) as error:
        print(str(error), file=sys.stderr)
        return 2
    print(json.dumps(plan, ensure_ascii=False, indent=2))
    return 2 if plan["result"] == "blocked" else 0


if __name__ == "__main__":
    raise SystemExit(main())
