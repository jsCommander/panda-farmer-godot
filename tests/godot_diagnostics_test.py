"""Optional clean-log audit; individual stories run directly as Godot scenes.

Default: import, map/battle shutdown and a small navigation/shop smoke check.
--scene tests/battle/summon_pet.tscn audits only that story; --all explicitly
audits all stories and the separate persistence/dev-console safety checks.
"""

from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import threading
import unittest
from datetime import datetime
from pathlib import Path
from uuid import uuid4

ROOT = Path(__file__).resolve().parents[1]
SELECTED_SCENES: list[str] = []
ALL_SCENARIOS = False
ANSI = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]")
DIAGNOSTIC = re.compile(
    r"^\s*(?:(?:SCRIPT|USER|SHADER)\s+)?(?:WARNING|ERROR):"
    r"|\[(?:WARN|WARNING|ERROR)\]"
    r"|^\s*(?:Parse|Parser|Compile) Error:"
    r"|(?:Leaked instance|Resource still in use):",
    re.IGNORECASE,
)


def diagnostics(output: str) -> list[str]:
    return [line for line in ANSI.sub("", output).splitlines() if DIAGNOSTIC.search(line)]


def launch(command: list[str], timeout: int) -> subprocess.CompletedProcess[str]:
    """Keep every output line and stop a broken launch instead of waiting on its scene."""
    lines: list[str] = []
    with subprocess.Popen(command, cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                          text=True, encoding="utf-8", errors="replace") as process:
        def collect() -> None:
            for line in process.stdout:
                lines.append(line)
                # Script failures abort the runner before it can finish; assertions
                # and other diagnostics must still reach their normal fixture cleanup.
                if re.search(r"SCRIPT ERROR:|(?:Parse|Parser|Compile) Error:", line) and process.poll() is None:
                    try:
                        process.terminate()
                    except ProcessLookupError:
                        pass

        reader = threading.Thread(target=collect, daemon=True)
        reader.start()
        try:
            process.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()
            reader.join()
            raise subprocess.TimeoutExpired(command, timeout, output="".join(lines))
        reader.join()
        return subprocess.CompletedProcess(command, process.returncode, "".join(lines))


class GodotDiagnosticsTest(unittest.TestCase):
    def test_detector(self) -> None:
        dirty = (
            "WARNING: leaked objects\nERROR: resources still in use\n"
            "SCRIPT ERROR: invalid access\nUSER WARNING: fixture\n"
            "SHADER ERROR: invalid shader\nParse Error: invalid script\n"
            "[date] [WARN] (component) pool exhausted\n"
            "[date] [ERROR] (component) failed\n"
            "Leaked instance: GDScript\nResource still in use: res://fixture.gd\n"
            "\x1b[31mERROR: colored diagnostic\x1b[0m"
        )
        self.assertEqual(len(diagnostics(dirty)), 11)
        self.assertEqual(diagnostics("Godot Engine v4.7.2\n[date] [INFO] (DR) loaded\n478 checks, 0 failures"), [])

    def test_normal_launches_have_clean_logs(self) -> None:
        executable = os.environ.get("GODOT_BIN") or shutil.which("godot") or shutil.which("godot4")
        self.assertIsNotNone(executable, "Install Godot or set GODOT_BIN to its executable path")
        output_dir = ROOT / "releases/ui-review/diagnostics" / (datetime.now().strftime("%Y%m%d-%H%M%S-") + uuid4().hex[:8])
        output_dir.mkdir(parents=True)
        print(f"Godot diagnostics logs: {output_dir.relative_to(ROOT)}", flush=True)
        cases = [
            ("import", ["--editor", "--import", "--quit"], [], None),
            ("map-menu-exit", ["res://tests/shutdown_test.tscn"], [], r"Shutdown: \d+ checks, 0 failures"),
            ("battle-menu-exit", ["res://tests/shutdown_test.tscn"], ["--battle"], r"Shutdown: \d+ checks, 0 failures"),
        ]
        stories = ["tests/campaign/select_level.tscn", "tests/campaign/open_shop.tscn",
                   "tests/battle/start_selected_level.tscn"]
        if SELECTED_SCENES:
            cases = []
            stories = SELECTED_SCENES
        elif ALL_SCENARIOS:
            stories = [path.relative_to(ROOT).as_posix()
                       for directory in ("campaign", "battle", "utils", "journey")
                       for path in sorted((ROOT / "tests" / directory).glob("*.tscn"))]
            cases.extend([
                ("logger", ["res://tests/logger_test.tscn"], [], r"Logger: \d+ checks, 0 failures"),
                ("save-reset", ["res://tests/save_reset_test.tscn"], [], r"Save reset: \d+ checks, 0 failures"),
                ("dev-console", ["res://tests/dev_menu_test.tscn"], [], r"Dev menu: \d+ checks, 0 failures"),
                ("map-window-exit", ["res://tests/shutdown_test.tscn"], ["--window-close"], r"Shutdown: \d+ checks, 0 failures"),
                ("battle-window-exit", ["res://tests/shutdown_test.tscn"], ["--battle", "--window-close"], r"Shutdown: \d+ checks, 0 failures"),
            ])
        for relative in stories:
            path = ROOT / relative.removeprefix("res://")
            self.assertTrue(path.is_file() and path.suffix == ".tscn", f"Missing scenario: {relative}")
            name = path.parent.name + "-" + path.stem
            cases.append((name, ["res://" + path.relative_to(ROOT).as_posix()], [],
                          rf"PASS {re.escape(path.stem)}: [1-9]\d* checks, 0 failures"))
        for name, arguments, user_arguments, summary in cases:
            with self.subTest(launch=name):
                command = [executable, "--headless", "--path", str(ROOT), *arguments, "--", "--test-profile", *user_arguments]
                try:
                    result = launch(command, timeout=150)
                except subprocess.TimeoutExpired as error:
                    captured = error.stdout or b""
                    output = captured.decode("utf-8", errors="replace") if isinstance(captured, bytes) else captured
                    (output_dir / f"{name}.log").write_text(output + "\nPROCESS TIMEOUT\n", encoding="utf-8")
                    self.fail(f"{name} timed out; see {output_dir / (name + '.log')}")
                log = output_dir / f"{name}.log"
                log.write_text(result.stdout, encoding="utf-8")
                self.assertEqual(result.returncode, 0, f"{name} exited with {result.returncode}; see {log}")
                self.assertEqual(diagnostics(result.stdout), [], f"{name} produced diagnostics; see {log}")
                if summary is not None:
                    self.assertRegex(result.stdout, summary, f"{name} did not finish its checks; see {log}")
                if name == "logger":
                    self.assertIn("debug-enabled-marker", result.stdout)
                    self.assertNotIn("debug-disabled-marker", result.stdout)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    selection = parser.add_mutually_exclusive_group()
    selection.add_argument("--scene", action="append", default=[], help="Audit only this Godot scenario (repeatable)")
    selection.add_argument("--all", action="store_true", help="Explicitly audit every scenario and safety check")
    options = parser.parse_args()
    SELECTED_SCENES = options.scene
    ALL_SCENARIOS = options.all
    unittest.main(argv=[__file__])
