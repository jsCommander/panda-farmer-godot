#!/usr/bin/env python3
"""Build the native Panda AppShell with the shared published game base."""

import argparse
import sys
import tempfile
from pathlib import Path

from build_android import build as build_android
from scripts.game_content import prepare_shell
from scripts.godot_build import godot_environment, import_staged_project, run_godot
from scripts.project_env import ROOT


DESKTOP_TARGETS = {
    "linux": ("Linux", "Panda.x86_64"),
    "macos": ("macOS", "Panda.zip"),
}


def build(platform: str, root: Path = ROOT) -> Path:
    if platform == "android":
        return build_android(root=root)

    preset, filename = DESKTOP_TARGETS[platform]
    env = godot_environment(root)
    logs = root / "temp" / "ui-review" / f"{platform}-release"
    logs.mkdir(parents=True, exist_ok=True)
    (root / "temp" / ".gdignore").touch()
    destination = root / "releases" / platform / filename
    with tempfile.TemporaryDirectory(prefix="shell-", dir=logs) as temporary:
        work = Path(temporary)
        project = work / "project"
        prepare_shell(root, project)
        import_staged_project(project, env, logs / "import.log")
        artifact = work / filename
        run_godot(["--export-release", preset, str(artifact)], project, env, logs / "export.log")
        if not artifact.is_file() or artifact.stat().st_size == 0:
            raise RuntimeError(f"Godot did not create a {preset} build; see {logs / 'export.log'}")
        destination.parent.mkdir(parents=True, exist_ok=True)
        artifact.replace(destination)
    print(f"{preset} build is ready: {destination}", flush=True)
    return destination


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("platform", choices=("android", *DESKTOP_TARGETS))
    args = parser.parse_args(argv)
    try:
        build(args.platform)
    except (OSError, RuntimeError, ValueError, KeyError) as error:
        print(f"Error: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
