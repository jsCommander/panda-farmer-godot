"""Check authored text Resources and source artwork without importing or launching Godot."""

from __future__ import annotations

import json
import re
import unittest
from dataclasses import dataclass
from pathlib import Path
from uuid import uuid4

ROOT = Path(__file__).resolve().parents[3]
REFERENCE = re.compile(r'(ExtResource|SubResource)\("([^"\n]+)"\)')


@dataclass
class TextResource:
    """Read the properties used by these checks, not Godot expressions or GDScript."""

    path: Path
    external: dict[str, Path]
    sections: dict[str, dict[str, str]]

    @classmethod
    def read(cls, path: Path) -> TextResource:
        external: dict[str, Path] = {}
        sections: dict[str, dict[str, str]] = {}
        parts = re.split(r"(?m)^\[([^\n]+)\]\s*$", path.read_text(encoding="utf-8"))
        for header, body in zip(parts[1::2], parts[2::2]):
            attributes = dict(re.findall(r'(\w+)="([^"\n]*)"', header))
            if header.startswith("ext_resource "):
                external[attributes["id"]] = ROOT / attributes["path"].removeprefix("res://")
            elif header == "resource" or header.startswith("sub_resource "):
                key = "" if header == "resource" else attributes["id"]
                sections[key] = dict(re.findall(r'(?m)^(\w+) = ("(?:\\.|[^"\\])*"|[^\n]*)', body))
        if "" not in sections:
            raise ValueError(f"{path}: missing [resource]")
        return cls(path, external, sections)

    def resolve(self, reference: tuple[str, str]) -> tuple[TextResource, dict[str, str]]:
        kind, identity = reference
        resource = TextResource.read(self.external[identity]) if kind == "ExtResource" else self
        return resource, resource.sections["" if kind == "ExtResource" else identity]

    def references(self, value: str) -> list[tuple[str, str]]:
        # Typed arrays include an ExtResource in the element type; it is not an entry.
        array = re.fullmatch(r"Array\[.+\]\(\[(.*)\]\)", value, re.DOTALL)
        entries = array[1] if array else value
        if REFERENCE.sub("", entries).replace(",", "").strip():
            raise ValueError(f"{self.path}: expected concrete Resource references: {value}")
        return REFERENCE.findall(entries)


class ResourceChecksTest(unittest.TestCase):
    def test_backgrounds(self) -> None:
        from PIL import Image
        from .background_art import CLEAR_RECT, REFERENCE_SIZE, measure, report

        backgrounds: dict[Path, list[str]] = {}
        for path in sorted((ROOT / "game_data/campaign/levels").glob("*.tres")):
            resource = TextResource.read(path)
            reference = resource.references(resource.sections[""]["background_texture"])
            self.assertEqual(len(reference), 1, f"{path}: requires one background texture")
            texture = resource.external[reference[0][1]]
            backgrounds.setdefault(texture, []).append(path.stem)
        self.assertTrue(backgrounds, "No campaign backgrounds found")
        output: Path = ROOT / "temp/ui-review/background-layout" / uuid4().hex[:12]
        manifest: list[dict] = []
        failed: bool = False
        for index, (path, levels) in enumerate(backgrounds.items()):
            with self.subTest(background=path.relative_to(ROOT).as_posix()):
                with Image.open(path) as source:
                    self.assertEqual(source.format, "PNG", str(path))
                    self.assertEqual(source.width * REFERENCE_SIZE[1], source.height * REFERENCE_SIZE[0],
                                     f"{path}: background must match the shared canvas aspect ratio")
                    self.assertEqual(source.convert("RGBA").getchannel("A").getextrema(), (255, 255),
                                     f"{path}: backdrop must be opaque")
                    measurement = measure(source)
                    overlay: str = ""
                    if measurement.issues:
                        failed = True
                        output.mkdir(parents=True, exist_ok=True)
                        (ROOT / "temp/.gdignore").touch()
                        destination: Path = output / f"{index + 1:02d}-{path.stem}.png"
                        report(source, measurement, path.relative_to(ROOT).as_posix()).save(destination)
                        overlay = destination.relative_to(ROOT).as_posix()
                manifest.append({"background": path.relative_to(ROOT).as_posix(), "levels": levels,
                                 "clear_rect": CLEAR_RECT, "horizon_y": measurement.horizon_y,
                                 "horizon_band": measurement.horizon_band, "detail_pixels": measurement.detail_pixels,
                                 "issues": measurement.issues, "overlay": overlay})
                self.assertEqual(measurement.issues, [], f"{path.relative_to(ROOT)}: "
                                 + "; ".join(measurement.issues) + f"; overlay: {overlay}")
        if failed:
            (output / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
            print("Background layout reports: " + output.relative_to(ROOT).as_posix(), flush=True)

    def test_references(self) -> None:
        paths = sorted((ROOT / "game_data").rglob("*.tres"))
        self.assertTrue(paths, "No authored Resources found")
        for path in paths:
            with self.subTest(resource=path.relative_to(ROOT)):
                for target in TextResource.read(path).external.values():
                    self.assertTrue(target.is_file(), f"{path.relative_to(ROOT)}: missing {target.relative_to(ROOT)}")

    def test_waves(self) -> None:
        constants = (ROOT / "globals/constants.gd").read_text(encoding="utf-8")
        roles = [name.strip() for name in re.search(r"enum EnemyRole \{([^}]+)\}", constants)[1].split(",")]
        max_enemies = int(re.search(r"const MAX_ENEMIES: int = (\d+)", constants)[1])
        max_boss_enemies = int(re.search(r"const MAX_BOSS_ENEMIES: int = (\d+)", constants)[1])
        paths = sorted((ROOT / "game_data/battle/waves").glob("*.tres"))
        self.assertTrue(paths, "No wave Resources found")
        for path in paths:
            with self.subTest(wave=path.stem):
                resource = TextResource.read(path)
                enemies = [resource.resolve(ref)[1] for ref in resource.references(resource.sections[""]["enemies"])]
                self.assertTrue(1 <= len(enemies) <= max_enemies, str(path))
                # EnemyData's omitted role is DAMAGE (the first enum member).
                wave_roles = [roles[int(enemy.get("role", "0"))] for enemy in enemies]
                self.assertLessEqual(wave_roles.count("BOSS"), 1, str(path))
                if "BOSS" in wave_roles:
                    self.assertLessEqual(len(enemies), max_boss_enemies, f"{path.stem}: boss formation has five positions")
                if "SUPPORT" in wave_roles:
                    self.assertGreaterEqual(sum(role != "SUPPORT" for role in wave_roles), 2,
                                            f"{path.stem}: support needs two non-support companions")

    def test_answers(self) -> None:
        paths = sorted((ROOT / "game_data/learning/topics").glob("*.tres"))
        self.assertTrue(paths, "No learning topics found")
        for path in paths:
            resource = TextResource.read(path)
            questions = resource.references(resource.sections[""]["questions"])
            self.assertTrue(questions, f"{path}: empty topic")
            # History is scoped by topic; the same knowledge ID may occur in another topic.
            identities: set[str] = set()
            for reference in questions:
                question = resource.resolve(reference)[1]
                identity = json.loads(question["id"])
                with self.subTest(topic=path.stem, question=identity):
                    self.assertTrue(identity.strip(), str(path))
                    self.assertNotIn(identity, identities, f"Duplicate question ID: {identity}")
                    identities.add(identity)
                    self.assertTrue(json.loads(question["text"]).strip(), identity)
                    answer = json.loads(question["correct_answer"])
                    self.assertTrue(1 <= len(answer.split()) <= 3, f"{identity}: answer must have 1–3 words: {answer}")
                    self.assertNotRegex(answer, r"[А-Яа-яЁё]|\.\.\.|…", f"{identity}: English/numeric answers must be complete")

    def test_crab_icons(self) -> None:
        from PIL import Image

        skills = (ROOT / "game_data/skill/ocean/crab.tres", ROOT / "game_data/skill/pets/pet_crab_strike.tres")
        for path in skills:
            resource = TextResource.read(path)
            texture = resource.external[resource.references(resource.sections[""]["icon_texture"])[0][1]]
            with self.subTest(icon=texture.relative_to(ROOT)):
                with Image.open(texture) as source:
                    self.assertEqual(source.format, "PNG", str(texture))
                    self.assertEqual(source.size, (512, 512), str(texture))
                    alpha = source.convert("RGBA").getchannel("A").point(lambda value: 255 if value > 127 else 0)
                bounds = alpha.getbbox()
                self.assertIsNotNone(bounds, f"{texture}: empty illustration")
                left, top, right, bottom = bounds
                self.assertLessEqual(abs(left + right - 512), 1, f"{texture}: illustration is not horizontally centered")
                self.assertLessEqual(abs(top + bottom - 512), 1, f"{texture}: illustration is not vertically centered")
                for y in range(top, bottom):
                    self.assertIsNotNone(alpha.crop((left, y, right, y + 1)).getbbox(),
                                         f"{texture}: an empty separator at row {y} splits off a foreign spritesheet fragment")

    def test_pets(self) -> None:
        from PIL import Image

        constants = (ROOT / "globals/constants.gd").read_text(encoding="utf-8")
        heights = json.loads(re.search(r"const PET_FORM_HEIGHTS: Array\[float\] = (\[[^\n]+\])", constants)[1])
        self.assertEqual(heights, [120.0, 160.0, 200.0])
        paths = sorted((ROOT / "game_data/skill/pets/content").glob("*.tres"))
        self.assertTrue(paths, "No pet Resources found")
        for path in paths:
            with self.subTest(pet=path.stem):
                resource = TextResource.read(path)
                pet = resource.sections[""]
                forms = resource.references(pet["actor"]) + resource.references(pet["upgrades"])
                self.assertEqual(len(forms), 3, str(path))
                previous_footprint, previous_area = 0.0, 0.0
                for index, reference in enumerate(forms):
                    owner, form = resource.resolve(reference)
                    texture = owner.external[owner.references(form["texture"])[0][1]]
                    with Image.open(texture) as image:
                        self.assertEqual(image.format, "PNG", str(texture))
                        alpha = image.convert("RGBA").getchannel("A").point(lambda value: 255 if value > 127 else 0)
                    bounds = alpha.getbbox()
                    self.assertIsNotNone(bounds, f"{texture}: empty silhouette")
                    scale = heights[index] / (bounds[3] - bounds[1])
                    footprint = (bounds[2] - bounds[0]) * scale * heights[index]
                    area = alpha.histogram()[255] * scale * scale
                    if index:
                        self.assertGreater(footprint, previous_footprint, f"{texture}: visible footprint did not grow")
                        self.assertGreater(area, previous_area, f"{texture}: opaque area did not grow")
                    previous_footprint, previous_area = footprint, area

        campaign = TextResource.read(ROOT / "game_data/campaign/main_campaign.tres")
        for index, zone_reference in enumerate(campaign.references(campaign.sections[""]["zones"])):
            zone_resource, zone = campaign.resolve(zone_reference)
            with self.subTest(zone=json.loads(zone["id"])):
                companions: list[str] = []
                for level_reference in zone_resource.references(zone["levels"]):
                    level_resource, level = zone_resource.resolve(level_reference)
                    if "gold_reward" not in level or level["gold_reward"] == "null":
                        continue
                    _, reward = level_resource.resolve(level_resource.references(level["gold_reward"])[0])
                    if reward.get("pet", "null") != "null":
                        companions.append(json.loads(reward["id"]))
                self.assertEqual(len(companions), 1 if index % 2 == 0 else 0,
                                 f"{zone_resource.path}: one companion on alternating islands starting with the forest; found {companions}")


if __name__ == "__main__":
    unittest.main()
