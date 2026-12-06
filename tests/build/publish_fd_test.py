"""Publisher/version tests. GitHub writes and real game saves are never used."""

from __future__ import annotations

import base64
import configparser
import hashlib
import io
import importlib.util
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from contextlib import ExitStack, nullcontext
from pathlib import Path
from unittest.mock import Mock, patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
import build_android as android

SPEC = importlib.util.spec_from_file_location("publish_fd", ROOT / "publish_fd.py")
publisher = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(publisher)
PRESET = '''[preset.0]
name="Web"
[preset.0.options]
version/code=100
version/name="web"
[preset.1]
name="Android"
[preset.1.options]
version/code=7
version/name="0.3.10"
package/unique_name="io.github.jscommander.panda"
[preset.2]
name="Other"
[preset.2.options]
version/code=55
'''


class PublisherTest(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory(prefix="panda-publisher-")
        self.directory = Path(self.temp.name)
        self.project = self.directory / "project"
        shutil.copytree(ROOT / "fdroid", self.project / "fdroid")
        (self.project / "export_presets.cfg").write_text(PRESET)

    def tearDown(self) -> None:
        self.temp.cleanup()

    def test_semver(self) -> None:
        self.assertEqual(publisher.next_version("0.3.10"), "0.3.11")
        self.assertEqual(publisher.next_version("1.0.6"), "1.0.7")
        self.assertEqual(publisher.next_version("0.3.9"), "0.3.10")
        for invalid in ("dev-7", "1.0", "v1.2.3"):
            with self.assertRaises(ValueError):
                publisher.next_version(invalid)

    def test_only_android_version_changes_and_code_stays_monotonic(self) -> None:
        path = self.project / "export_presets.cfg"
        self.assertEqual(publisher.bump_android_preset(path, 42), (43, "0.3.11"))
        self.assertEqual(path.read_text(), PRESET.replace('version/code=7\nversion/name="0.3.10"', 'version/code=43\nversion/name="0.3.11"'))
        self.assertEqual(publisher.bump_android_preset(path, 1), (44, "0.3.12"))

    def test_default_patch_keeps_code_above_previously_published_version(self) -> None:
        package = "io.github.jscommander.panda"
        previous = {"packages": {package: [{"versionCode": 8, "versionName": "1.1.0"}]}}
        with patch("sys.stdout", new_callable=io.StringIO):
            version = publisher.reserve_android_version(self.project, package, previous)
        self.assertEqual(version, publisher.AndroidVersion(9, "0.3.11"))
        self.assertIn("version/code=9", (self.project / "export_presets.cfg").read_text())

    def test_public_description_and_name(self) -> None:
        config = publisher.read_json(ROOT / "fdroid/publish.json")
        metadata = publisher.read_json(ROOT / "fdroid/metadata.json")
        self.assertEqual(config["repo_name"], "jscommander Android")
        self.assertEqual(config["repo_description"], "Android apps by jscommander")
        self.assertEqual(config["application_id"], "io.github.jscommander.panda")
        self.assertIn(f'package/unique_name="{config["application_id"]}"', (ROOT / "export_presets.cfg").read_text())
        project: configparser.ConfigParser = configparser.ConfigParser(interpolation=None)
        project.read_string("[godot]\n" + (ROOT / "project.godot").read_text(encoding="utf-8"))
        app_name: str = json.loads(project["application"]["config/name"])
        self.assertEqual(metadata["Name"], app_name)
        self.assertEqual(android.android_app_name(ROOT), app_name)
        self.assertNotIn("отладоч", metadata["Description"].lower())
        self.assertTrue((ROOT / "fdroid/.gdignore").exists())
        self.assertTrue((ROOT / "fdroid/icon.png").read_bytes().startswith(b"\x89PNG\r\n\x1a\n"))

    def test_all_apps_use_the_repository_owners_namespace(self) -> None:
        path = self.project / "fdroid/publish.json"
        config = publisher.read_json(path)
        config["application_id"] = "com.example.panda"
        publisher.write_json(path, config)
        with self.assertRaisesRegex(ValueError, "shared io.github.jscommander"):
            publisher.load_publication_settings(self.project)

    def test_config_uses_environment_references_without_writing_credentials(self) -> None:
        work = self.directory / "work"
        work.mkdir()
        config = {"url": "https://example.org/repo", "repo_name": "Games", "repo_description": "Games"}
        with patch.dict(os.environ, FDROID_KEYSTORE_PASSWORD="fixture-secret", FDROID_KEY_PASSWORD="fixture-private"):
            publisher.write_fdroid_configuration(work, config, "/new/sdk")
        generated = publisher.read_json(work / "config.yml")
        self.assertEqual(generated["sdk_path"], "/new/sdk")
        for field, variable in (("keystore", "FDROID_KEYSTORE"), ("repo_keyalias", "FDROID_KEY_ALIAS"),
                                ("keystorepass", "FDROID_KEYSTORE_PASSWORD"), ("keypass", "FDROID_KEY_PASSWORD")):
            self.assertEqual(generated[field], {"env": variable})
        self.assertNotIn("fixture-secret", (work / "config.yml").read_text())
        self.assertNotIn("fixture-private", (work / "config.yml").read_text())
        self.assertEqual((work / "config.yml").stat().st_mode & 0o777, 0o600)

    def test_help_only_offers_release_and_debug(self) -> None:
        self.assertEqual(publisher.ROOT, ROOT)
        self.assertFalse((ROOT / "publish_fd.sh").exists())
        self.assertFalse((ROOT / "scripts/build/publish_fd.py").exists())
        result = subprocess.run([str(ROOT / "publish_fd.py"), "--help"], cwd=self.directory, text=True, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        for flag in ("--release", "--debug"):
            self.assertIn(flag, result.stdout)
        for flag in ("--minor", "--major", "--patch", "--check", "--local-only", "--apk"):
            self.assertNotIn(flag, result.stdout)
        self.assertIn("Default: release", result.stdout)

    def test_cli_defaults_to_release_and_accepts_debug(self) -> None:
        for flags, expected in (([], "release"), (["--release"], "release"), (["--debug"], "debug")):
            self.assertEqual(publisher.parse_arguments(flags).build_type, expected)

    def test_conflicting_modes_and_manual_release_arguments_are_rejected(self) -> None:
        for flags in (["--release", "--debug"], ["--apk", "ready.apk"], ["--local-only"],
                      ["--check"], ["--patch"], ["--minor"], ["--major"]):
            with self.subTest(flags=flags), patch("sys.stderr", new_callable=io.StringIO), self.assertRaises(SystemExit):
                publisher.parse_arguments(flags)

    def exercise_pipeline(self, *, failed_build: bool = False, failed_upload: bool = False) -> list:
        env = dict(os.environ, ANDROID_HOME="/fixture/sdk")
        commands = []

        def command(argv: list[str], cwd: Path, env: dict | None = None) -> str:
            commands.append((argv, cwd))
            self.assertNotEqual(argv[:2], ["fdroid", "init"])
            if argv[:2] == ["git", "push"]:
                self.assertNotEqual(cwd, self.project)
                self.assertTrue((cwd / "fdroid/repo/fixture.apk").is_file())
                for pattern in ("*.keystore", "config.yml", "*.p12"):
                    self.assertFalse(list(cwd.rglob(pattern)))
                if failed_upload:
                    raise RuntimeError("fixture push failure")
            return ""

        def process(argv: list[str], **kwargs: object) -> subprocess.CompletedProcess:
            commands.append((argv, kwargs.get("cwd")))
            if argv[0] == sys.executable:
                self.assertEqual(argv, [sys.executable, str(self.project / "build_android.py")])
                apk = publisher.release_apk_path(self.project)
                apk.parent.mkdir(parents=True)
                apk.write_bytes(b"fixture APK")
                kwargs["stdout"].write("Fixture build failed\n" if failed_build else "Build checks passed\n")
                return subprocess.CompletedProcess(argv, 1 if failed_build else 0)
            return subprocess.CompletedProcess(argv, 1, stdout="", stderr="HTTP 404")

        def catalog(work: Path, config: dict, *unused: object) -> dict:
            self.assertFalse(failed_build, "A failed build must stop before catalog generation")
            (work / "repo").mkdir(exist_ok=True)
            (work / "repo/fixture.apk").write_bytes(b"fixture APK")
            publisher.write_json(work / "metadata/fixture.yml", {"Name": "Fixture"})
            return {"repo": {"pubkey": "00"}, "packages": {}}

        with patch.object(publisher, "load_android_environment", return_value=(env, Path("/fixture/aapt"))), \
                patch.object(publisher, "load_catalog_certificate", return_value="ABC123"), \
                patch.object(publisher, "check_required_tools"), \
                patch.object(publisher, "run_command", side_effect=command), \
                patch.object(publisher.subprocess, "run", side_effect=process), \
                patch.object(publisher, "read_catalog_fingerprint", return_value="ABC123"), \
                patch.object(publisher, "update_fdroid_catalog", side_effect=catalog), \
                patch("sys.stdout", new_callable=io.StringIO):
            self.assertEqual(publisher.main([], self.project), 0)
        return commands

    def test_only_public_catalog_is_pushed_not_private_project(self) -> None:
        commands = self.exercise_pipeline()
        creates = [args for args, _ in commands if args[:3] == ["gh", "repo", "create"]]
        self.assertEqual(creates[0][3], "jsCommander/fdroid-repo")
        self.assertIn("--public", creates[0])
        self.assertNotIn("--source", creates[0])
        pushes = [(args, cwd) for args, cwd in commands if args[:2] == ["git", "push"]]
        self.assertEqual(pushes[0][0], ["git", "push", "origin", "HEAD:main"])
        self.assertNotEqual(pushes[0][1], self.project)
        self.assertFalse(pushes[0][1].exists(), "The published checkout must not remain on disk")
        self.assertFalse(list((self.project / "temp/fdroid").glob("publish-*")))

    def test_debug_only_builds_locally_without_changing_version_or_reading_publication_settings(self) -> None:
        with patch.object(publisher.subprocess, "run", return_value=subprocess.CompletedProcess([], 0)) as build, \
                patch.object(publisher, "load_publication_settings") as settings:
            self.assertEqual(publisher.main(["--debug"], self.project), 0)
        build.assert_called_once_with([sys.executable, str(self.project / "build_android.py"), "--debug"], cwd=self.project)
        settings.assert_not_called()
        self.assertEqual((self.project / "export_presets.cfg").read_text(), PRESET)

    def test_debug_build_failure_is_reported(self) -> None:
        with patch.object(publisher.subprocess, "run", return_value=subprocess.CompletedProcess([], 9)):
            self.assertEqual(publisher.main(["--debug"], self.project), 9)

    def test_release_builds_once_without_rechecking_the_apk(self) -> None:
        commands = self.exercise_pipeline()
        self.assertEqual(sum(args == [sys.executable, str(self.project / "build_android.py")] for args, _ in commands), 1)
        self.assertFalse(any(Path(args[0]).name in ("aapt", "apksigner", "keytool") for args, _ in commands))

    def test_failed_build_stops_before_catalog_update_or_upload(self) -> None:
        with self.assertRaisesRegex(RuntimeError, "failed; no upload"), \
                patch.object(publisher, "commit_and_push_catalog") as upload:
            self.exercise_pipeline(failed_build=True)
        upload.assert_not_called()
        self.assertIn('version/name="0.3.11"', (self.project / "export_presets.cfg").read_text())
        self.assertFalse(list((self.project / "temp/fdroid").glob("publish-*")))
        logs = self.project / "temp/ui-review/fdroid-publication"
        self.assertIn("Fixture build failed", (logs / "build.log").read_text())

    def test_failed_push_removes_the_checkout_but_keeps_the_release_apk(self) -> None:
        with self.assertRaisesRegex(RuntimeError, "fixture push failure"):
            self.exercise_pipeline(failed_upload=True)
        self.assertFalse(list((self.project / "temp/fdroid").glob("publish-*")))
        self.assertEqual(publisher.release_apk_path(self.project).read_bytes(), b"fixture APK")

    def test_failed_catalog_reports_a_log_that_survives_workspace_cleanup(self) -> None:
        apk = self.directory / "fixture.apk"
        apk.write_bytes(b"fixture APK")

        def fail(argv: list[str], cwd: Path, env: dict, log: Path) -> None:
            log.write_text("fixture index failure")
            raise RuntimeError(f"fdroid update failed; see {log}")

        with self.assertRaisesRegex(RuntimeError, "fdroid update failed") as error:
            with publisher.create_publication_workspace(self.project) as workspace:
                log = workspace.output / "fdroid.log"
                with patch.object(publisher, "run_command_to_log", side_effect=fail):
                    publisher.update_fdroid_catalog(workspace.work, publisher.load_publication_settings(self.project),
                                                   {}, apk, publisher.AndroidVersion(8, "0.3.11"),
                                                   {"ANDROID_HOME": "/fixture/sdk"}, log)
        self.assertIn(str(log), str(error.exception))
        self.assertEqual(log.read_text(), "fixture index failure")
        self.assertFalse(workspace.work.exists())

    def test_missing_signing_environment_never_generates_keys(self) -> None:
        with patch.object(publisher, "run_command") as command:
            with self.assertRaisesRegex(RuntimeError, "Missing environment variables: FDROID_KEYSTORE"):
                publisher.load_catalog_certificate({}, self.project)
            command.assert_not_called()

    def fixture_signing_environment(self) -> dict[str, str]:
        catalog = self.directory / "arbitrary catalog key.p12"
        catalog.write_bytes(b"catalog fixture")
        return {"FDROID_KEYSTORE": str(catalog), "FDROID_KEY_ALIAS": "catalog",
                "FDROID_KEYSTORE_PASSWORD": "fixture-secret",
                "JAVA_HOME": "/fixture/java"}

    def test_key_paths_are_arbitrary_and_existing_files_are_unchanged(self) -> None:
        env = self.fixture_signing_environment()
        before = {name: Path(env[name]).read_bytes() for name in ("FDROID_KEYSTORE",)}
        with patch.object(publisher, "run_command", return_value="SHA256: AA:BB") as command:
            self.assertEqual(publisher.load_catalog_certificate(env, self.project), "AABB")
        self.assertEqual(command.call_count, 1)
        self.assertEqual(env["FDROID_KEY_PASSWORD"], "fixture-secret")
        for name, original in before.items():
            self.assertEqual(Path(env[name]).read_bytes(), original)
        self.assertFalse(list(self.project.rglob("*.keystore")))

    def test_missing_key_file_is_never_replaced(self) -> None:
        env = self.fixture_signing_environment()
        path = self.directory / "does-not-exist.p12"
        env["FDROID_KEYSTORE"] = str(path)
        with patch.object(publisher, "run_command") as command:
            with self.assertRaisesRegex(RuntimeError, "FDROID_KEYSTORE does not point"):
                publisher.load_catalog_certificate(env, self.project)
            command.assert_not_called()
        self.assertFalse(path.exists())

    def test_keytool_passwords_are_passed_only_by_environment(self) -> None:
        env = self.fixture_signing_environment()
        with patch.object(publisher, "run_command", return_value="SHA256: AA:BB") as command:
            self.assertEqual(publisher.load_catalog_certificate(env, self.project), "AABB")
        args = command.call_args.args[0]
        self.assertIn("-storepass:env", args)
        self.assertIn("FDROID_KEYSTORE_PASSWORD", args)
        self.assertNotIn("fixture-secret", args)

    def test_catalog_trust_anchor_is_checked_before_building(self) -> None:
        with self.assertRaisesRegex(RuntimeError, "Catalog signing key changed"):
            publisher.verify_catalog_signing_key("OTHER", "CATALOG")
        publisher.verify_catalog_signing_key("CATALOG", "CATALOG")
        publisher.verify_catalog_signing_key("CATALOG", None)

    def test_catalog_continuity_rejects_changed_key_or_other_app(self) -> None:
        previous = {"packages": {"org.example.other": [{"versionCode": 1, "hash": "original"}]}}
        changed = {"packages": {"org.example.other": [{"versionCode": 1, "hash": "changed"}]}}
        with self.assertRaisesRegex(RuntimeError, "signing key changed"):
            publisher.verify_catalog_continuity(previous, previous, "original", "changed", "org.example.panda")
        for current in (changed, {"packages": {}}):
            with self.assertRaisesRegex(RuntimeError, "Another app's versions changed"):
                publisher.verify_catalog_continuity(previous, current, "same", "same", "org.example.panda")
        publisher.verify_catalog_continuity(previous, previous, "same", "same", "org.example.panda")

    def test_unexpected_checkout_files_are_not_removed(self) -> None:
        site = self.directory / "public"
        site.mkdir()
        source = site / "project.godot"
        source.write_text("fixture user work")
        with self.assertRaisesRegex(RuntimeError, "unexpected files"):
            publisher.verify_catalog_checkout(site)
        self.assertEqual(source.read_text(), "fixture user work")

    def test_workspace_removes_payloads_but_retains_latest_logs_on_exit(self) -> None:
        unrelated = self.project / "temp/fdroid/unrelated.txt"
        unrelated.parent.mkdir(parents=True)
        unrelated.write_text("user file")
        for error in (None, RuntimeError, KeyboardInterrupt):
            with self.subTest(error=error):
                def publication() -> None:
                    with publisher.create_publication_workspace(self.project) as workspace:
                        self.assertFalse((workspace.output / "fdroid.log").exists())
                        self.assertFalse((workspace.output / "build.log").exists())
                        workspace.public.mkdir()
                        (workspace.public / "fixture.apk").write_bytes(b"public APK")
                        (workspace.work / "fixture.apk").write_bytes(b"working APK")
                        (workspace.output / "fdroid.log").write_text("latest catalog log")
                        (workspace.output / "build.log").write_text("latest build log")
                        if error:
                            raise error("fixture interruption")
                if error:
                    with self.assertRaises(error):
                        publication()
                else:
                    publication()
                self.assertFalse(list(unrelated.parent.glob("publish-*")))
                self.assertEqual(unrelated.read_text(), "user file")
                logs = self.project / "temp/ui-review/fdroid-publication"
                self.assertEqual({path.name for path in logs.iterdir()}, {"build.log", "fdroid.log"})
                self.assertEqual((logs / "fdroid.log").read_text(), "latest catalog log")
                self.assertTrue((self.project / "temp/.gdignore").is_file())

    def test_catalog_is_fresh_and_its_git_objects_do_not_accumulate(self) -> None:
        origin = self.directory / "catalog-origin"
        origin.mkdir()
        publisher.run_command(["git", "init", "-b", "main"], origin)
        apk = origin / "fdroid/repo/fixture_1.apk"
        apk.parent.mkdir(parents=True)
        apk.write_bytes(os.urandom(256 * 1024))
        index = origin / "fdroid/repo/index-v1.json"
        index.write_text('{"revision": 1}')

        def commit() -> None:
            publisher.run_command(["git", "add", "."], origin)
            publisher.run_command(["git", "-c", "user.name=Fixture", "-c", "user.email=fixture@example.org",
                                   "-c", "commit.gpgsign=false", "commit", "-m", "Fixture catalog"], origin)

        commit()
        config = publisher.load_publication_settings(self.project)
        real_command = publisher.run_command
        commands = []

        def local_transport(argv: list[str], cwd: Path, env: dict | None = None) -> str:
            commands.append(argv)
            if argv[:2] == ["git", "ls-remote"]:
                argv = [*argv[:2], origin.as_uri(), *argv[3:]]
            elif argv[:2] == ["git", "clone"]:
                argv = [*argv[:-2], origin.as_uri(), argv[-1]]
            return real_command(argv, cwd, env)

        with patch.object(publisher, "run_command", side_effect=local_transport), \
                patch("sys.stdout", new_callable=io.StringIO):
            with publisher.create_publication_workspace(self.project) as workspace:
                first = workspace.public
                publisher.prepare_public_checkout(first, self.project, config, {"default_branch": "main"})
                self.assertEqual(real_command(["git", "rev-parse", "--is-shallow-repository"], first).strip(), "true")
                (first / "fdroid/repo/index-v1.json").write_text("unfinished local publication")
            self.assertFalse(first.exists())
            index.write_text('{"revision": 2}')
            commit()
            with publisher.create_publication_workspace(self.project) as workspace:
                second = workspace.public
                publisher.prepare_public_checkout(second, self.project, config, {"default_branch": "main"})
                self.assertEqual((second / "fdroid/repo/index-v1.json").read_text(), '{"revision": 2}')
                self.assertEqual((second / "fdroid/repo/fixture_1.apk").read_bytes(), apk.read_bytes())
                self.assertEqual(real_command(["git", "rev-list", "--count", "HEAD"], second).strip(), "1")
                self.assertNotEqual(first, second)
            self.assertFalse(second.exists())
        self.assertEqual(sum(args[:2] == ["git", "clone"] for args in commands), 2)
        self.assertEqual(list((self.project / "temp/fdroid").iterdir()), [])

    def test_latest_only_prunes_this_apps_apks_without_touching_another_app(self) -> None:
        repo = self.directory / "repo"
        repo.mkdir()
        package = "io.github.jscommander.panda"
        for code in [16, 17, 18]:
            (repo / f"{package}_{code}.apk").write_bytes(str(code).encode())
        other = repo / "org.example.other_1.apk"
        other.write_bytes(b"another application")
        config = publisher.load_publication_settings(self.project)
        self.assertEqual(config["keep_versions"], 1)
        publisher.prune_old_app_versions(repo, package, config["keep_versions"])
        self.assertEqual(sorted(p.name for p in repo.glob("*.apk")),
                         [f"{package}_18.apk", "org.example.other_1.apk"])
        self.assertEqual(other.read_bytes(), b"another application")

    def test_github_permission_errors_never_trigger_creation(self) -> None:
        failure = subprocess.CompletedProcess([], 1, stdout="", stderr="HTTP 403")
        with patch.object(publisher.subprocess, "run", return_value=failure):
            with self.assertRaisesRegex(RuntimeError, "HTTP 403"):
                publisher.read_github_resource(self.project, "repos/fixture/catalog")

    def test_public_landing_pages_include_catalog_description(self) -> None:
        site = self.directory / "public"
        site.mkdir()
        config = publisher.load_publication_settings(self.project)
        publisher.write_catalog_landing_pages(site, config, "ABC123")
        for name in ("README.md", "index.html"):
            self.assertIn("Android apps by jscommander", (site / name).read_text())
        config["repo_name"] = "Updated catalog name"
        publisher.write_catalog_landing_pages(site, config, "ABC123")
        for name in ("README.md", "index.html"):
            self.assertIn("Updated catalog name", (site / name).read_text())
        (site / "README.md").write_text("User-authored catalog introduction")
        publisher.write_catalog_landing_pages(site, config, "ABC123")
        self.assertEqual((site / "README.md").read_text(), "User-authored catalog introduction")

    def test_icons_use_standard_fdroid_metadata_without_changing_other_apps(self) -> None:
        work = self.directory / "work"
        other = work / "metadata/org.example.other/en-US/images/icon.png"
        other.parent.mkdir(parents=True)
        other.write_bytes(b"other app fixture icon")
        source = ROOT / "fdroid/icon.png"
        publisher.copy_catalog_icons(source, work, "io.github.jscommander.panda")
        self.assertEqual((work / "metadata/io.github.jscommander.panda/en-US/images/icon.png").read_bytes(), source.read_bytes())
        self.assertEqual((work / "repo-icon.png").read_bytes(), source.read_bytes())
        self.assertEqual(other.read_bytes(), b"other app fixture icon")

    def test_copied_catalog_regenerates_indexed_icon_aliases_without_deleting_sources(self) -> None:
        site, work = self.directory / "public", self.directory / "work"
        packages = {}
        for package in ("io.github.jscommander.panda", "org.example.other"):
            content = package.encode()
            name = "icon_" + base64.urlsafe_b64encode(hashlib.sha256(content).digest()).decode() + ".png"
            directory = site / "fdroid/repo" / package / "en-US"
            directory.mkdir(parents=True)
            (directory / "icon.png").write_bytes(content)
            (directory / name).write_bytes(content)  # A clone has separate files, not hardlinks.
            (directory / "icon_user.png").write_bytes(b"authored graphic")
            packages[package] = {"metadata": {"icon": {"en-US": {"name": f"/{package}/en-US/{name}"}}}}
        publisher.write_json(site / "fdroid/repo/index-v2.json", {"packages": packages})
        publisher.copy_existing_catalog(site, work)
        for package, app in packages.items():
            relative = app["metadata"]["icon"]["en-US"]["name"].lstrip("/")
            self.assertFalse((work / "repo" / relative).exists(), "fdroid update must recreate the copied alias")
            self.assertTrue((site / "fdroid/repo" / relative).is_file(), "The original catalog is never changed")
            directory = work / "repo" / package / "en-US"
            self.assertEqual((directory / "icon.png").read_bytes(), package.encode())
            self.assertEqual((directory / "icon_user.png").read_bytes(), b"authored graphic")

    def test_indexed_app_and_repository_icons_must_exist_and_match_the_index(self) -> None:
        repo = self.directory / "repo"
        paths = ("icons/repo-icon.png", "io.github.jscommander.panda/en-US/icon.png")
        content = b"fixture image"
        entries = []
        for name in paths:
            path = repo / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(content)
            entries.append({"name": "/" + name, "size": len(content), "sha256": hashlib.sha256(content).hexdigest()})
        index = {"repo": {"icon": {"en-US": entries[0]}},
                 "packages": {"io.github.jscommander.panda": {"metadata": {"icon": {"en-US": entries[1]}}}}}
        publisher.verify_catalog_icons(repo, index)
        for name in paths:
            with self.subTest(icon=name):
                path = repo / name
                path.unlink()
                with self.assertRaisesRegex(RuntimeError, "Indexed icon is missing"):
                    publisher.verify_catalog_icons(repo, index)
                path.write_bytes(b"fixture imagE")  # Same byte count, wrong hash.
                with self.assertRaisesRegex(RuntimeError, "size/hash mismatch"):
                    publisher.verify_catalog_icons(repo, index)
                path.write_bytes(content + b"extra bytes")
                with self.assertRaisesRegex(RuntimeError, "size/hash mismatch"):
                    publisher.verify_catalog_icons(repo, index)
                path.write_bytes(content)
        publisher.verify_catalog_icons(repo, index)

    def test_public_site_excludes_private_working_files(self) -> None:
        site, work = self.directory / "public", self.directory / "work"
        site.mkdir()
        (work / "repo").mkdir(parents=True)
        (work / "repo/fixture.apk").write_bytes(b"fixture APK")
        (work / "repo/status").mkdir()
        (work / "repo/status/update.json").write_text("fixture internal status")
        publisher.write_json(work / "metadata/fixture.yml", {"Name": "Fixture"})
        (work / "config.yml").write_text("keystorepass: fixture-secret")
        (work / "keystore.p12").write_bytes(b"fixture private key")
        publisher.assemble_public_site(site, work, publisher.load_publication_settings(self.project), "ABC123")
        self.assertTrue((site / "fdroid/repo/fixture.apk").is_file())
        self.assertTrue((site / "metadata/fixture.yml").is_file())
        self.assertFalse((site / "fdroid/repo/status").exists())
        self.assertFalse(list(site.rglob("config.yml")))
        self.assertFalse(list(site.rglob("*.p12")))
        self.assertFalse(any(b"fixture-secret" in path.read_bytes() for path in site.rglob("*") if path.is_file()))

    def test_main_runs_publication_stages_in_order(self) -> None:
        stages = Mock()
        workspace = publisher.PublicationWorkspace(self.directory, self.directory / "public", self.directory / "work")
        names = {
            "prepare_public_checkout": None,
            "copy_existing_catalog": None,
            "verify_catalog_signing_key": None,
            "reserve_android_version": publisher.AndroidVersion(8, "0.3.11"),
            "build_android_apk": self.directory / "Panda.apk",
            "copy_catalog_icons": None,
            "update_fdroid_catalog": {},
            "read_catalog_fingerprint": "ABC123",
            "verify_catalog_continuity": None,
            "assemble_public_site": None,
            "verify_github_size_limits": None,
            "create_github_catalog_if_missing": None,
            "commit_and_push_catalog": None,
            "enable_github_pages": None,
        }
        with ExitStack() as stack:
            stack.enter_context(patch.object(publisher, "check_required_tools"))
            stack.enter_context(patch.object(publisher, "load_android_environment", return_value=({}, Path("/fixture/aapt"))))
            stack.enter_context(patch.object(publisher, "load_catalog_certificate", return_value="CATALOG"))
            stack.enter_context(patch.object(publisher, "inspect_github_destination", return_value=None))
            stack.enter_context(patch.object(publisher, "create_publication_workspace", return_value=nullcontext(workspace)))
            stack.enter_context(patch("sys.stdout", new_callable=io.StringIO))
            for name, value in names.items():
                mocked = stack.enter_context(patch.object(publisher, name, return_value=value))
                stages.attach_mock(mocked, name)
            self.assertEqual(publisher.main([], self.project), 0)
        self.assertEqual([entry[0] for entry in stages.mock_calls], list(names))


@unittest.skipUnless(os.environ.get("FDROID_INTEGRATION") == "1", "Set FDROID_INTEGRATION=1 for real SDK/index checks")
class CatalogIntegrationTest(unittest.TestCase):
    def test_real_fdroid_multigame_catalog_and_retention(self) -> None:
        with tempfile.TemporaryDirectory(prefix="panda-fdroid-integration-") as temporary:
            root = Path(temporary)
            env, aapt = publisher.load_android_environment()
            keys, work = root / "keys", root / "work"
            keys.mkdir(mode=0o700)
            work.mkdir()
            password = "fixture-password"
            env = dict(env, FIXTURE_PASSWORD=password, FDROID_KEYSTORE=str(keys / "catalog.p12"), FDROID_KEY_ALIAS="catalog",
                       FDROID_KEYSTORE_PASSWORD=password, FDROID_KEY_PASSWORD=password)
            for filename, alias in (("catalog.p12", "catalog"), ("release.p12", "fixture")):
                publisher.run_command([str(Path(env["JAVA_HOME"]) / "bin/keytool"), "-genkeypair", "-keystore", str(keys / filename),
                                "-storepass:env", "FIXTURE_PASSWORD", "-keypass:env", "FIXTURE_PASSWORD", "-alias", alias,
                                "-keyalg", "RSA", "-validity", "10000", "-dname", "CN=Fixture"], keys, env)
            catalog_certificate = publisher.load_catalog_certificate(env, ROOT)
            apksigner = aapt.parent / "apksigner"
            config = publisher.read_json(ROOT / "fdroid/publish.json")
            config["url"] = "https://example.org/fdroid/repo"
            previous = None
            other = None
            for package, code in (("org.example.panda", 1), ("org.example.other", 1), ("org.example.panda", 2), ("org.example.panda", 3)):
                version_name = "0.3.11" if code == 3 else f"1.{code}.0"
                manifest = root / "AndroidManifest.xml"
                manifest.write_text(f'<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="{package}" android:versionCode="{code}" android:versionName="{version_name}"><uses-sdk android:minSdkVersion="24" android:targetSdkVersion="36"/><application android:label="Fixture" android:hasCode="false" android:debuggable="false"/></manifest>')
                unsigned, apk = root / "unsigned.apk", root / "fixture.apk"
                publisher.run_command([str(aapt), "package", "-f", "-M", str(manifest), "-I", str(Path(env["ANDROID_HOME"]) / "platforms/android-36/android.jar"), "-F", str(unsigned)], root, env)
                publisher.run_command([str(apksigner), "sign", "--ks", str(keys / "release.p12"), "--ks-pass", "env:FIXTURE_PASSWORD", "--key-pass", "env:FIXTURE_PASSWORD", "--out", str(apk), str(unsigned)], root, env)
                config["application_id"] = package
                version = publisher.AndroidVersion(code, version_name)
                publisher.copy_catalog_icons(ROOT / "fdroid/icon.png", work, package)
                try:
                    index = publisher.update_fdroid_catalog(work, config, {"Name": "Fixture", "License": "Unknown"}, apk,
                                                            version, env)
                finally:
                    logs = ROOT / "temp/ui-review/fdroid/icon-integration"
                    logs.mkdir(parents=True, exist_ok=True)
                    if (work / "fdroid.log").exists():
                        shutil.copy2(work / "fdroid.log", logs / f"{package}-{code}.log")
                fingerprint = publisher.read_catalog_fingerprint(work / "repo", env)
                self.assertEqual(fingerprint, catalog_certificate)
                if previous:
                    self.assertEqual(previous, fingerprint)
                if package == "org.example.other":
                    other = index["packages"][package][0]["hash"]
                previous = fingerprint
            self.assertEqual({v["versionCode"] for v in index["packages"]["org.example.panda"]}, {3})
            self.assertEqual(index["packages"]["org.example.panda"][0]["versionCode"], 3)
            self.assertEqual(index["packages"]["org.example.panda"][0]["versionName"], "0.3.11")
            self.assertEqual(index["packages"]["org.example.other"][0]["hash"], other)
            self.assertTrue((work / "repo/entry.jar").is_file())
            self.assertFalse((work / "repo/org.example.panda_1.apk").exists())
            self.assertFalse((work / "repo/org.example.panda_2.apk").exists())
            modern = publisher.read_json(work / "repo/index-v2.json")
            for package in ("org.example.panda", "org.example.other"):
                icon = modern["packages"][package]["metadata"]["icon"]["en-US"]
                self.assertTrue((work / "repo" / icon["name"].lstrip("/")).is_file())
            self.assertNotIn("repo_icon", (work / "fdroid.log").read_text())
            self.assertNotIn(password, (work / "config.yml").read_text())

            # A subsequent publication starts from a clone/copy, not the original
            # fdroid workspace. Hash-named icon files no longer share an inode.
            site, copied = root / "public", root / "copied"
            site.mkdir()
            copied.mkdir()
            publisher.assemble_public_site(site, work, config, fingerprint)
            publisher.copy_existing_catalog(site, copied)
            publisher.copy_catalog_icons(ROOT / "fdroid/icon.png", copied, "org.example.panda")
            publisher.update_fdroid_catalog(copied, config, {"Name": "Fixture", "License": "Unknown"},
                                            apk, version, env)
            regenerated = publisher.read_json(copied / "repo/index-v2.json")
            for package in ("org.example.panda", "org.example.other"):
                self.assertEqual(regenerated["packages"][package]["versions"], modern["packages"][package]["versions"])
            publisher.verify_catalog_icons(copied / "repo", regenerated)


if __name__ == "__main__":
    unittest.main()
