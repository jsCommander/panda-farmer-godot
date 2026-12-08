#!/usr/bin/env python3
"""Build a signed Android APK: release by default, or --debug."""

from __future__ import annotations

import argparse
import base64
import binascii
import configparser
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from collections.abc import Iterator
from contextlib import contextmanager
from pathlib import Path

from scripts.project_env import project_settings

ROOT = Path(__file__).resolve().parent
ANSI = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]")
DIAGNOSTICS = re.compile(
    r"^\s*(?:(?:SCRIPT|USER|SHADER)\s+)?(?:ERROR|WARNING):"
    r"|\[(?:WARN|WARNING|ERROR)\]|(?:Parse|Parser|Compile) Error:"
    r"|Leaked instance:|Resource still in use:", re.MULTILINE,
)


def encode_signing_key(keystore: bytes, alias: str, password: str) -> str:
    payload: dict[str, str] = {"keystore": base64.b64encode(keystore).decode(),
                               "alias": alias, "password": password}
    return base64.b64encode(json.dumps(payload, separators=(",", ":")).encode()).decode()


@contextmanager
def signing_environment(env: dict[str, str], build_type: str = "release") -> Iterator[dict[str, str]]:
    variable: str = f"ANDROID_{build_type.upper()}_KEY"
    prefix: str = f"GODOT_ANDROID_KEYSTORE_{build_type.upper()}"
    value: str = env.get(variable, "")
    if not value:
        raise RuntimeError(f"Set {variable} to the encoded {build_type} signing bundle.")
    try:
        payload: dict = json.loads(base64.b64decode(value, validate=True))
        if not isinstance(payload, dict):
            raise ValueError("Expected a signing bundle")
        for name in ("keystore", "alias", "password"):
            if not isinstance(payload.get(name), str) or not payload[name] or "\x00" in payload[name]:
                raise ValueError("Incomplete signing bundle")
        keystore: bytes = base64.b64decode(payload["keystore"], validate=True)
        if not keystore:
            raise ValueError("Empty keystore")
    except (ValueError, TypeError, binascii.Error):
        raise RuntimeError(f"{variable} must be a Base64 JSON bundle containing keystore (Base64), alias and password.") from None
    # Godot requires a file and separate parameters. They exist only in this
    # private temporary directory and the child process environment.
    with tempfile.TemporaryDirectory(prefix=f"panda-{build_type}-signing-") as temporary:
        path: Path = Path(temporary) / f"{build_type}.jks"
        with path.open("xb") as stream:
            path.chmod(0o600)
            stream.write(keystore)
        configured: dict[str, str] = dict(env)
        configured.pop("ANDROID_RELEASE_KEY", None)
        configured.pop("ANDROID_DEBUG_KEY", None)
        for mode in ("DEBUG", "RELEASE"):
            for field in ("PATH", "USER", "PASSWORD"):
                configured.pop(f"GODOT_ANDROID_KEYSTORE_{mode}_{field}", None)
        configured[prefix + "_PATH"] = str(path)
        configured[prefix + "_USER"] = payload["alias"]
        configured[prefix + "_PASSWORD"] = payload["password"]
        yield configured


def run_tool(command: list[str], description: str, env: dict[str, str] | None = None) -> str:
    result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            text=True, encoding="utf-8", errors="replace", env=env)
    if result.returncode:
        raise RuntimeError(f"{description} failed (exit {result.returncode}). Check the signing configuration and required tools.")
    return result.stdout


def signing_certificate(env: dict[str, str], root: Path = ROOT, build_type: str = "release") -> str:
    prefix: str = f"GODOT_ANDROID_KEYSTORE_{build_type.upper()}"
    required: tuple[str, ...] = (
        prefix + "_PATH", prefix + "_USER", prefix + "_PASSWORD", "JAVA_HOME", "ANDROID_HOME",
    )
    missing: list[str] = [name for name in required if not env.get(name)]
    if missing:
        raise RuntimeError("Missing environment variables: " + ", ".join(missing))
    keystore: Path = Path(env[prefix + "_PATH"]).expanduser().resolve()
    if not keystore.is_file():
        raise RuntimeError("The unpacked signing keystore is missing; no key is generated automatically.")
    if keystore.is_relative_to(root.resolve()):
        raise RuntimeError("The signing keystore must be stored outside the source project.")
    # Pass a normalized path to Godot as well, including when the input uses '~'.
    env[prefix + "_PATH"] = str(keystore)
    keytool: Path = Path(env["JAVA_HOME"]) / "bin/keytool"
    if not keytool.is_file():
        raise RuntimeError("JAVA_HOME must point to a JDK containing bin/keytool.")
    output: str = run_tool([
        str(keytool), "-J-Duser.language=en", "-J-Duser.country=US", "-list", "-v",
        "-keystore", str(keystore), "-alias", env[prefix + "_USER"],
        "-storepass:env", prefix + "_PASSWORD",
    ], "Signing keystore check", env)
    if "Entry type: PrivateKeyEntry" not in output:
        raise RuntimeError("The signing alias must identify a PrivateKeyEntry, not a certificate-only entry.")
    if build_type == "release" and re.search(r"^Owner:.*\bCN=Android Debug(?:,|$)", output, re.MULTILINE):
        raise RuntimeError("The standard Android Debug certificate cannot be used for a store release. Configure a dedicated release key.")
    fingerprint: re.Match[str] | None = re.search(r"SHA256:\s*([A-Fa-f0-9:]+)", output)
    if fingerprint is None:
        raise RuntimeError("keytool did not return the release certificate SHA-256 fingerprint.")
    return fingerprint[1].replace(":", "").upper()


def android_build_tools(env: dict[str, str] | None = None) -> Path:
    source: dict[str, str] = dict(os.environ) if env is None else env
    sdk: str = source.get("ANDROID_HOME") or source.get("ANDROID_SDK_ROOT", "")
    if not sdk:
        for candidate in (Path.home() / "Library/Android/sdk", Path.home() / "Android/Sdk"):
            if (candidate / "build-tools").is_dir():
                sdk = str(candidate)
                break
    if not sdk:
        raise RuntimeError("Set ANDROID_HOME to the Android SDK directory.")
    directory: Path = Path(sdk) / "build-tools"
    candidates: list[Path] = [path for path in directory.glob("*")
                              if (path / "aapt").is_file() and (path / "apksigner").is_file()]
    if not candidates:
        raise RuntimeError("ANDROID_HOME must contain Android build-tools with aapt and apksigner.")
    return max(candidates, key=lambda path: tuple(int(number) for number in re.findall(r"\d+", path.name)))


def load_android_environment(root: Path = ROOT) -> tuple[dict[str, str], Path]:
    names: tuple[str, ...] = ("GODOT_BIN", "GODOT_EDITOR_SETTINGS_FILE", "JAVA_HOME", "ANDROID_HOME",
                              "ANDROID_SDK_ROOT", "ANDROID_RELEASE_KEY", "ANDROID_DEBUG_KEY")
    env: dict[str, str] = {name: value for name, value in os.environ.items() if name not in names}
    env.update(project_settings(*names, root=root))
    godot: str = env.get("GODOT_BIN") or shutil.which("godot") or "/Applications/Godot.app/Contents/MacOS/Godot"
    version: str = ".".join(run_tool([godot, "--version"], "Godot version").strip().split(".")[:2])
    settings_dir: Path = (Path.home() / "Library/Application Support/Godot" if sys.platform == "darwin"
                          else Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "godot")
    settings_path: Path = Path(env.get("GODOT_EDITOR_SETTINGS_FILE", settings_dir / f"editor_settings-{version}.tres"))
    settings: str = settings_path.read_text() if settings_path.exists() else ""

    def setting(name: str) -> str:
        match: re.Match[str] | None = re.search(r"^export/android/" + name + r' = (".*")$', settings, re.MULTILINE)
        return json.loads(match[1]) if match else ""

    java: str = env.get("JAVA_HOME") or setting("java_sdk_path")
    if not java and sys.platform == "darwin":
        result: subprocess.CompletedProcess[str] = subprocess.run(["/usr/libexec/java_home", "-v", "17"], capture_output=True, text=True)
        if result.returncode == 0:
            java = result.stdout.strip()
    if not java:
        raise RuntimeError("Configure Godot's Java SDK or set JAVA_HOME to JDK 17.")
    env.update(GODOT_BIN=godot, JAVA_HOME=java, NO_COLOR="1", GODOT_EDITOR_SETTINGS_FILE=str(settings_path))
    sdk: str = env.get("ANDROID_HOME") or env.get("ANDROID_SDK_ROOT") or setting("android_sdk_path")
    if sdk:
        env["ANDROID_HOME"] = sdk
    tools: Path = android_build_tools(env)
    env["ANDROID_HOME"] = str(tools.parent.parent)
    env["PATH"] = str(Path(java) / "bin") + os.pathsep + env.get("PATH", "")
    return env, tools / "aapt"


def configure_android(env: dict[str, str]) -> None:
    path: Path = Path(env["GODOT_EDITOR_SETTINGS_FILE"])
    text: str = path.read_text() if path.exists() else '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
    if "[resource]\n" not in text:
        raise RuntimeError(f"Cannot read Godot editor settings: {path}")
    for name, value in (("java_sdk_path", env["JAVA_HOME"]), ("android_sdk_path", env["ANDROID_HOME"])):
        key: str = "export/android/" + name
        line: str = key + " = " + json.dumps(value)
        if re.search(r"^" + key + r" = .*?$", text, re.MULTILINE):
            text = re.sub(r"^" + key + r" = .*?$", lambda match: line, text, flags=re.MULTILINE)
        else:
            text = text.replace("[resource]\n", "[resource]\n" + line + "\n", 1)
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary: Path = path.with_name(path.name + ".android-build.tmp")
    temporary.write_text(text)
    temporary.replace(path)


def android_options(root: Path = ROOT) -> configparser.SectionProxy:
    presets: configparser.ConfigParser = configparser.ConfigParser(interpolation=None)
    presets.read(root / "export_presets.cfg", encoding="utf-8")
    android: str = next((section for section in presets.sections()
                        if presets[section].get("name") == '"Android"'), "")
    if not android:
        raise RuntimeError("Android export preset not found in export_presets.cfg.")
    return presets[android + ".options"]


def android_identity(root: Path = ROOT) -> tuple[str, int, str]:
    options: configparser.SectionProxy = android_options(root)
    package: str = json.loads(options["package/unique_name"])
    version: str = json.loads(options["version/name"])
    code: int = options.getint("version/code")
    return package, code, version


def android_app_name(root: Path = ROOT) -> str:
    name: str = json.loads(android_options(root).get("package/name", '""'))
    if name:
        return name
    project: configparser.ConfigParser = configparser.ConfigParser(interpolation=None)
    project.read_string("[godot]\n" + (root / "project.godot").read_text(encoding="utf-8"))
    return json.loads(project["application"]["config/name"])


def release_apk_path(root: Path = ROOT) -> Path:
    _, _, version = android_identity(root)
    if not re.fullmatch(r"[0-9A-Za-z][0-9A-Za-z.+_-]*", version):
        raise ValueError("Android version/name must be a filename-safe version such as 0.3.24.")
    return root / "releases/android" / f"Panda-{version}.apk"


def verify_apk(apk: Path, certificate: str | None, tools: Path,
               root: Path = ROOT, env: dict[str, str] | None = None, build_type: str = "release") -> None:
    if apk.suffix != ".apk" or not apk.is_file() or apk.stat().st_size == 0:
        raise RuntimeError("Provide an existing, non-empty .apk file.")
    package, code, version = android_identity(root)
    badging: str = run_tool([str(tools / "aapt"), "dump", "badging", str(apk)], "APK manifest check", env)
    if f"name='{package}' versionCode='{code}' versionName='{version}'" not in badging:
        raise RuntimeError("APK package/version does not match the Android export preset.")
    app_name: str = android_app_name(root)
    labels: set[str] = set(re.findall(r"^application-label(?:-[^:]+)?:'(.*)'$", badging, re.MULTILINE))
    if f"application-label:'{app_name}'" not in badging.splitlines() or labels != {app_name}:
        raise RuntimeError("APK display name does not match the Android export preset in every locale.")
    debuggable: bool = "application-debuggable" in badging
    if build_type == "release" and debuggable:
        raise RuntimeError("APK is debuggable; use build_android.py --release for distribution.")
    if build_type == "debug" and not debuggable:
        raise RuntimeError("Expected a debuggable APK from the debug export.")
    signatures: str = run_tool([str(tools / "apksigner"), "verify", "--print-certs", str(apk)], "APK signature verification", env)
    if build_type == "release" and re.search(r"certificate DN:.*\bCN=Android Debug(?:,|$)", signatures, re.MULTILINE):
        raise RuntimeError("APK uses the standard Android Debug certificate; configure a release key.")
    signers: set[str] = {match.upper() for match in re.findall(
        r"Signer #\d+ certificate SHA-256 digest: ([A-Fa-f0-9]+)", signatures)}
    if len(signers) != 1 or (certificate is not None and signers != {certificate}):
        raise RuntimeError(f"APK was not signed with the configured {build_type} key.")
    print(f"Verified {build_type} APK: {app_name}, {package}, version {version} ({code}), debuggable={str(debuggable).lower()}.")
    print(f"Signing certificate SHA-256: {next(iter(signers))}")


def run_godot(arguments: list[str], root: Path, env: dict[str, str], log: Path) -> None:
    with log.open("w") as stream:
        result: subprocess.CompletedProcess = subprocess.run(
            [env["GODOT_BIN"], "--headless", "--path", str(root), *arguments, "--", "--test-profile"],
            cwd=root, env=env, stdout=stream, stderr=subprocess.STDOUT,
        )
    if result.returncode or DIAGNOSTICS.search(ANSI.sub("", log.read_text(errors="replace"))):
        raise RuntimeError(f"Godot build failed; see {log}")


def build(build_type: str = "release", root: Path = ROOT) -> Path:
    env, aapt = load_android_environment(root)
    output: Path = release_apk_path(root) if build_type == "release" else root / "releases/android/Panda.apk"
    review: Path = root / "temp/ui-review"
    review.mkdir(parents=True, exist_ok=True)
    (root / "temp/.gdignore").touch()
    logs: Path = review / f"android-{build_type}"
    logs.mkdir(parents=True, exist_ok=True)
    for name in ("import.log", "export.log"):
        (logs / name).unlink(missing_ok=True)
    print(f"Build logs: {logs}", flush=True)
    with signing_environment(env, build_type) as configured, tempfile.TemporaryDirectory(prefix="apk-", dir=logs) as temporary:
        certificate: str = signing_certificate(configured, root, build_type)
        configure_android(configured)
        run_godot(["--editor", "--import", "--quit"], root, configured, logs / "import.log")
        for index in (root / ".godot/exported").glob("*/file_cache"):
            index.unlink()  # Godot's generated cache misses changed script property defaults.
        apk: Path = Path(temporary) / "Panda.apk"
        run_godot(["--export-" + build_type, "Android", str(apk)], root, configured, logs / "export.log")
        verify_apk(apk, certificate, aapt.parent, root, configured, build_type)
        output.parent.mkdir(parents=True, exist_ok=True)
        apk.replace(output)
        signature: Path = apk.with_suffix(".apk.idsig")
        if signature.exists():
            signature.replace(output.with_suffix(".apk.idsig"))
        elif output.with_suffix(".apk.idsig").exists():
            output.with_suffix(".apk.idsig").unlink()
        checksum: str = hashlib.sha256(output.read_bytes()).hexdigest()
        output.with_suffix(".apk.sha256").write_text(f"{checksum}  {output.name}\n")
    print(f"Android APK is ready: {output}", flush=True)
    return output


def parse_arguments(argv: list[str] | None = None) -> argparse.Namespace:
    parser: argparse.ArgumentParser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--release", dest="build_type", action="store_const", const="release", help="Build a release APK (default)")
    mode.add_argument("--debug", dest="build_type", action="store_const", const="debug", help="Build a local debug APK")
    parser.set_defaults(build_type="release")
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    arguments: argparse.Namespace = parse_arguments(argv)
    try:
        build(arguments.build_type)
    except (OSError, RuntimeError, ValueError, KeyError) as error:
        print(f"Error: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
