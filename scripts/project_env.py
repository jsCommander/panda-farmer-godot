"""Read tool settings from the project's local .env without changing os.environ."""

import os
import re
from pathlib import Path


ROOT: Path = Path(__file__).resolve().parents[1]


def project_settings(*names: str, root: Path = ROOT) -> dict[str, str]:
    path: Path = root / ".env"
    try:
        contents: str = path.read_text(encoding="utf-8-sig")
    except FileNotFoundError:
        return {name: os.environ[name] for name in names if name in os.environ}
    except UnicodeError:
        raise ValueError(f"{path}: expected a UTF-8 file") from None

    settings: dict[str, str] = {}
    seen: set[str] = set()
    for number, line in enumerate(contents.splitlines(), start=1):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        name, separator, value = line.partition("=")
        name = name.strip()
        value = value.strip()
        if not separator or not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", name) or name in seen:
            raise ValueError(f"{path}:{number}: expected a unique NAME=value entry")
        seen.add(name)
        if value.startswith(("'", '"')):
            if len(value) < 2 or not value.endswith(value[0]):
                raise ValueError(f"{path}:{number}: unclosed quoted value")
            value = value[1:-1]
        if "\0" in value:
            raise ValueError(f"{path}:{number}: a value cannot contain a NUL character")
        if name in names and value:
            settings[name] = value
    return settings
