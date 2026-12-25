"""Release build/signing contracts, using isolated fixtures and no real player data."""

from __future__ import annotations

import io
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
import build_android as release


class AndroidReleaseTest(unittest.TestCase):
    def setUp(self) -> None:
        directory: Path = ROOT / "temp/ui-review/release-tests"
        directory.mkdir(parents=True, exist_ok=True)
        self.temporary = tempfile.TemporaryDirectory(dir=directory)
        self.directory: Path = Path(self.temporary.name)
        self.root: Path = self.directory / "project with spaces"
        self.root.mkdir()
        self.apk: Path = self.root / "releases/android/Panda-1.2.3.apk"
        self.apk.parent.mkdir(parents=True)
        self.apk.write_bytes(b"fixture APK")

    def tearDown(self) -> None:
        self.temporary.cleanup()

    def test_missing_release_credentials_never_use_debug_credentials(self) -> None:
        env: dict[str, str] = {"ANDROID_DEBUG_KEY": "fixture-debug-key"}
        with self.assertRaisesRegex(RuntimeError, "ANDROID_RELEASE_KEY"), \
                patch.object(release, "run_tool") as tool:
            with release.signing_environment(env):
                self.fail("Missing release credentials must not initialize signing")
        tool.assert_not_called()

    def test_single_secret_supplies_godot_parameters_and_temporary_key_is_cleaned(self) -> None:
        bundle: str = release.encode_signing_key(b"fixture private key", "release", "fixture-secret")
        env: dict[str, str] = {"ANDROID_RELEASE_KEY": bundle, "JAVA_HOME": "/fixture/jdk"}
        with release.signing_environment(env) as configured:
            path: Path = Path(configured["GODOT_ANDROID_KEYSTORE_RELEASE_PATH"])
            self.assertEqual(path.read_bytes(), b"fixture private key")
            self.assertEqual(path.stat().st_mode & 0o777, 0o600)
            self.assertEqual(path.parent.stat().st_mode & 0o777, 0o700)
            self.assertEqual(configured["GODOT_ANDROID_KEYSTORE_RELEASE_USER"], "release")
            self.assertEqual(configured["GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD"], "fixture-secret")
            self.assertNotIn("ANDROID_RELEASE_KEY", configured)
        self.assertFalse(path.exists())
        self.assertEqual(env, {"ANDROID_RELEASE_KEY": bundle, "JAVA_HOME": "/fixture/jdk"})

    def test_invalid_bundle_is_rejected_without_exposing_it(self) -> None:
        for secret in ("invalid-private-secret", release.encode_signing_key(b"", "release", "private-secret")):
            with self.assertRaisesRegex(RuntimeError, "ANDROID_RELEASE_KEY") as error:
                with release.signing_environment({"ANDROID_RELEASE_KEY": secret}):
                    self.fail("Invalid key must not initialize a signing environment")
            self.assertNotIn(secret, str(error.exception))

    def test_temporary_signing_file_is_removed_on_failure(self) -> None:
        bundle: str = release.encode_signing_key(b"fixture key", "release", "fixture-secret")
        with self.assertRaisesRegex(RuntimeError, "fixture failure"):
            with release.signing_environment({"ANDROID_RELEASE_KEY": bundle}) as configured:
                path: Path = Path(configured["GODOT_ANDROID_KEYSTORE_RELEASE_PATH"])
                raise RuntimeError("fixture failure")
        self.assertFalse(path.exists())

    def test_debug_bundle_is_independent_and_old_godot_inputs_are_not_used(self) -> None:
        bundle: str = release.encode_signing_key(b"existing debug key", "androiddebugkey", "android")
        env: dict[str, str] = {"ANDROID_DEBUG_KEY": bundle, "ANDROID_RELEASE_KEY": "unselected-release-key",
                               "GODOT_ANDROID_KEYSTORE_DEBUG_PATH": "/old/path",
                               "GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD": "old-release-password"}
        with release.signing_environment(env, "debug") as configured:
            path: Path = Path(configured["GODOT_ANDROID_KEYSTORE_DEBUG_PATH"])
            self.assertEqual(path.read_bytes(), b"existing debug key")
            self.assertEqual(configured["GODOT_ANDROID_KEYSTORE_DEBUG_USER"], "androiddebugkey")
            self.assertEqual(configured["GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD"], "android")
            for name in ("ANDROID_RELEASE_KEY", "ANDROID_DEBUG_KEY", "GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD"):
                self.assertNotIn(name, configured)
        self.assertFalse(path.exists())
        with self.assertRaisesRegex(RuntimeError, "ANDROID_DEBUG_KEY"):
            with release.signing_environment({"GODOT_ANDROID_KEYSTORE_DEBUG_PATH": "/old/path"}, "debug"):
                self.fail("Legacy paths must not substitute for ANDROID_DEBUG_KEY")

    def test_release_filename_contains_the_android_version(self) -> None:
        (self.root / "export_presets.cfg").write_text('[preset.1]\nname="Android"\n[preset.1.options]\nversion/code=23\nversion/name="0.3.25"\npackage/unique_name="org.example.panda"\n')
        self.assertEqual(release.release_apk_path(self.root), self.root / "releases/android/Panda-0.3.25.apk")
        (self.root / "export_presets.cfg").write_text((self.root / "export_presets.cfg").read_text().replace("0.3.25", "../escape"))
        with self.assertRaisesRegex(ValueError, "filename-safe"):
            release.release_apk_path(self.root)

    def signing_environment(self) -> dict[str, str]:
        key: Path = self.directory / "release.jks"
        key.write_bytes(b"fixture key")
        keytool: Path = self.directory / "jdk/bin/keytool"
        keytool.parent.mkdir(parents=True)
        keytool.touch()
        return {"JAVA_HOME": str(self.directory / "jdk"), "ANDROID_HOME": "/fixture/sdk",
                "GODOT_ANDROID_KEYSTORE_RELEASE_PATH": str(key),
                "GODOT_ANDROID_KEYSTORE_RELEASE_USER": "release",
                "GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD": "fixture-secret"}

    def test_release_certificate_and_password_environment_are_checked(self) -> None:
        env: dict[str, str] = self.signing_environment()
        output: str = "Entry type: PrivateKeyEntry\nOwner: CN=Release\nSHA256: AA:BB\n"
        with patch.object(release, "run_tool", return_value=output) as tool:
            self.assertEqual(release.signing_certificate(env, self.root), "AABB")
        command: list[str] = tool.call_args.args[0]
        self.assertIn("-storepass:env", command)
        self.assertNotIn("fixture-secret", command)
        with patch.object(release, "run_tool", return_value=output.replace("CN=Release", "CN=Android Debug,O=Android")):
            with self.assertRaisesRegex(RuntimeError, "Android Debug"):
                release.signing_certificate(env, self.root)
            debug_env: dict[str, str] = {name.replace("_RELEASE_", "_DEBUG_"): value for name, value in env.items()}
            self.assertEqual(release.signing_certificate(debug_env, self.root, "debug"), "AABB")
        with patch.object(release, "run_tool", return_value=output.replace("PrivateKeyEntry", "trustedCertEntry")):
            with self.assertRaisesRegex(RuntimeError, "PrivateKeyEntry"):
                release.signing_certificate(env, self.root)

    def test_apk_identity_debug_mode_and_signer_are_verified(self) -> None:
        manifest: str = "package: name='org.example.panda' versionCode='2' versionName='1.0.1'\napplication-label:'Fixture game'"
        signature: str = "Signer #1 certificate DN: CN=Release\nSigner #1 certificate SHA-256 digest: aabb"
        cases: list[tuple[str, str, str | None]] = [
            (manifest, signature, None),
            (manifest + "\napplication-debuggable", signature, "debuggable"),
            (manifest.replace("versionCode='2'", "versionCode='1'"), signature, "package/version"),
            (manifest, signature.replace("aabb", "ccdd"), "configured release key"),
            (manifest, signature.replace("CN=Release", "CN=Android Debug,O=Android"), "Android Debug"),
        ]
        for badging, certificates, error in cases:
            with self.subTest(error=error), patch.object(release, "android_identity", return_value=("org.example.panda", 2, "1.0.1")), \
                    patch.object(release, "android_app_name", return_value="Fixture game"), \
                    patch.object(release, "run_tool", side_effect=[badging, certificates]), \
                    patch("sys.stdout", new_callable=io.StringIO):
                if error:
                    with self.assertRaisesRegex(RuntimeError, error):
                        release.verify_apk(self.apk, "AABB", Path("/sdk"))
                else:
                    release.verify_apk(self.apk, "AABB", Path("/sdk"))

    def test_debug_apk_keeps_the_existing_debug_certificate(self) -> None:
        manifest: str = "package: name='org.example.panda' versionCode='2' versionName='1.0.1'\napplication-label:'Fixture game'\napplication-debuggable"
        signature: str = "Signer #1 certificate DN: CN=Android Debug,O=Android\nSigner #1 certificate SHA-256 digest: aabb"
        with patch.object(release, "android_identity", return_value=("org.example.panda", 2, "1.0.1")), \
                patch.object(release, "android_app_name", return_value="Fixture game"), \
                patch.object(release, "run_tool", side_effect=[manifest, signature]), \
                patch("sys.stdout", new_callable=io.StringIO):
            release.verify_apk(self.apk, "AABB", Path("/sdk"), build_type="debug")
        with patch.object(release, "android_identity", return_value=("org.example.panda", 2, "1.0.1")), \
                patch.object(release, "android_app_name", return_value="Fixture game"), \
                patch.object(release, "run_tool", return_value=manifest.replace("\napplication-debuggable", "")):
            with self.assertRaisesRegex(RuntimeError, "Expected a debuggable APK"):
                release.verify_apk(self.apk, "AABB", Path("/sdk"), build_type="debug")

    def test_apk_installs_with_the_export_name_in_every_locale(self) -> None:
        app_name: str = "Учимся с лисой"
        (self.root / "export_presets.cfg").write_text(
            '[preset.0]\nname="Android"\n[preset.0.options]\nversion/code=2\nversion/name="1.0.1"\n'
            'package/unique_name="org.example.panda"\npackage/name=' + json.dumps(app_name, ensure_ascii=False) + '\n')
        manifest: str = "package: name='org.example.panda' versionCode='2' versionName='1.0.1'\n"
        labels: str = f"application-label:'{app_name}'\napplication-label-ru:'{app_name}'\napplication-label-en:'{app_name}'"
        signature: str = "Signer #1 certificate SHA-256 digest: aabb"
        cases: tuple[tuple[str, bool], ...] = (
            (labels, False),
            (labels.replace(f"application-label:'{app_name}'", "application-label:'Old name'"), True),
            (labels.replace(f"application-label-ru:'{app_name}'", "application-label-ru:'Old name'"), True),
            (labels.replace(f"application-label:'{app_name}'\n", ""), True),
        )
        for apk_labels, rejected in cases:
            with self.subTest(labels=apk_labels), \
                    patch.object(release, "run_tool", side_effect=[manifest + apk_labels, signature]) as tool, \
                    patch("sys.stdout", new_callable=io.StringIO):
                if rejected:
                    with self.assertRaisesRegex(RuntimeError, "display name"):
                        release.verify_apk(self.apk, "AABB", Path("/sdk"), self.root)
                    self.assertEqual(tool.call_count, 1)
                else:
                    release.verify_apk(self.apk, "AABB", Path("/sdk"), self.root)
        (self.root / "export_presets.cfg").write_text(
            (self.root / "export_presets.cfg").read_text().replace(json.dumps(app_name, ensure_ascii=False), '""'))
        (self.root / "project.godot").write_text(
            'config_version=5\n[application]\nconfig/name=' + json.dumps(app_name, ensure_ascii=False) + '\n')
        self.assertEqual(release.android_app_name(self.root), app_name)

    def test_android_tools_are_found_from_godot_settings_without_manual_paths(self) -> None:
        sdk: Path = self.directory / "Android SDK"
        for version in ("35.0.0", "36.0.0", "37.0.0"):
            tools: Path = sdk / "build-tools" / version
            tools.mkdir(parents=True)
            (tools / "aapt").touch()
            if version != "37.0.0":
                (tools / "apksigner").touch()
        settings: Path = self.directory / "editor_settings.tres"
        settings.write_text('[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
                            'export/android/java_sdk_path = "/fixture/Java SDK"\n'
                            'export/android/android_sdk_path = ' + json.dumps(str(sdk)) + '\n')
        with patch.dict(os.environ, {"GODOT_BIN": "/fixture/godot", "GODOT_EDITOR_SETTINGS_FILE": str(settings)}, clear=True), \
                patch.object(release, "run_tool", return_value="4.7.2.stable.official.fixture"):
            env, aapt = release.load_android_environment(self.root)
        self.assertEqual(env["JAVA_HOME"], "/fixture/Java SDK")
        self.assertEqual(env["ANDROID_HOME"], str(sdk))
        self.assertEqual(env["PATH"].split(os.pathsep)[0], "/fixture/Java SDK/bin")
        self.assertEqual(aapt, sdk / "build-tools/36.0.0/aapt")

    def test_project_env_selects_local_signing_key_and_ignores_shell_keys(self) -> None:
        sdk: Path = self.directory / "Android SDK"
        tools: Path = sdk / "build-tools/36.0.0"
        tools.mkdir(parents=True)
        (tools / "aapt").touch()
        (tools / "apksigner").touch()
        (self.root / ".env").write_text(
            f'# Local build settings\nANDROID_HOME="{sdk}"\nJAVA_HOME=/fixture/jdk\n'
            "ANDROID_RELEASE_KEY=project-bundle==\nANDROID_DEBUG_KEY=\nOPENAI_API_KEY=unrelated\n"
        )
        ambient: dict[str, str] = {"ANDROID_HOME": "/wrong/sdk", "ANDROID_RELEASE_KEY": "shell-bundle",
                                  "ANDROID_DEBUG_KEY": "shell-debug-bundle"}
        with patch.dict(os.environ, ambient, clear=True), \
                patch.object(release, "run_tool", return_value="4.7.2.stable.official.fixture"):
            env, aapt = release.load_android_environment(self.root)
            self.assertEqual(dict(os.environ), ambient)
        self.assertEqual(aapt, tools / "aapt")
        self.assertEqual(env["ANDROID_RELEASE_KEY"], "project-bundle==")
        self.assertNotIn("ANDROID_DEBUG_KEY", env)
        self.assertNotIn("OPENAI_API_KEY", env)

    def test_android_configuration_preserves_other_editor_settings(self) -> None:
        settings: Path = self.directory / "editor_settings.tres"
        settings.write_text('[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
                            'interface/editor/fixture = true\n'
                            'export/android/java_sdk_path = "/old/jdk"\n')
        env: dict[str, str] = {"GODOT_EDITOR_SETTINGS_FILE": str(settings), "JAVA_HOME": "/fixture/Java SDK",
                               "ANDROID_HOME": '/fixture/Android "SDK"'}
        release.configure_android(env)
        text: str = settings.read_text()
        self.assertIn("interface/editor/fixture = true\n", text)
        for name, value in (("java_sdk_path", env["JAVA_HOME"]), ("android_sdk_path", env["ANDROID_HOME"])):
            self.assertEqual(text.count("export/android/" + name), 1)
            self.assertIn("export/android/" + name + " = " + json.dumps(value) + "\n", text)
        release.configure_android(env)
        self.assertEqual(settings.read_text(), text)

    def build_fixture(self, *, diagnostic: bool = False, debug: bool = False, rejected_apk: bool = False) -> Path:
        (self.root / "export_presets.cfg").write_text(
            '[preset.0]\nname="Android"\n[preset.0.options]\nversion/code=2\nversion/name="1.2.3"\npackage/unique_name="org.example.panda"\n')
        settings: Path = self.directory / "editor_settings.tres"
        settings.write_text('[gd_resource type="EditorSettings" format=3]\n\n[resource]\ninterface/editor/fixture = true\n')
        godot: Path = self.directory / "godot"
        godot.write_text('''#!/usr/bin/env python3
import json, os, pathlib, sys
args = sys.argv[1:]
assert pathlib.Path.cwd() == pathlib.Path(args[args.index("--path") + 1]), "Build from the selected project"
with open(os.environ["FIXTURE_COMMANDS"], "a") as output:
    output.write(json.dumps(args) + "\\n")
if "--export-release" in args or "--export-debug" in args:
    flag = "--export-release" if "--export-release" in args else "--export-debug"
    mode = "RELEASE" if flag == "--export-release" else "DEBUG"
    assert pathlib.Path(os.environ["GODOT_ANDROID_KEYSTORE_" + mode + "_PATH"]).is_file()
    assert "ANDROID_RELEASE_KEY" not in os.environ and "ANDROID_DEBUG_KEY" not in os.environ
    pathlib.Path(args[args.index(flag) + 2]).write_bytes(b"fixture APK")
if os.environ.get("FIXTURE_DIAGNOSTIC") and "--import" in args:
    print("\\x1b[31mERROR: fixture zero-exit diagnostic\\x1b[0m")
''')
        godot.chmod(0o755)
        env: dict[str, str] = dict(os.environ, GODOT_BIN=str(godot), FIXTURE_COMMANDS=str(self.directory / "commands.jsonl"),
                                   GODOT_EDITOR_SETTINGS_FILE=str(settings),
                                   JAVA_HOME="/fixture/jdk", ANDROID_HOME="/fixture/sdk",
                                   ANDROID_RELEASE_KEY=release.encode_signing_key(b"release key", "release", "fixture-secret"),
                                   ANDROID_DEBUG_KEY=release.encode_signing_key(b"debug key", "debug", "fixture-secret"))
        if diagnostic:
            env["FIXTURE_DIAGNOSTIC"] = "1"

        def stage_shell(root: Path, target: Path, *, android_version: str) -> None:
            _, code, version = release.android_identity(root)
            self.assertEqual(android_version, f"{version} ({code})")
            target.mkdir()
            (target / "project.godot").write_text('[gui]\ntheme/custom="res://ui_theme.tres"\n')

        with patch.object(release, "load_android_environment", return_value=(env, Path("/fixture/sdk/build-tools/36/aapt"))), \
                patch.object(release, "signing_certificate", return_value="AABB"), \
                patch.object(release, "prepare_shell", side_effect=stage_shell) as stage, \
                patch.object(release, "verify_apk", side_effect=RuntimeError("Rejected APK") if rejected_apk else None) as verify, \
                patch("sys.stdout", new_callable=io.StringIO):
            output: Path = release.build("debug" if debug else "release", self.root)
        self.export_environment: dict[str, str] = verify.call_args.args[4]
        self.assertEqual(stage.call_count, 0 if debug else 1)
        self.assertEqual(verify.call_args.args[5], "debug" if debug else "release")
        self.assertIn("interface/editor/fixture = true", settings.read_text())
        self.assertNotIn("fixture-secret", settings.read_text())
        return output

    def test_builder_imports_and_exports_without_a_test_runner_or_helper_scripts(self) -> None:
        self.assertEqual(self.build_fixture(), self.apk)
        commands: list[list[str]] = [json.loads(line) for line in (self.directory / "commands.jsonl").read_text().splitlines()]
        self.assertTrue(any("--export-release" in command for command in commands))
        self.assertFalse(any("--export-debug" in command for command in commands))
        self.assertEqual(len(commands), 2)
        for command in commands:
            self.assertIn("--test-profile", command[command.index("--") + 1:])
            self.assertNotIn("--script", command)
            self.assertNotIn("--main-pack", command)
        self.assertIn("Panda-1.2.3.apk", self.apk.with_suffix(".apk.sha256").read_text())

    def test_default_release_output_is_a_versioned_filename(self) -> None:
        output: Path = self.build_fixture()
        apk: Path = self.root / "releases/android/Panda-1.2.3.apk"
        self.assertEqual(output, apk)
        self.assertEqual(apk.read_bytes(), b"fixture APK")
        self.assertIn("Panda-1.2.3.apk", apk.with_suffix(".apk.sha256").read_text())

    def test_build_removes_its_temporary_signing_key(self) -> None:
        self.build_fixture()
        self.assertFalse(Path(self.export_environment["GODOT_ANDROID_KEYSTORE_RELEASE_PATH"]).exists())

    def test_repeated_builds_keep_only_latest_logs_without_temporary_apks(self) -> None:
        for _ in range(2):
            self.build_fixture()
            review: Path = self.root / "temp/ui-review"
            self.assertEqual({path.name for path in review.iterdir()}, {"android-release"})
            self.assertEqual({path.name for path in (review / "android-release").iterdir()},
                             {"import.log", "export.log"})
            self.assertEqual(self.apk.read_bytes(), b"fixture APK")

    def test_debug_export_is_an_explicit_option_of_the_same_builder(self) -> None:
        self.assertEqual(self.build_fixture(debug=True), self.root / "releases/android/Panda.apk")
        self.assertEqual((self.root / "releases/android/Panda.apk").read_bytes(), b"fixture APK")
        commands: list[list[str]] = [json.loads(line) for line in (self.directory / "commands.jsonl").read_text().splitlines()]
        self.assertTrue(any("--export-debug" in command for command in commands))
        self.assertFalse(any("--export-release" in command for command in commands))

    def test_builder_rejects_manual_paths_and_conflicting_modes(self) -> None:
        for arguments in (["--output", "ready.apk"], ["--release", "--debug"], ["--unknown"]):
            with self.subTest(arguments=arguments), patch("sys.stderr", new_callable=io.StringIO), self.assertRaises(SystemExit):
                release.parse_arguments(arguments)
        self.assertEqual(release.parse_arguments([]).build_type, "release")
        self.assertEqual(release.parse_arguments(["--release"]).build_type, "release")
        self.assertEqual(release.parse_arguments(["--debug"]).build_type, "debug")

    def test_zero_exit_engine_error_preserves_the_previous_apk(self) -> None:
        self.apk.write_bytes(b"previous good release")
        with self.assertRaisesRegex(RuntimeError, "Godot build failed"):
            self.build_fixture(diagnostic=True)
        self.assertEqual(self.apk.read_bytes(), b"previous good release")
        self.assertFalse(self.apk.with_suffix(".apk.sha256").exists())
        logs: Path = self.root / "temp/ui-review/android-release"
        self.assertEqual({path.name for path in logs.iterdir()}, {"import.log"})
        self.assertIn("fixture zero-exit diagnostic", (logs / "import.log").read_text())

    def test_rejected_apk_preserves_the_previous_release(self) -> None:
        self.apk.write_bytes(b"previous good release")
        with self.assertRaisesRegex(RuntimeError, "Rejected APK"):
            self.build_fixture(rejected_apk=True)
        self.assertEqual(self.apk.read_bytes(), b"previous good release")
        self.assertFalse(self.apk.with_suffix(".apk.sha256").exists())
        self.assertEqual({path.name for path in (self.root / "temp/ui-review/android-release").iterdir()},
                         {"import.log", "export.log"})


if __name__ == "__main__":
    unittest.main()
