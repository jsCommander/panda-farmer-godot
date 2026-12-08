#!/usr/bin/env python3
"""Upload a ready release APK to RuStore; submit and publish are separate commands."""

from __future__ import annotations

import argparse
import base64
import binascii
import hashlib
import json
import os
import ssl
import sys
from collections.abc import Iterator, Mapping
from datetime import datetime, timezone
from pathlib import Path
from typing import Any
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import HTTPRedirectHandler, HTTPSHandler, Request, build_opener
from uuid import uuid4

from build_android import android_app_name, android_build_tools, android_identity, release_apk_path, verify_apk
from scripts.project_env import project_settings

ROOT = Path(__file__).resolve().parent
API = "https://public-api-m.rustore.ru"


class NoRedirects(HTTPRedirectHandler):
    def redirect_request(self, request: Request, fp: Any, code: int, message: str,
                         headers: Any, newurl: str) -> None:
        # Never forward API credentials or an APK to another destination.
        return None


def rustore_tls_context(ca_cert: str | None = None) -> ssl.SSLContext:
    context: ssl.SSLContext = ssl.create_default_context()
    encoded: str = (os.environ.get("RUSTORE_CA_CERT", "") if ca_cert is None else ca_cert).strip()
    if encoded:
        try:
            pem: str = base64.b64decode("".join(encoded.split()), validate=True).decode("ascii")
            context.load_verify_locations(cadata=pem)
        except (ValueError, binascii.Error, UnicodeDecodeError, ssl.SSLError):
            raise RuntimeError("RUSTORE_CA_CERT must contain a Base64-encoded PEM CA certificate bundle.") from None
    return context


def authentication_payload(key_id: str, private_key: str) -> dict[str, str]:
    try:
        from cryptography.hazmat.primitives import hashes, serialization
        from cryptography.hazmat.primitives.asymmetric import padding, rsa
    except ImportError:
        raise RuntimeError("Install the signing dependency: python3 -m pip install cryptography") from None
    try:
        decoded: bytes = base64.b64decode("".join(private_key.split()), validate=True)
        key = serialization.load_der_private_key(decoded, password=None)
        if not isinstance(key, rsa.RSAPrivateKey):
            raise ValueError("Not an RSA private key")
    except (ValueError, TypeError, binascii.Error):
        raise RuntimeError("RUSTORE_API_KEY must contain the Base64 RSA private key from RuStore (not the key ID or APK keystore).") from None
    timestamp: str = datetime.now(timezone.utc).isoformat(timespec="milliseconds")
    signature: bytes = key.sign((key_id + timestamp).encode(), padding.PKCS1v15(), hashes.SHA512())
    return {"keyId": key_id, "timestamp": timestamp, "signature": base64.b64encode(signature).decode()}


class RuStoreClient:
    def __init__(self, settings: dict[str, str] | None = None) -> None:
        source: Mapping[str, str] = os.environ if settings is None else settings
        self.token: str = ""
        self.private_key: str = source.get("RUSTORE_API_KEY", "")
        self.key_id: str = source.get("RUSTORE_API_KEY_ID", "").strip()
        self.opener = build_opener(NoRedirects(), HTTPSHandler(context=rustore_tls_context(source.get("RUSTORE_CA_CERT", ""))))

    def request(self, method: str, path: str, payload: dict | None = None,
                apk: Path | None = None) -> Any:
        headers: dict[str, str] = {"Accept": "application/json"}
        data: bytes | Iterator[bytes] | None = None
        if self.token:
            headers["Public-Token"] = self.token
        if payload is not None:
            headers["Content-Type"] = "application/json"
            data = json.dumps(payload, ensure_ascii=False).encode()
        if apk is not None:
            boundary: str = "panda-" + uuid4().hex
            filename: str = release_apk_path().name
            prefix: bytes = (f'--{boundary}\r\nContent-Disposition: form-data; name="file"; '
                             f'filename="{filename}"\r\n'
                             'Content-Type: application/vnd.android.package-archive\r\n\r\n').encode()
            suffix: bytes = f"\r\n--{boundary}--\r\n".encode()
            headers["Content-Type"] = "multipart/form-data; boundary=" + boundary
            headers["Content-Length"] = str(len(prefix) + apk.stat().st_size + len(suffix))
            data = apk_parts(apk, prefix, suffix)
        request: Request = Request(API + path, data=data, headers=headers, method=method)
        try:
            with self.opener.open(request, timeout=300) as response:
                result: dict = json.load(response)
        except HTTPError as error:
            with error:
                # Never print an auth response, which might contain credentials.
                if path == "/public/auth/":
                    raise RuntimeError(f"RuStore authorization failed (HTTP {error.code}); check key ID, key permissions and system clock.") from None
                try:
                    message: str = str(json.load(error).get("message", ""))
                except (ValueError, AttributeError):
                    message = ""
            raise RuntimeError(f"RuStore HTTP {error.code}: {self.redact(message)}") from None
        except URLError as error:
            if isinstance(error.reason, ssl.SSLCertVerificationError):
                raise RuntimeError("RuStore HTTPS certificate verification failed. Set RUSTORE_CA_CERT to the official CA certificate bundle in Base64; HTTPS verification remains enabled.") from None
            raise RuntimeError("RuStore connection failed. The request is not retried; check status before repeating a write.") from None
        except (TimeoutError, ConnectionError, OSError):
            raise RuntimeError("RuStore connection failed. The request is not retried; check status before repeating a write.") from None
        except ValueError:
            raise RuntimeError("RuStore returned invalid JSON. Check status before repeating a write.") from None
        if not isinstance(result, dict) or result.get("code") != "OK":
            message = "Unexpected API response"
            if path == "/public/auth/":
                message = "Authorization rejected"
            elif isinstance(result, dict):
                message = str(result.get("message", message))
            raise RuntimeError("RuStore: " + self.redact(message))
        return result.get("body")

    def redact(self, message: str) -> str:
        for secret in (self.private_key, self.token):
            if secret:
                message = message.replace(secret, "[hidden]")
        return message

    def authenticate(self) -> None:
        key_id: str = self.key_id
        if not key_id or not self.private_key:
            raise RuntimeError("Set RUSTORE_API_KEY_ID and RUSTORE_API_KEY in the project's .env.")
        body: Any = self.request("POST", "/public/auth/", authentication_payload(key_id, self.private_key))
        if not isinstance(body, dict) or not isinstance(body.get("jwe"), str) or not body["jwe"]:
            raise RuntimeError("RuStore authorization returned no access token.")
        self.token = body["jwe"]

    def versions(self, path: str, version_id: int | None = None) -> list[dict]:
        entries: list[dict] = []
        page: int = 0
        while True:
            query: dict[str, int] = {"ids": version_id} if version_id is not None else {"page": page, "size": 100}
            body: Any = self.request("GET", path + "?" + urlencode(query))
            if not isinstance(body, dict) or not isinstance(body.get("content"), list):
                raise RuntimeError("RuStore returned an invalid version list.")
            entries.extend(body["content"])
            page += 1
            if version_id is not None or page >= body["totalPages"]:
                return entries


def apk_parts(apk: Path, prefix: bytes, suffix: bytes) -> Iterator[bytes]:
    yield prefix
    with apk.open("rb") as stream:
        while chunk := stream.read(1024 * 1024):
            yield chunk
    yield suffix


def positive_id(value: str) -> int:
    number: int = int(value)
    if number < 1:
        raise argparse.ArgumentTypeError("version ID must be positive")
    return number


def parse_arguments(argv: list[str] | None = None) -> argparse.Namespace:
    parser: argparse.ArgumentParser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="action", required=True)
    upload = commands.add_parser("upload", help="Create a MANUAL draft and upload an existing APK; no moderation")
    upload.add_argument("apk", nargs="?", type=Path, help="Default: releases/android/Panda-VERSION.apk")
    upload.add_argument("--notes-file", type=Path, help="UTF-8 release notes, up to 5000 characters")
    upload.add_argument("--moderator-comment", help="Moderator comment, up to 180 characters")
    upload.add_argument("--version-id", type=positive_id, help="Resume APK upload to this existing MANUAL draft; metadata stays unchanged")
    status = commands.add_parser("status", help="Read version statuses without changing the app")
    status.add_argument("--version-id", type=positive_id)
    for action in ("submit", "publish"):
        command = commands.add_parser(action, help="Send to moderation" if action == "submit" else "Publish an approved version to users")
        command.add_argument("--version-id", type=positive_id, required=True)
    arguments: argparse.Namespace = parser.parse_args(argv)
    if arguments.action == "upload" and arguments.version_id and (arguments.notes_file or arguments.moderator_comment):
        parser.error("Resuming --version-id uploads only the APK; omit metadata options")
    return arguments


def require_version(entries: list[dict], version_id: int, status: str) -> dict:
    entry: dict | None = next((entry for entry in entries if entry["versionId"] == version_id), None)
    if entry is None or entry["versionStatus"] != status or entry["publishType"] != "MANUAL":
        raise RuntimeError(f"Version {version_id} must exist with status {status} and publishType MANUAL; no changes made.")
    return entry


def upload_release(client: RuStoreClient, path: str, args: argparse.Namespace,
                   entries: list[dict], code: int) -> None:
    if not any(entry["versionStatus"] in ("ACTIVE", "PARTIAL_ACTIVE") for entry in entries):
        raise RuntimeError("RuStore API requires an active app version. Publish the first release through RuStore Console.")
    if args.version_id:
        require_version(entries, args.version_id, "DRAFT")
        version_id: int = args.version_id
    else:
        if any(entry["versionStatus"] == "DRAFT" for entry in entries):
            raise RuntimeError("An existing draft was found; it is not replaced. Use upload --version-id ID to resume it.")
        payload: dict = {"appName": android_app_name(), "publishType": "MANUAL", "partialValue": 100}
        if args.notes_file is not None:
            notes: str = args.notes_file.read_text(encoding="utf-8").strip()
            if not notes or len(notes) > 5000:
                raise ValueError("Release notes must contain 1–5000 characters.")
            payload["whatsNew"] = notes
        if args.moderator_comment is not None:
            if not args.moderator_comment or len(args.moderator_comment) > 180:
                raise ValueError("Moderator comment must contain 1–180 characters.")
            payload["moderInfo"] = args.moderator_comment
        if code <= max((entry.get("versionCode") or 0 for entry in entries), default=0):
            raise RuntimeError("APK versionCode must exceed existing RuStore versions. Increase the Android version and rebuild.")
        body: Any = client.request("POST", path, payload)
        if not isinstance(body, int) or isinstance(body, bool) or body < 1:
            raise RuntimeError("RuStore returned no draft ID. Check status before retrying; no APK was uploaded.")
        version_id = body
    print(f"Draft version ID: {version_id}. If upload fails, resume with upload --version-id {version_id}.", flush=True)
    client.request("POST", f"{path}/{version_id}/apk?isMainApk=true&servicesType=Unknown", apk=args.apk)
    print(f"APK uploaded to draft {version_id}. Not submitted or published.")


def main(argv: list[str] | None = None) -> int:
    args: argparse.Namespace = parse_arguments(argv)
    settings: dict[str, str] = project_settings("ANDROID_HOME", "ANDROID_SDK_ROOT", "JAVA_HOME",
                                                "RUSTORE_API_KEY_ID", "RUSTORE_API_KEY", "RUSTORE_CA_CERT")
    package, code, _ = android_identity()
    if args.action == "upload":
        args.apk = (args.apk or release_apk_path()).expanduser().resolve()
        env: dict[str, str] = dict(os.environ)
        env.pop("JAVA_HOME", None)
        if settings.get("JAVA_HOME"):
            env["JAVA_HOME"] = settings["JAVA_HOME"]
        verify_apk(args.apk, None, android_build_tools(settings), env=env)
        with args.apk.open("rb") as stream:
            digest: str = hashlib.file_digest(stream, "sha256").hexdigest()
        print(f"APK SHA-256: {digest}")
    client: RuStoreClient = RuStoreClient(settings)
    client.authenticate()
    path: str = f"/public/v1/application/{package}/version"
    entries: list[dict] = client.versions(path, args.version_id if args.action != "upload" else None)
    if args.action == "status":
        for entry in entries:
            print(f"{entry['versionId']}: {entry.get('versionName')} ({entry.get('versionCode')}) — {entry['versionStatus']}, {entry['publishType']}")
        if not entries:
            print("No versions found.")
    elif args.action == "upload":
        upload_release(client, path, args, entries, code)
    else:
        require_version(entries, args.version_id, "DRAFT" if args.action == "submit" else "READY_FOR_PUBLICATION")
        endpoint: str = "commit" if args.action == "submit" else "publish"
        client.request("POST", f"{path}/{args.version_id}/{endpoint}")
        result: str = "submitted for moderation (manual publication)" if args.action == "submit" else "publication requested"
        print(f"Version {args.version_id}: {result}.")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, RuntimeError, ValueError, KeyError, TypeError) as error:
        print(f"RuStore stopped: {error}", file=sys.stderr)
        raise SystemExit(1)
