"""Read the literal declarations used by offline content audits, not GDScript logic."""

from __future__ import annotations

import json
import re
from dataclasses import dataclass
from functools import cache
from pathlib import Path
from typing import Any

from .resource_checks_test import ROOT, TextResource


@cache
def constant(name: str) -> Any:
    text = (ROOT / "globals/constants.gd").read_text(encoding="utf-8")
    value = re.search(r"(?ms)^const " + re.escape(name) + r": [^=]+?= (.*?)(?=\n(?:const |#|\n)|\Z)", text)
    if value is None:
        raise ValueError(f"Missing shared Constants.{name}")
    expression = value[1].strip()
    if re.fullmatch(r"[A-Z_]+", expression):
        return constant(expression)
    return json.loads(re.sub(r",\s*([}\]])", r"\1", expression))


@cache
def enum(name: str, script: str = "globals/constants.gd") -> dict[str, int]:
    text = (ROOT / script).read_text(encoding="utf-8")
    result: dict[str, int] = {}
    number: int = 0
    declaration = re.search(r"enum " + name + r" \{([^}]+)\}", text)
    if declaration is None:
        raise ValueError(f"Missing {name} enum in {script}")
    for member in declaration[1].split(","):
        if not member.strip():
            continue
        key, *assigned = member.strip().split("=")
        if assigned:
            number = int(assigned[0].strip())
        result[key.strip()] = number
        number += 1
    return result


@dataclass
class Content:
    resource: TextResource
    fields: dict[str, str]

    @classmethod
    def read(cls, path: Path) -> Content:
        resource = TextResource.read(path)
        return cls(resource, resource.sections[""])

    @property
    def identity(self) -> str:
        return json.loads(self.fields["id"])

    @property
    def schema(self) -> str:
        return self.resource.external[self.resource.references(self.fields["script"])[0][1]].name

    def value(self, name: str, default: Any = 0) -> Any:
        return json.loads(self.fields[name]) if name in self.fields else default

    def entries(self, name: str) -> list[Content]:
        value = self.fields.get(name)
        if value is None:
            # Resource arrays such as final_form_effects may use schema preloads.
            script = self.resource.external[self.resource.references(self.fields["script"])[0][1]]
            default = re.search(r"(?ms)^@export var " + re.escape(name) + r": [^\n=]+ = (\[.*?\n\])", script.read_text(encoding="utf-8"))
            return [Content.read(ROOT / path.removeprefix("res://")) for path in
                    re.findall(r'preload\("([^"]+)"\)', default[1])] if default else []
        if value == "null":
            return []
        return [Content(*self.resource.resolve(reference)) for reference in self.resource.references(value)]

    def one(self, name: str) -> Content | None:
        entries = self.entries(name)
        if len(entries) > 1:
            raise ValueError(f"{self.resource.path}: expected one {name}")
        return entries[0] if entries else None

    def asset(self, name: str) -> str:
        if name not in self.fields:
            return ""
        (kind, key), = self.resource.references(self.fields[name])
        if kind != "ExtResource":
            raise ValueError(f"{self.resource.path}: expected an external asset for {name}")
        return "res://" + self.resource.external[key].relative_to(ROOT).as_posix()

    def string_array(self, name: str) -> list[str]:
        value = re.fullmatch(r"Array\[String\]\((.*)\)", self.fields[name])
        return json.loads(value[1])

    def battle_content(self) -> Content:
        battle = self.resource.battle_content()
        return Content(battle, battle.sections[""])


def catalog(domain: str, schema: str) -> list[Content]:
    entries: list[Content] = []
    for path in sorted((ROOT / "game_data" / domain).rglob("*.tres")):
        content = Content.read(path)
        if content.schema == schema:
            entries.append(content)
    if not entries:
        raise ValueError(f"No {schema} Resources found in game_data/{domain}")
    return entries


def pet_action_ids() -> set[str]:
    """Принадлежность действия определяется ссылкой из формы питомца."""
    return {action.identity for pet in catalog("skill", "pet_data.gd")
            for form in pet.entries("actor") + pet.entries("upgrades")
            for action in form.entries("skills")}
