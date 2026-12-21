"""Check selection and safe commands with no engine processes."""

import contextlib
import io
import unittest
from unittest.mock import patch

import godot_diagnostics_test as runner


class CheckSelectionTest(unittest.TestCase):
    def select(self, *arguments: str) -> tuple[list[str], list[runner.EngineCheck]]:
        parser = runner.argument_parser()
        return runner.selected_checks(parser.parse_args(arguments), parser)

    def test_no_selection_shows_choices_without_running_anything(self) -> None:
        with patch.object(runner, "run_engine") as engine, patch.object(runner, "run_offline") as offline:
            with contextlib.redirect_stdout(io.StringIO()) as output:
                self.assertEqual(runner.main([]), 0)
            self.assertIn("--check", output.getvalue())
            engine.assert_not_called()
            offline.assert_not_called()

    def test_offline_selection_never_looks_for_or_starts_godot(self) -> None:
        with patch.object(runner, "run_offline", return_value=True) as offline:
            with patch.object(runner, "run_engine") as engine, patch.object(runner.shutil, "which") as executable:
                self.assertEqual(runner.main(["--check", "waves", "--check", "answers", "--check", "balance",
                                              "--check", "catalog", "--check", "equipment"]), 0)
                offline.assert_called_once_with(["waves", "answers", "balance", "catalog", "equipment"])
                engine.assert_not_called()
                executable.assert_not_called()

    def test_exact_story_has_one_launch_without_implicit_import(self) -> None:
        name = "Equipment purchases > refuses a purchase when one coin is missing"
        offline, checks = self.select("--scene", runner.USER_SCENES[0], "--test", name)
        self.assertEqual(offline, [])
        self.assertEqual(len(checks), 1)
        self.assertEqual(checks[0].arguments, ("res://" + runner.USER_SCENES[0],))
        command = checks[0].command("godot")
        self.assertIn("--headless", command)
        self.assertEqual(command[command.index("--") + 1:], ["--test-profile", "--test=" + name])
        self.assertIn("1 tests, 0 failed", checks[0].summary)

    def test_background_selection_only_checks_source_artwork(self) -> None:
        offline, checks = self.select("--check", "backgrounds")
        self.assertEqual(offline, ["backgrounds"])
        self.assertEqual(checks, [])

    def test_multiple_selections_do_not_add_other_checks(self) -> None:
        offline, scenes = self.select("--scene", runner.USER_SCENES[0], "--scene", runner.USER_SCENES[-1])
        self.assertEqual(offline, [])
        self.assertEqual([scene.arguments for scene in scenes], [("res://" + runner.USER_SCENES[0],),
                                                                ("res://" + runner.USER_SCENES[-1],)])

    def test_multiple_stories_share_one_headless_scene_launch(self) -> None:
        offline, checks = self.select("--scene", runner.USER_SCENES[0], "--test", "first story",
                                      "--test", "second story", "--test", "first story")
        self.assertEqual(offline, [])
        self.assertEqual(len(checks), 1)
        self.assertEqual(checks[0].user_arguments, ("--test=first story", "--test=second story"))
        self.assertIn("2 tests, 0 failed", checks[0].summary)

    def test_invalid_selection_does_not_fall_back_to_running_everything(self) -> None:
        with contextlib.redirect_stderr(io.StringIO()):
            with self.assertRaises(SystemExit) as missing:
                self.select("--scene", "tests/game/missing.tscn")
            self.assertEqual(missing.exception.code, 2)
            with self.assertRaises(SystemExit) as empty:
                self.select("--scene", runner.USER_SCENES[0], "--test", "")
            self.assertEqual(empty.exception.code, 2)

    def test_explicit_all_excludes_engine_unit_and_catalog_sweeps(self) -> None:
        offline, checks = self.select("--all")
        self.assertEqual(offline, list(runner.OFFLINE_CHECKS))
        self.assertEqual(checks[0].arguments, ("--editor", "--import", "--quit"))
        self.assertEqual([check.arguments[0] for check in checks[1:]], ["res://" + scene for scene in runner.USER_SCENES])
        self.assertFalse(any("/utils/" in scene or "/content/" in scene or "execute_combat_turns" in scene
                             or "use_skill_system" in scene or "play_particles" in scene for scene in runner.USER_SCENES))

    def test_dry_run_never_executes_and_failure_returns_nonzero(self) -> None:
        with patch.object(runner, "run_engine", return_value=False) as engine:
            with patch.object(runner, "run_offline") as offline, contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(runner.main(["--all", "--dry-run"]), 0)
                engine.assert_not_called()
                offline.assert_not_called()
                self.assertEqual(runner.main(["--scene", runner.USER_SCENES[0]]), 1)
                engine.assert_called_once()


if __name__ == "__main__":
    unittest.main()
