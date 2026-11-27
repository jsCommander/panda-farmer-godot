"""Release build/signing contracts, using isolated fixtures and no real player data."""

from __future__ import annotations

import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from scripts.build import verify_android_release as release


class AndroidReleaseTest(unittest.TestCase):
    def setUp(self) -> None:
        directory: Path = ROOT / "temp/ui-review/release-tests"
        directory.mkdir(parents=True, exist_ok=True)
        self.temporary = tempfile.TemporaryDirectory(dir=directory)
        self.directory: Path = Path(self.temporary.name)
        self.root: Path = self.directory / "project with spaces"
        self.root.mkdir()
        self.apk: Path = self.directory / "ready.apk"
        self.apk.write_bytes(b"fixture APK")

    def tearDown(self) -> None:
        self.temporary.cleanup()

    def test_missing_release_credentials_never_use_debug_credentials(self) -> None:
        env: dict[str, str] = {"ANDROID_DEBUG_KEY": "fixture-debug-key"}
        with self.assertRaisesRegex(RuntimeError, "ANDROID_RELEASE_KEY"), \
                patch.object(release, "run_tool") as tool:
            release.release_certificate(env, self.root)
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
        manifest: str = "package: name='org.example.panda' versionCode='2' versionName='1.0.1'"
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
                    patch.object(release, "run_tool", side_effect=[badging, certificates]), \
                    patch("sys.stdout", new_callable=io.StringIO):
                if error:
                    with self.assertRaisesRegex(RuntimeError, error):
                        release.verify_apk(self.apk, "AABB", Path("/sdk"))
                else:
                    release.verify_apk(self.apk, "AABB", Path("/sdk"))

    def test_debug_apk_keeps_the_existing_debug_certificate(self) -> None:
        manifest: str = "package: name='org.example.panda' versionCode='2' versionName='1.0.1'\napplication-debuggable"
        signature: str = "Signer #1 certificate DN: CN=Android Debug,O=Android\nSigner #1 certificate SHA-256 digest: aabb"
        with patch.object(release, "android_identity", return_value=("org.example.panda", 2, "1.0.1")), \
                patch.object(release, "run_tool", side_effect=[manifest, signature]), \
                patch("sys.stdout", new_callable=io.StringIO):
            release.verify_apk(self.apk, "AABB", Path("/sdk"), build_type="debug")
        with patch.object(release, "android_identity", return_value=("org.example.panda", 2, "1.0.1")), \
                patch.object(release, "run_tool", return_value=manifest.replace("\napplication-debuggable", "")):
            with self.assertRaisesRegex(RuntimeError, "Expected a debuggable APK"):
                release.verify_apk(self.apk, "AABB", Path("/sdk"), build_type="debug")

    def build_fixture(self, *, diagnostic: bool = False, default_output: bool = False,
                      debug: bool = False) -> subprocess.CompletedProcess[str]:
        shutil.copy2(ROOT / "build_android.sh", self.root / "build_android.sh")
        helper: Path = self.root / "scripts/build/verify_android_release.py"
        helper.parent.mkdir(parents=True)
        helper.write_text('''import os, subprocess, sys
from pathlib import Path
root = Path(__file__).resolve().parents[2]
if "--build-output" in sys.argv:
    mode = sys.argv[sys.argv.index("--build-type") + 1]
    env = dict(os.environ, _PANDA_ANDROID_SIGNING_READY=mode)
    raise SystemExit(subprocess.run(["bash", str(root / "build_android.sh"), "--" + mode, "--output", sys.argv[-1]], env=env).returncode)
print(root / "releases/android/Panda-1.2.3.apk" if "--output-path" in sys.argv else "Fixture release verification passed")
''')
        godot: Path = self.directory / "godot"
        godot.write_text('''#!/usr/bin/env python3
import json, os, pathlib, sys
args = sys.argv[1:]
with open(os.environ["FIXTURE_COMMANDS"], "a") as output:
    output.write(json.dumps(args) + "\\n")
if "--export-release" in args or "--export-debug" in args:
    flag = "--export-release" if "--export-release" in args else "--export-debug"
    pathlib.Path(args[args.index(flag) + 2]).write_bytes(b"fixture APK")
if os.environ.get("FIXTURE_DIAGNOSTIC") and "--import" in args:
    print("\\x1b[31mERROR: fixture zero-exit diagnostic\\x1b[0m")
''')
        godot.chmod(0o755)
        env: dict[str, str] = dict(os.environ, GODOT_BIN=str(godot), FIXTURE_COMMANDS=str(self.directory / "commands.jsonl"))
        if diagnostic:
            env["FIXTURE_DIAGNOSTIC"] = "1"
        command: list[str] = ["bash", str(self.root / "build_android.sh")]
        if debug:
            command.append("--debug")
        if not default_output:
            command.extend(["--output", str(self.apk)])
        return subprocess.run(command,
                              cwd=self.directory, env=env, capture_output=True, text=True, timeout=30)

    def test_common_builder_exports_release_and_checks_the_pack_safely(self) -> None:
        result = self.build_fixture()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        commands: list[list[str]] = [json.loads(line) for line in (self.directory / "commands.jsonl").read_text().splitlines()]
        self.assertTrue(any("--export-release" in command for command in commands))
        self.assertFalse(any("--export-debug" in command for command in commands))
        for command in commands:
            self.assertIn("--test-profile", command[command.index("--") + 1:])
            if "--main-pack" in command:
                scene = command[command.index("--main-pack") + 2]
                self.assertTrue(scene.startswith("res://tests/game/"), scene)
                self.assertTrue((ROOT / scene.removeprefix("res://")).is_file(), scene)
        self.assertEqual(sum("--main-pack" in command for command in commands), 3)
        self.assertIn("ready.apk", self.apk.with_suffix(".apk.sha256").read_text())

    def test_default_release_output_is_a_versioned_filename(self) -> None:
        result = self.build_fixture(default_output=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        apk: Path = self.root / "releases/android/Panda-1.2.3.apk"
        self.assertEqual(apk.read_bytes(), b"fixture APK")
        self.assertIn("Panda-1.2.3.apk", apk.with_suffix(".apk.sha256").read_text())
        self.assertIn(str(apk), result.stdout)

    def test_debug_export_is_an_explicit_option_of_the_same_builder(self) -> None:
        result = self.build_fixture(default_output=True, debug=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual((self.root / "releases/android/Panda.apk").read_bytes(), b"fixture APK")
        commands: list[list[str]] = [json.loads(line) for line in (self.directory / "commands.jsonl").read_text().splitlines()]
        self.assertTrue(any("--export-debug" in command for command in commands))
        self.assertFalse(any("--export-release" in command for command in commands))

    def test_zero_exit_engine_error_preserves_the_previous_apk(self) -> None:
        self.apk.write_bytes(b"previous good release")
        result = self.build_fixture(diagnostic=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.apk.read_bytes(), b"previous good release")
        self.assertFalse(self.apk.with_suffix(".apk.sha256").exists())


if __name__ == "__main__":
    unittest.main()
