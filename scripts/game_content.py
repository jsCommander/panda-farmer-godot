"""Stage the native AppShell and read its shared GitHub Release assets."""

from __future__ import annotations

import hashlib
import json
import re
import shutil
import struct
from http.client import HTTPMessage
from pathlib import Path
from typing import BinaryIO
from urllib.error import HTTPError
from urllib.parse import urlsplit
from urllib.request import HTTPRedirectHandler, Request, build_opener


CONTENT_PRESET = "Game Content"
CHANNEL = "game-1"
REPOSITORY = "jsCommander/panda-farmer-godot"
RELEASES_URL = f"https://github.com/{REPOSITORY}/releases"
PACK_ENGINE = (4, 7)
PACK_FORMAT = 4
MAX_REVISION = 2147483647
MAX_PACK_BYTES = 128 * 1024 * 1024
MAX_MANIFEST_BYTES = 32 * 1024
SERVICE_REGISTRY = "game_kit/autoloads/service_registry.gd"
SHELL_FILES = (
    "assets/images/application",
    "components/ui/app_shell",
    "game_kit/components/ui/alert",
    "game_kit/components/ui/app_shell",
    "game_kit/startup",
    SERVICE_REGISTRY,
    f"{SERVICE_REGISTRY}.uid",
    "game_kit/globals/logger.gd",
    "game_kit/globals/logger.gd.uid",
    "game_kit/fonts",
    "game_kit/resources/default_audio_bus_layout.tres",
    "game_kit/resources/ui_alert_theme.tres",
    "game_kit/resources/ui_alert_info.tres",
    "game_kit/resources/ui_theme.tres",
    "game_kit/resources/ui_backplate.tres",
    "game_kit/resources/ui_button_surface.tres",
    "game_kit/resources/ui_inset_surface.tres",
    "game_kit/resources/ui_inset_focus.tres",
    "resources/loading_title_label.tres",
    "globals/content_patch_utils.gd",
    "globals/content_patch_utils.gd.uid",
)


class HTTPSRedirects(HTTPRedirectHandler):
    def redirect_request(self, req: Request, fp: BinaryIO, code: int, msg: str,
                         headers: HTTPMessage, newurl: str) -> Request | None:
        if urlsplit(newurl).scheme != "https":
            raise RuntimeError("GitHub Release asset redirected to a non-HTTPS URL.")
        return super().redirect_request(req, fp, code, msg, headers, newurl)


OPENER = build_opener(HTTPSRedirects)


def sha256(path: Path) -> str:
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def check_pack_format(path: Path) -> None:
    header = struct.Struct("<4sIII")
    with path.open("rb") as stream:
        prefix = stream.read(header.size)
    if len(prefix) != header.size or header.unpack(prefix) != (b"GDPC", PACK_FORMAT, *PACK_ENGINE):
        raise ValueError(f"{CHANNEL} requires a standalone PCK exported with Godot {'.'.join(map(str, PACK_ENGINE))}.")


def release_tag(revision: int) -> str:
    return f"panda-{CHANNEL}-r{revision}"


def latest_manifest() -> dict | None:
    try:
        with OPENER.open(f"{RELEASES_URL}/latest/download/latest.json", timeout=15) as response:
            raw = response.read(MAX_MANIFEST_BYTES + 1)
    except HTTPError as error:
        if error.code == 404:
            error.close()
            return None
        raise
    if len(raw) > MAX_MANIFEST_BYTES:
        raise ValueError("The content index exceeds the shell's size limit.")
    data = json.loads(raw)
    if not isinstance(data, dict) or data.get("channel") != CHANNEL \
            or type(data.get("revision")) is not int or not 1 <= data["revision"] <= MAX_REVISION:
        raise ValueError("Invalid content channel or revision.")
    base = data.get("base")
    if not isinstance(base, dict) or type(base.get("revision")) is not int \
            or not 1 <= base["revision"] <= data["revision"] or "patch" not in data:
        raise ValueError("The content index does not identify a released base.")
    return data


def download_base(manifest: dict, destination: Path) -> Path:
    base = manifest["base"]
    digest, size = base.get("sha256"), base.get("size")
    if not isinstance(digest, str) or not re.fullmatch(r"[a-f0-9]{64}", digest) \
            or type(size) is not int or not 1 <= size <= MAX_PACK_BYTES:
        raise ValueError("Invalid base fingerprint or size.")
    url = f"{RELEASES_URL}/download/{release_tag(base['revision'])}/base-{digest}.pck"
    with OPENER.open(url, timeout=30) as response, destination.open("wb") as stream:
        remaining = size
        while chunk := response.read(min(1024 * 1024, remaining + 1)):
            remaining -= len(chunk)
            if remaining < 0:
                raise ValueError("The published base is larger than its index entry.")
            stream.write(chunk)
    if remaining != 0 or sha256(destination) != digest:
        raise ValueError("The downloaded base does not match the published index.")
    check_pack_format(destination)
    return destination


def prepare_shell(root: Path, shell: Path, *, android_version: str = "") -> None:
    manifest = latest_manifest()
    if manifest is None:
        raise RuntimeError(f"No public base for {CHANNEL} at {RELEASES_URL}; publish the first base before building the shell.")
    shell.mkdir()
    for relative in SHELL_FILES:
        source, target = root / relative, shell / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        if source.is_dir():
            shutil.copytree(source, target)
        else:
            shutil.copy2(source, target)
    # Godot stores .pck entries uncompressed in Android APKs. The same bytes
    # in a .bin entry can be compressed without changing the published base.
    download_base(manifest, shell / "panda-base.bin")
    project = (root / "project.godot").read_text()
    shell_project, autoload_sections = re.subn(
        r"(?ms)^\[autoload\]\n.*?(?=^\[|\Z)",
        f'[autoload]\n\nServices="*res://{SERVICE_REGISTRY}"\n\n',
        project,
    )
    if autoload_sections != 1:
        raise ValueError("The Godot project must have one autoload section.")
    (shell / "project.godot").write_text(shell_project)
    (shell / "panda-content.json").write_text(json.dumps({
        "channel": CHANNEL,
        "releasesUrl": RELEASES_URL,
        "baseSha256": manifest["base"]["sha256"],
        "baseSize": manifest["base"]["size"],
        "baseRevision": manifest["base"]["revision"],
        "androidVersion": android_version,
    }))
    shutil.copyfile(root / "export_presets.cfg", shell / "export_presets.cfg")
