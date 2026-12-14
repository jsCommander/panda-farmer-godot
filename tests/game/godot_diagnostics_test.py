"""Run only explicitly selected checks; no arguments list the available choices.

--check waves runs Python only. --scene selects a Godot scene; --test selects
one exact story within it. Import is separate (--import). --all explicitly runs
offline checks, import and user stories, never the technical Godot suites.
Scenes also remain directly runnable without this optional wrapper.
"""

from __future__ import annotations

import argparse
import os
import re
import shlex
import shutil
import subprocess
import threading
import unittest
from concurrent.futures import ThreadPoolExecutor, as_completed
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path
from time import monotonic
from uuid import uuid4

ROOT = Path(__file__).resolve().parents[2]
OFFLINE_CHECKS = (
    "waves", "player-text", "answers", "georgian-progression", "english-progression", "references", "pets", "backgrounds",
    "catalog", "balance", "equipment", "audio",
)
# Only this explicit aggregate is run by --all. Adding a .tscn never adds a launch.
USER_SCENES = (
    "tests/game/campaign/play_campaign.tscn",
    "tests/game/campaign/practice_learning.tscn",
    "tests/game/campaign/switch_learning_language.tscn",
    "tests/game/campaign/restore_progress.tscn",
    "tests/game/campaign/save_transfer.tscn",
    "tests/game/battle/play_combat.tscn",
    "tests/game/battle/read_damage_and_status.tscn",
    "tests/game/presentation/read_map_and_catalog.tscn",
    "tests/game/journey/shop_to_victory.tscn",
    "tests/game/journey/equip_skills.tscn",
)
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


@dataclass(frozen=True)
class EngineCheck:
    name: str
    arguments: tuple[str, ...]
    user_arguments: tuple[str, ...] = ()
    summary: str = ""
    timeout: int = 60

    def command(self, executable: str) -> list[str]:
        return [executable, "--headless", "--path", str(ROOT), *self.arguments,
                "--", "--test-profile", *self.user_arguments]


def argument_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="append", default=[], choices=OFFLINE_CHECKS,
                        help="Run only this offline Python check (repeatable; no Godot)")
    parser.add_argument("--scene", action="append", default=[], help="Run only this .tscn (repeatable)")
    parser.add_argument("--test", action="append", default=[], help="Exact full story name; requires one --scene (repeatable)")
    parser.add_argument("--list-tests", action="store_true", help="List names in one --scene without running story bodies")
    parser.add_argument("--import", dest="import_assets", action="store_true", help="Explicitly check headless editor import")
    parser.add_argument("--all", action="store_true", help="Explicitly run offline checks, import and all user-story scenes")
    parser.add_argument("--list", action="store_true", help="Show available choices without starting Godot")
    parser.add_argument("--dry-run", action="store_true", help="Print selected checks and commands without running them")
    parser.add_argument("--user-arg", action="append", default=[], help="Extra scene argument (use --user-arg=--flag)")
    return parser


def selected_checks(options: argparse.Namespace, parser: argparse.ArgumentParser) -> tuple[list[str], list[EngineCheck]]:
    if options.all and (options.check or options.scene or options.test or options.import_assets
                        or options.list_tests or options.user_arg):
        parser.error("--all cannot be combined with individual selections")
    if (options.test or options.list_tests) and len(options.scene) != 1:
        parser.error("--test and --list-tests require exactly one --scene")
    if options.user_arg and not options.scene:
        parser.error("--user-arg requires an explicit --scene")
    if options.list_tests and (options.check or options.import_assets or options.test):
        parser.error("--list-tests only lists the selected scene; do not combine it with other checks")
    if options.test and any(argument.startswith("--test=") for argument in options.user_arg):
        parser.error("Choose --test or --user-arg=--test=..., not both")
    if any(argument == "--list-tests" for argument in options.user_arg):
        parser.error("Use --list-tests directly")
    named_tests = options.test + [argument.removeprefix("--test=") for argument in options.user_arg
                                  if argument.startswith("--test=")]
    if any(not name.strip() for name in named_tests):
        parser.error("--test requires a nonempty exact story name")
    if sum(argument.startswith("--test=") for argument in options.user_arg) > 1:
        parser.error("Use repeated --test options to run multiple named stories independently")

    offline = list(dict.fromkeys(OFFLINE_CHECKS if options.all else options.check))
    checks: list[EngineCheck] = []
    if options.import_assets or options.all:
        checks.append(EngineCheck("import", ("--editor", "--import", "--quit"), timeout=150))
    for relative in dict.fromkeys(USER_SCENES if options.all else options.scene):
        path = (ROOT / relative.removeprefix("res://")).resolve()
        if not path.is_relative_to(ROOT) or not path.is_file() or path.suffix != ".tscn":
            parser.error(f"Missing project scenario: {relative}")
        legacy = {"shutdown_test": "Shutdown", "logger_test": "Logger",
                  "save_reset_test": "Save persistence", "dev_menu_test": "Dev menu"}
        if path.stem in legacy and (named_tests or options.list_tests):
            parser.error(f"{path.name} does not support named stories")
        for test in dict.fromkeys(options.test or [""]):
            user_arguments = list(options.user_arg)
            if test:
                user_arguments.append("--test=" + test)
            if options.list_tests:
                user_arguments.append("--list-tests")
            if options.list_tests:
                summary = rf"LIST {re.escape(path.stem)}: [1-9]\d* tests"
            elif path.stem in legacy:
                summary = rf"{legacy[path.stem]}: [1-9]\d* checks, 0 failures"
            else:
                count = "1" if named_tests else r"[1-9]\d*"
                summary = rf"PASS {re.escape(path.stem)}: {count} tests, 0 failed; [1-9]\d* assertions, 0 failures"
            name = f"{len(checks) + 1:02d}-{path.parent.name}-{path.stem}"
            checks.append(EngineCheck(name, ("res://" + path.relative_to(ROOT).as_posix(),),
                                      tuple(user_arguments), summary))
    return offline, checks


def run_offline(names: list[str]) -> bool:
    # Use unittest directly, not a second framework or a copy of gameplay logic.
    from content.resource_checks_test import ResourceChecksTest
    from content.balance_test import BalanceTest
    from content.catalog_test import CatalogTest
    from content.equipment_fit_test import EquipmentFitTest
    from audio_assets_test import AudioAssetsTest

    suite = unittest.TestSuite()
    for name in names:
        if name == "audio":
            suite.addTests(unittest.defaultTestLoader.loadTestsFromTestCase(AudioAssetsTest))
        elif name in ("catalog", "balance", "equipment"):
            case = {"catalog": CatalogTest, "balance": BalanceTest, "equipment": EquipmentFitTest}[name]
            suite.addTests(unittest.defaultTestLoader.loadTestsFromTestCase(case))
        elif name == "pets":
            suite.addTest(ResourceChecksTest("test_pets"))
        else:
            suite.addTest(ResourceChecksTest("test_" + name.replace("-", "_")))
    return unittest.TextTestRunner(verbosity=2).run(suite).wasSuccessful()


def run_engine(checks: list[EngineCheck]) -> bool:
    executable = os.environ.get("GODOT_BIN") or shutil.which("godot") or shutil.which("godot4")
    if not executable:
        print("Install Godot or set GODOT_BIN to its executable path")
        return False
    output_dir = ROOT / "temp/ui-review/diagnostics" / (datetime.now().strftime("%Y%m%d-%H%M%S-") + uuid4().hex[:8])
    output_dir.mkdir(parents=True)
    (ROOT / "temp/.gdignore").touch()
    print(f"Godot diagnostics logs: {output_dir.relative_to(ROOT)}", flush=True)

    def run(check: EngineCheck) -> bool:
        started = monotonic()
        log = output_dir / (check.name + ".log")
        try:
            result = launch(check.command(executable), check.timeout)
        except OSError as error:
            log.write_text(str(error) + "\n", encoding="utf-8")
            print(f"FAIL {check.name}: {error}; see {log}", flush=True)
            return False
        except subprocess.TimeoutExpired as error:
            captured = error.stdout or ""
            text = captured.decode("utf-8", errors="replace") if isinstance(captured, bytes) else captured
            log.write_text(text + "\nPROCESS TIMEOUT\n", encoding="utf-8")
            print(f"FAIL {check.name}: timeout; see {log}", flush=True)
            return False
        log.write_text(result.stdout, encoding="utf-8")
        clean = result.returncode == 0 and not diagnostics(result.stdout)
        complete = not check.summary or re.search(check.summary, result.stdout) is not None
        if "logger_test.tscn" in " ".join(check.arguments):
            complete = complete and "debug-enabled-marker" in result.stdout and "debug-disabled-marker" not in result.stdout
        passed = clean and complete
        print(f"{'PASS' if passed else 'FAIL'} {check.name}: {monotonic() - started:.2f}s; {log.relative_to(ROOT)}", flush=True)
        return passed

    # Import is a separate explicit selection, completed before any scene loads.
    scenes = checks
    if checks[0].name == "import":
        if not run(checks[0]):
            return False
        scenes = checks[1:]
    if not scenes:
        return True
    with ThreadPoolExecutor(max_workers=min(4, len(scenes))) as workers:
        results = [future.result() for future in as_completed([workers.submit(run, check) for check in scenes])]
    return all(results)


def main(arguments: list[str] | None = None) -> int:
    parser = argument_parser()
    options = parser.parse_args(arguments)
    offline, engine = selected_checks(options, parser)
    if options.list or not (offline or engine):
        parser.print_help()
        print("\nUser-story scenes in --all:\n  " + "\n  ".join(USER_SCENES))
        return 0
    if options.dry_run:
        for name in offline:
            print("Python check: " + name)
        for check in engine:
            print(shlex.join(check.command("godot")))
        return 0
    if offline and not run_offline(offline):
        return 1
    return 0 if not engine or run_engine(engine) else 1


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


if __name__ == "__main__":
    raise SystemExit(main())
