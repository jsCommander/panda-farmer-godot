"""Explicit engine-only check of the kit runner; excluded from offline *_test.py discovery."""

from pathlib import Path
import os
import re
import shutil
import subprocess
import unittest
from uuid import uuid4

from godot_diagnostics_test import diagnostics

ROOT = Path(__file__).resolve().parents[2]


class TestSuiteTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.executable = os.environ.get("GODOT_BIN") or shutil.which("godot") or shutil.which("godot4")
        if not cls.executable:
            raise RuntimeError("Install Godot or set GODOT_BIN")
        cls.output = ROOT / "temp/ui-review/test-suite" / uuid4().hex
        cls.project = cls.output / "standalone"
        cls.project.mkdir(parents=True)
        (ROOT / "temp/.gdignore").touch()
        (cls.project / "project.godot").write_text(
            'config_version=5\n[application]\nconfig/name="Kit tests"\n'
            '[rendering]\nrenderer/rendering_method="gl_compatibility"\n', encoding="utf-8")
        for relative in ("game_kit/components/testing/test_suite.gd", "game_kit/components/testing/test_suite.tscn",
                         "tests/game/fixtures/named_tests.gd", "tests/game/fixtures/named_tests.tscn"):
            target = cls.project / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / relative, target)
        imported = cls.run_godot("import", ["--editor", "--import", "--quit"])
        if imported.returncode or diagnostics(imported.stdout):
            raise RuntimeError("Standalone kit import failed: " + imported.stdout)

    @classmethod
    def run_godot(cls, label: str, engine_args: list[str], *user_args: str) -> subprocess.CompletedProcess[str]:
        result = subprocess.run([cls.executable, "--headless", "--path", str(cls.project), *engine_args,
                                 "--", "--test-profile", *user_args], capture_output=True, text=True, timeout=15)
        (cls.output / (label + ".log")).write_text(result.stdout + result.stderr, encoding="utf-8")
        return subprocess.CompletedProcess(result.args, result.returncode, result.stdout + result.stderr)

    def run_fixture(self, label: str, *arguments: str) -> subprocess.CompletedProcess[str]:
        return self.run_godot(label, ["res://tests/game/fixtures/named_tests.tscn"], *arguments)

    def test_runs_sync_async_and_hooks_without_game_services(self) -> None:
        result = self.run_fixture("normal")
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertEqual(diagnostics(result.stdout), [])
        self.assertIn("2 tests, 0 failed; 3 assertions, 0 failures", result.stdout)
        self.assertEqual(result.stdout.count("CLEANUP "), 2)

    def test_lists_without_running_bodies_or_hooks(self) -> None:
        result = self.run_fixture("list", "--list-tests")
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertEqual(diagnostics(result.stdout), [])
        self.assertIn("LIST named_tests: 2 tests", result.stdout)
        self.assertNotRegex(result.stdout, r"(?m)^(RUN|CLEANUP) ")

    def test_selects_the_exact_nested_name(self) -> None:
        name = "Reporting > Isolation > runs an asynchronous body with fresh state"
        result = self.run_fixture("selected", "--test=" + name)
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertEqual(diagnostics(result.stdout), [])
        self.assertEqual(re.findall(r"(?m)^RUN (.+)$", result.stdout), [name])
        self.assertIn("1 tests, 0 failed; 2 assertions, 0 failures", result.stdout)
        listed = self.run_fixture("selected-list", "--test=" + name, "--list-tests")
        self.assertEqual(listed.returncode, 0, listed.stdout)
        self.assertIn("LIST named_tests: 1 tests", listed.stdout)
        self.assertNotIn("CLEANUP ", listed.stdout)

    def test_unknown_selection_fails_instead_of_passing_zero_tests(self) -> None:
        for arguments in (("--test=missing",), ("--test=missing", "--list-tests")):
            with self.subTest(arguments=arguments):
                result = self.run_fixture("missing-" + str(len(arguments)), *arguments)
                self.assertEqual(result.returncode, 1, result.stdout)
                self.assertIn("No tests matched: missing", result.stdout)
                self.assertNotIn("CLEANUP ", result.stdout)

    def test_multiple_exact_selections_share_a_process_and_report_missing_names(self) -> None:
        first = "Reporting > runs a synchronous body"
        second = "Reporting > Isolation > runs an asynchronous body with fresh state"
        result = self.run_fixture("batch", "--test=" + second, "--test=" + first)
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertEqual(diagnostics(result.stdout), [])
        self.assertEqual(re.findall(r"(?m)^RUN (.+)$", result.stdout), [first, second])
        self.assertIn("2 tests, 0 failed; 3 assertions, 0 failures", result.stdout)
        self.assertEqual(result.stdout.count("CLEANUP "), 2)

        mixed = self.run_fixture("batch-missing", "--test=" + first, "--test=missing")
        self.assertEqual(mixed.returncode, 1, mixed.stdout)
        self.assertEqual(re.findall(r"(?m)^RUN (.+)$", mixed.stdout), [first])
        self.assertIn("No tests matched: missing", mixed.stdout)

    def test_empty_suite_fails(self) -> None:
        result = self.run_fixture("empty-suite", "--empty-suite")
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("No tests matched", result.stdout)
        self.assertIn("0 tests, 0 failed; 1 assertions, 1 failures", result.stdout)

    def test_failure_is_named_cleaned_and_does_not_skip_the_next_test(self) -> None:
        result = self.run_fixture("failure", "--fail-first")
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("FAIL [Reporting > runs a synchronous body]: Intentional reporting fixture failure", result.stdout)
        self.assertIn("PASS Reporting > Isolation > runs an asynchronous body with fresh state", result.stdout)
        self.assertIn("2 tests, 1 failed; 3 assertions, 1 failures", result.stdout)
        self.assertEqual(result.stdout.count("CLEANUP "), 2)

    def test_empty_body_is_not_rescued_by_fixture_assertions(self) -> None:
        result = self.run_fixture("empty", "--empty-body")
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("Test body made no assertions", result.stdout)
        self.assertIn("2 tests, 1 failed", result.stdout)
        self.assertEqual(result.stdout.count("CLEANUP "), 2)

    def test_engine_failures_are_named_and_cannot_pass_after_a_check(self) -> None:
        for argument, message in (("--assert-first", "Intentional internal contract failure"),
                                  ("--error-first", "Intentional engine diagnostic"),
                                  ("--assert-setup", "Intentional setup contract failure"),
                                  ("--assert-cleanup", "Intentional cleanup contract failure")):
            with self.subTest(argument=argument):
                result = self.run_fixture(argument.removeprefix("--"), argument)
                self.assertEqual(result.returncode, 1, result.stdout)
                self.assertIn(message, result.stdout)
                self.assertIn("Engine diagnostic:", result.stdout)
                self.assertIn("FAIL Reporting > runs a synchronous body (", result.stdout)
                self.assertIn("PASS Reporting > Isolation > runs an asynchronous body with fresh state (", result.stdout)
                self.assertIn("2 tests, 1 failed", result.stdout)
                self.assertEqual(result.stdout.count("CLEANUP "), 2)

    def test_timeout_cleans_up_and_returns_failure(self) -> None:
        result = self.run_fixture("timeout", "--timeout")
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("FAIL [Reporting > Isolation > runs an asynchronous body with fresh state]", result.stdout)
        self.assertIn("Suite exceeded its real-time deadline", result.stdout)
        self.assertIn("2 tests, 1 failed", result.stdout)
        self.assertEqual(result.stdout.count("CLEANUP "), 2)


if __name__ == "__main__":
    unittest.main()
