"""Prepare the existing Engine and an offline Python runtime for the Tauri bundle."""

import argparse
import runpy
import shutil
import subprocess
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--runtime-python", required=True, type=Path)
    parser.add_argument("--resources", type=Path, default=HERE / "resources")
    args = parser.parse_args()
    runtime = args.runtime_python.resolve(strict=True)
    resources = args.resources.resolve()
    resources.mkdir(parents=True, exist_ok=True)
    paths = [resources / name for name in ("Engine", "Runtime")]
    if any(path.is_symlink() or (path.exists() and not path.is_dir()) for path in paths):
        parser.error("Expected ordinary generated Engine and Runtime directories")

    # Keep the Python version, relocation and license rules in the existing Mac builder.
    embed_runtime = runpy.run_path(str(HERE.parent / "scripts/build_app.py"))["embed_runtime"]
    with tempfile.TemporaryDirectory(prefix="folder-assets-", dir=resources) as temporary:
        staging = Path(temporary)
        shutil.copytree(
            REPO / "agent_authority",
            staging / "Engine/agent_authority",
            ignore=shutil.ignore_patterns("__pycache__", "*.pyc", "browser_static"),
        )
        for image in embed_runtime(staging / "Runtime", runtime):
            subprocess.run(
                ["codesign", "--force", "--sign", "-", "--options", "runtime", image],
                check=True,
            )
        previous = staging / "prior"
        previous.mkdir()
        installed = []
        try:
            for path in paths:
                if path.exists():
                    path.rename(previous / path.name)
                (staging / path.name).rename(path)
                installed.append(path)
        except OSError:
            for path in reversed(installed):
                path.rename(staging / path.name)
            for prior_path in previous.iterdir():
                prior_path.rename(resources / prior_path.name)
            raise


if __name__ == "__main__":
    main()
