#!/usr/bin/env python3
"""Publish the shared game base PCK or cumulative patch to GitHub Releases."""

from __future__ import annotations

import argparse
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from scripts import game_content as content
from scripts.generate_data_registry import generate as generate_data_registry
from scripts.godot_build import godot_environment, import_staged_project, run_godot
from scripts.project_env import ROOT


def publish(kind: str, root: Path = ROOT) -> str:
    visibility = subprocess.check_output(
        ["gh", "repo", "view", content.REPOSITORY, "--json", "visibility", "--jq", ".visibility"],
        text=True,
    ).strip()
    if visibility != "PUBLIC":
        raise RuntimeError(f"{content.REPOSITORY} is private. Panda needs anonymous access to its releases.")
    previous = content.latest_manifest()
    if kind == "patch" and previous is None:
        raise RuntimeError("Publish a base before publishing a patch.")
    revision = 1 if previous is None else previous["revision"] + 1
    if revision > content.MAX_REVISION:
        raise ValueError("Content revision exceeds this channel's supported range.")

    env = godot_environment(root)
    logs = root / "temp/ui-review/game-content"
    logs.mkdir(parents=True, exist_ok=True)
    (root / "temp/.gdignore").touch()
    with tempfile.TemporaryDirectory(prefix="publish-", dir=logs) as work_dir:
        work = Path(work_dir)
        asset = work / f"{kind}.pck"
        arguments = ["--export-pack", content.CONTENT_PRESET, str(asset)]
        if kind == "patch":
            base = content.download_base(previous, work / "published-base.pck")
            arguments = ["--export-patch", content.CONTENT_PRESET, str(asset), "--patches", str(base)]
        # Use a clean project so an editor or stale export cache cannot affect the pack.
        project = work / "project"
        shutil.copytree(root, project, ignore=shutil.ignore_patterns(
            ".git", ".godot", ".env", ".env.*", "temp", "releases", "__pycache__",
            "panda-save-*.json", "*.jks", "*.keystore", "*.p12", "*.pfx",
        ))
        generate_data_registry(project)
        import_staged_project(project, env, logs / "import.log")
        run_godot(arguments, project, env, logs / f"{kind}.log")
        size = asset.stat().st_size
        if not 0 < size <= content.MAX_PACK_BYTES:
            raise ValueError("The content package exceeds the shell's size limit.")
        content.check_pack_format(asset)
        digest = content.sha256(asset)
        packaged = work / f"{kind}-{digest}.pck"
        asset.rename(packaged)
        descriptor = {"size": size, "sha256": digest}
        if kind == "patch" and size >= previous["base"]["size"]:
            raise ValueError("The patch is at least as large as its base. Publish a new base instead.")
        manifest = {"channel": content.CHANNEL, "revision": revision,
                    "base": dict(descriptor, revision=revision), "patch": None}
        if kind == "patch":
            manifest["base"] = previous["base"]
            manifest["patch"] = dict(descriptor, baseSha256=previous["base"]["sha256"])
        index = work / "latest.json"
        index.write_text(json.dumps(manifest, separators=(",", ":")) + "\n", encoding="utf-8")
        tag = content.release_tag(revision)
        # gh uploads both assets to a draft before publishing it as Latest.
        subprocess.run(["gh", "release", "create", tag, str(packaged), str(index),
                        "--repo", content.REPOSITORY, "--latest",
                         "--title", f"Panda game content r{revision}", "--notes", ""], check=True)
    return tag


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("kind", choices=("base", "patch"))
    args = parser.parse_args(argv)
    try:
        if shutil.which("gh") is None:
            raise RuntimeError("The GitHub CLI (gh) is required to publish a release.")
        publish(args.kind)
    except (OSError, RuntimeError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        print(f"Error: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
