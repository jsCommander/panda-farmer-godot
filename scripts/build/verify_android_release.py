#!/usr/bin/env python3
"""Prepare Android signing from one secret per build type and verify APKs."""

from __future__ import annotations

import argparse
import base64
import binascii
import configparser
import json
import os
import re
import subprocess
import sys
import tempfile
from collections.abc import Iterator
from contextlib import contextmanager
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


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


def release_certificate(env: dict[str, str], root: Path = ROOT) -> str:
    with signing_environment(env) as configured:
        return signing_certificate(configured, root)


def run_tool(command: list[str], description: str, env: dict[str, str] | None = None) -> str:
    result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            text=True, encoding="utf-8", errors="replace", env=env)
    if result.returncode:
        raise RuntimeError(f"{description} failed (exit {result.returncode}). Check the keystore path, alias, password and Android build-tools.")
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


def android_build_tools() -> Path:
    sdk: str = os.environ.get("ANDROID_HOME") or os.environ.get("ANDROID_SDK_ROOT", "")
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


def android_identity(root: Path = ROOT) -> tuple[str, int, str]:
    presets: configparser.ConfigParser = configparser.ConfigParser(interpolation=None)
    presets.read(root / "export_presets.cfg", encoding="utf-8")
    android: str = next((section for section in presets.sections()
                        if presets[section].get("name") == '"Android"'), "")
    if not android:
        raise RuntimeError("Android export preset not found in export_presets.cfg.")
    options: configparser.SectionProxy = presets[android + ".options"]
    package: str = json.loads(options["package/unique_name"])
    version: str = json.loads(options["version/name"])
    code: int = options.getint("version/code")
    return package, code, version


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
    debuggable: bool = "application-debuggable" in badging
    if build_type == "release" and debuggable:
        raise RuntimeError("APK is debuggable; use build_android.sh without --debug for distribution.")
    if build_type == "debug" and not debuggable:
        raise RuntimeError("Expected a debuggable APK from the debug export.")
    signatures: str = run_tool([str(tools / "apksigner"), "verify", "--print-certs", str(apk)], "APK signature verification", env)
    if build_type == "release" and re.search(r"certificate DN:.*\bCN=Android Debug(?:,|$)", signatures, re.MULTILINE):
        raise RuntimeError("APK uses the standard Android Debug certificate; configure a release key.")
    signers: set[str] = {match.upper() for match in re.findall(
        r"Signer #\d+ certificate SHA-256 digest: ([A-Fa-f0-9]+)", signatures)}
    if len(signers) != 1 or (certificate is not None and signers != {certificate}):
        raise RuntimeError(f"APK was not signed with the configured {build_type} key.")
    print(f"Verified {build_type} APK: {package}, version {version} ({code}), debuggable={str(debuggable).lower()}.")
    print(f"Signing certificate SHA-256: {next(iter(signers))}")


def main() -> int:
    parser: argparse.ArgumentParser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", nargs="?", type=Path, help="Verify an exported APK after the signing preflight")
    parser.add_argument("--output-path", action="store_true", help="Print the versioned release output path without building")
    parser.add_argument("--build-output", type=Path, help="Run the Android builder with a temporary signing keystore")
    parser.add_argument("--build-type", choices=("release", "debug"), default="release")
    arguments: argparse.Namespace = parser.parse_args()
    try:
        if arguments.output_path:
            print(release_apk_path())
            return 0
        env: dict[str, str] = dict(os.environ)
        build_type: str = arguments.build_type
        if arguments.build_output is not None:
            with signing_environment(env, build_type) as configured:
                configured["_PANDA_ANDROID_SIGNING_READY"] = build_type
                return subprocess.run(["bash", str(ROOT / "build_android.sh"), "--" + build_type, "--output",
                                       str(arguments.build_output)], env=configured).returncode
        certificate: str
        if env.get("_PANDA_ANDROID_SIGNING_READY") == build_type:
            certificate = signing_certificate(env, build_type=build_type)
        else:
            with signing_environment(env, build_type) as configured:
                certificate = signing_certificate(configured, build_type=build_type)
        tools: Path = android_build_tools()
        if arguments.apk is not None:
            verify_apk(arguments.apk, certificate, tools, build_type=build_type)
        else:
            print(f"{build_type.capitalize()} signing key and Android verification tools are available.")
    except (OSError, RuntimeError, ValueError, KeyError) as error:
        print(f"Error: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
