#!/usr/bin/env python3
"""Build the startup catalog and small codex portraits from authored Resources."""

import json
import re
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / "game_data/catalog/main_catalog.tres"
PORTRAITS = ROOT / "assets/ui/codex"
PORTRAIT_SIZE = (192, 192)


def quote(value: str) -> str:
    return json.dumps(value, ensure_ascii=False)


def resource_path(path: Path) -> str:
    return "res://" + path.relative_to(ROOT).as_posix()


def resources(domain: str, class_name: str):
    seen = set()
    for path in sorted((ROOT / "game_data" / domain).rglob("*.tres")):
        header, _, body = path.read_text(encoding="utf-8").partition("\n[resource]\n")
        if f'script_class="{class_name}"' not in header.splitlines()[0]:
            continue
        fields = dict(re.findall(r"(?m)^(\w+) = (.+)$", body))
        identity = json.loads(fields["id"])
        if identity in seen:
            raise ValueError(f"{path}: duplicate {class_name} ID {identity!r}")
        seen.add(identity)
        yield identity, path, fields


def make_portrait(identity: str, fields: dict[str, str]) -> Path:
    source = ROOT / json.loads(fields["texture_path"]).removeprefix("res://")
    destination = PORTRAITS / f"{identity}.png"
    with Image.open(source) as image:
        artwork = image.convert("RGBA")
        bounds = artwork.getbbox()
        if bounds is None:
            raise ValueError(f"{source}: the creature must have a visible silhouette")
        artwork = artwork.crop(bounds)
        artwork.thumbnail(PORTRAIT_SIZE, Image.Resampling.LANCZOS)
        artwork.save(destination, optimize=True)
    return destination


def main() -> None:
    PORTRAITS.mkdir(parents=True, exist_ok=True)
    indices: dict[str, dict[str, str]] = {}
    for kind, domain, name in (
        ("items", "item", "ItemData"),
        ("skills", "skill", "SkillData"),
        ("courses", "learning", "LearningCourse"),
        ("topics", "learning", "LearningTopic"),
        ("zones", "campaign/zones", "ZoneData"),
        ("levels", "campaign/levels", "CampaignLevelData"),
    ):
        index: dict[str, str] = {}
        for identity, path, fields in resources(domain, name):
            if kind == "skills":
                ordinary_attack = fields.get("ordinary_attack") == "true"
                has_player_slot = fields.get("slot", "null") != "null"
                if not ordinary_attack and not has_player_slot:
                    continue
            index[identity] = resource_path(path)
        indices[kind] = index

    paths = "\n".join(f"{kind} = {path_dictionary(index)}" for kind, index in indices.items())
    enemy_subresources, enemies = enemy_catalog()
    blocks = [
        '[gd_resource type="Resource" script_class="GameContentCatalog" format=3]',
        '[ext_resource type="Script" path="res://game_data/catalog/game_content_catalog.gd" id="catalog"]\n'
        '[ext_resource type="Script" path="res://game_data/enemy/enemy_catalog_entry.gd" id="enemy_type"]',
        *enemy_subresources,
        '[resource]\nscript = ExtResource("catalog")\n' + paths + "\n" + enemies,
    ]
    CATALOG.write_text("\n\n".join(blocks) + "\n", encoding="utf-8")
    write_map_catalog(indices)


def write_map_catalog(indices: dict[str, dict[str, str]]) -> None:
    """Direct scene dependencies, separate from the path-only startup index."""
    enemies = {key: resource_path(path) for key, path, _ in resources("enemy", "EnemyData")}
    portraits = {key: resource_path(PORTRAITS / f"{key}.png") for key in enemies}
    textures = {}
    pets = {}
    for domain, schema in (("item", "ItemData"), ("skill", "SkillData")):
        for key, _, fields in resources(domain, schema):
            for field in ("texture_path", "particle_texture_path", "icon_texture_path"):
                if field in fields and (path := json.loads(fields[field])):
                    textures[path] = path
            if "pet_path" in fields and (path := json.loads(fields["pet_path"])):
                pets[key] = path

    header = ['[gd_resource type="Resource" script_class="MapCatalog" format=3]\n',
              '[ext_resource type="Script" path="res://game_data/catalog/map_catalog.gd" id="catalog"]']
    body = ['\n[resource]', 'script = ExtResource("catalog")']
    for name, entries in (("items", indices["items"]), ("skills", indices["skills"]),
                          ("pets", pets), ("enemies", enemies), ("portraits", portraits), ("textures", textures)):
        kind = "Texture2D" if name in ("textures", "portraits") else "Resource"
        body.append(f"{name} = {{")
        for key, path in entries.items():
            ref = f"{name}_{key}" if name != "textures" else f"texture_{len(header)}"
            header.append(f'[ext_resource type="{kind}" path={quote(path)} id="{ref}"]')
            body.append(f'{quote(key)}: ExtResource("{ref}"),')
        body.append("}")
    CATALOG.with_name("map_catalog.tres").write_text("\n".join(header + body) + "\n", encoding="utf-8")


def path_dictionary(index: dict[str, str]) -> str:
    records = ",\n".join(f"{quote(identity)}: {quote(path)}" for identity, path in index.items())
    return f"Dictionary[String, String]({{\n{records}\n}})"


def enemy_catalog() -> tuple[list[str], str]:
    subresources: list[str] = []
    records: list[str] = []
    for identity, path, fields in resources("enemy", "EnemyData"):
        portrait = make_portrait(identity, fields)
        ref = f"enemy_{len(records) + 1}"
        subresources.append(
            f'[sub_resource type="Resource" id="{ref}"]\n'
            f'script = ExtResource("enemy_type")\n'
            f'display_name = {fields["display_name"]}\n'
            f'zone_id = {fields["zone_id"]}\n'
            f'data_path = {quote(resource_path(path))}\n'
            f'portrait_path = {quote(resource_path(portrait))}'
        )
        records.append(f'{quote(identity)}: SubResource("{ref}")')
    return subresources, 'enemies = Dictionary[String, ExtResource("enemy_type")]({\n' + ",\n".join(records) + "\n})"


if __name__ == "__main__":
    main()
