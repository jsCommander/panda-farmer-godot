"""Run Godot exports and imports with the isolated test profile."""

import os
import re
import shutil
import subprocess
from pathlib import Path

from scripts.project_env import ROOT, project_settings


ANSI = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]")
DIAGNOSTICS = re.compile(
    r"^\s*(?:(?:SCRIPT|USER|SHADER)\s+)?(?:ERROR|WARNING):"
    r"|\[(?:WARN|WARNING|ERROR)\]|(?:Parse|Parser|Compile) Error:"
    r"|Leaked instance:|Resource still in use:", re.MULTILINE,
)


def godot_environment(root: Path = ROOT) -> dict[str, str]:
    env = dict(os.environ, NO_COLOR="1")
    env.update(project_settings("GODOT_BIN", root=root))
    app = Path("/Applications/Godot.app/Contents/MacOS/Godot")
    godot = env.get("GODOT_BIN") or shutil.which("godot") or shutil.which("godot4")
    if not godot and app.is_file():
        godot = str(app)
    if not godot:
        raise RuntimeError("Install Godot or set GODOT_BIN to its executable path.")
    env["GODOT_BIN"] = godot
    return env


def run_godot(arguments: list[str], root: Path, env: dict[str, str], log: Path) -> None:
    with log.open("w") as stream:
        result = subprocess.run(
            [env["GODOT_BIN"], "--headless", "--path", str(root), *arguments, "--", "--test-profile"],
            cwd=root, env=env, stdout=stream, stderr=subprocess.STDOUT,
        )
    if result.returncode or DIAGNOSTICS.search(ANSI.sub("", log.read_text(errors="replace"))):
        raise RuntimeError(f"Godot build failed; see {log}")


def import_staged_project(root: Path, env: dict[str, str], log: Path) -> None:
    config = root / "project.godot"
    project = config.read_text()
    # Godot loads the project theme before the first font import.
    config.write_text(re.sub(r"^theme/custom=.*\n", "", project, flags=re.MULTILINE))
    try:
        run_godot(["--editor", "--import", "--quit"], root, env, log)
    finally:
        config.write_text(project)
