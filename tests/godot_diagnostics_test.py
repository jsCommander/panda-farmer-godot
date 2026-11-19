"""Fail normal import/game/UI checks on any engine or application diagnostic.

Runs in fresh Godot processes, always with --test-profile. Evidence is retained
under ignored releases/ui-review/, including stdout/stderr and shutdown output.
Negative persistence tests and the documented balance-failure baseline are not
clean-log checks; they must still be run separately, not silently allowlisted here.
"""

from __future__ import annotations

import os
import re
import shutil
import subprocess
import unittest
from datetime import datetime
from pathlib import Path
from uuid import uuid4

ROOT = Path(__file__).resolve().parents[1]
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
            ("logger", ["res://tests/logger_test.tscn"], [], r"Logger: \d+ checks, 0 failures"),
            ("save-reset", ["res://tests/save_reset_test.tscn"], [], r"Save reset: \d+ checks, 0 failures"),
            ("export-smoke", ["res://tests/export_test.tscn"], [], r"Export smoke tests: \d+ checks, 0 failures"),
            ("map-menu-exit", ["res://tests/shutdown_test.tscn"], [], r"Shutdown: \d+ checks, 0 failures"),
            ("map-window-exit", ["res://tests/shutdown_test.tscn"], ["--window-close"], r"Shutdown: \d+ checks, 0 failures"),
            ("battle-menu-exit", ["res://tests/shutdown_test.tscn"], ["--battle"], r"Shutdown: \d+ checks, 0 failures"),
            ("battle-window-exit", ["res://tests/shutdown_test.tscn"], ["--battle", "--window-close"], r"Shutdown: \d+ checks, 0 failures"),
            ("battle-feedback", ["res://tests/battle_feedback_test.tscn"], [], r"Battle feedback: \d+ checks, 0 failures"),
            ("audio", ["res://tests/audio_test.tscn"], [], r"Audio: \d+ checks, 0 failures"),
            ("particle-effects", ["res://tests/particle_effects_test.tscn"], [], r"Particle effects: \d+ checks, 0 failures"),
            ("forest-boss", ["res://tests/forest_boss_test.tscn"], [], r"Forest boss: \d+ checks, 0 failures"),
            ("battle-dialogs", ["res://tests/battle_dialogs_test.tscn"], [], r"Battle dialogs: \d+ checks, 0 failures"),
            ("battle-result", ["res://tests/battle_result_test.tscn"], [], r"Battle result: \d+ checks, 0 failures"),
            ("active-skills", ["res://tests/active_skills_test.tscn"], [], r"Active skills: \d+ checks, 0 failures"),
            ("build-effects", ["res://tests/build_effects_test.tscn"], [], r"Build effects: \d+ checks, 0 failures"),
            ("debuff-instances", ["res://tests/debuff_instances_test.tscn"], [], r"Debuff instances: \d+ checks, 0 failures"),
            ("build-progression", ["res://tests/build_progression_test.tscn"], [], r"Build progression: \d+ checks, 0 failures"),
            ("zone-redesign", ["res://tests/zone_redesign_test.tscn"], [], r"Zone redesign: \d+ checks, 0 failures"),
            ("equipment-fit", ["res://tests/equipment_fit_test.tscn"], [], r"Equipment fit: 51 items, 630 combinations, \d+ checks, 0 failures"),
            ("equipment", ["res://tests/equipment_test.tscn"], [], r"Equipment tests: \d+ checks, 0 failures"),
            ("enemy-rules", ["res://tests/enemy_rules_test.tscn"], [], r"Enemy rules: \d+ checks, 0 failures"),
            ("packs", ["res://tests/packs_test.tscn"], [], r"Pack tests: \d+ checks, 0 failures"),
            ("math", ["res://tests/math_test.tscn"], [], r"Math tests: \d+ authored questions, \d+ checks, 0 failures"),
            ("redesign-balance", ["res://tests/redesign_balance_test.tscn"], [], r"Redesign balance: \d+ checks, 0 failures"),
            ("navigation", ["res://tests/map_navigation_test.tscn"], [], r"Map navigation: \d+ checks, 0 failures"),
            ("usability", ["res://tests/usability_test.tscn"], [], r"Usability tests: \d+ checks, 0 failures"),
            ("catalog", ["res://tests/catalog_ui_test.tscn"], [], r"Catalog UI: \d+ checks, 0 failures"),
        ]
        for name, arguments, user_arguments, summary in cases:
            with self.subTest(launch=name):
                command = [executable, "--headless", "--path", str(ROOT), *arguments, "--", "--test-profile", *user_arguments]
                try:
                    result = subprocess.run(command, cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                            text=True, encoding="utf-8", errors="replace", timeout=90, check=False)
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
    unittest.main()
