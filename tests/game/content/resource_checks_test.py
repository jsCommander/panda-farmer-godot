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
            elif header == "resource" or header.startswith("sub_resource ") \
                    or (header.startswith("node ") and "parent" not in attributes):
                key = attributes["id"] if header.startswith("sub_resource ") else ""
                sections[key] = dict(re.findall(r'(?m)^(\w+) = ("(?:\\.|[^"\\])*"|[^\n]*)', body))
        if "" not in sections:
            raise ValueError(f"{path}: missing Resource or scene root")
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

    def battle_content(self) -> TextResource:
        return self.resolve(self.references(self.sections[""]["battle"])[0])[0]


class ResourceChecksTest(unittest.TestCase):
    def test_palette(self) -> None:
        from PIL import Image, ImageChops

        images = ROOT / "assets/images"
        palette = (images / "raw/krita/palettes/Panda.gpl").read_text().splitlines()
        colors = {tuple(map(int, row.split()[:3])) for row in palette if row[:1].isdigit()}
        self.assertTrue(colors)
        for path in images.rglob("*.png"):
            relative = path.relative_to(images)
            # The original app icons and the composited splash are platform assets.
            if (relative.parts[0] == "raw" or relative.parts[:2] == ("application", "icons")
                    or relative.as_posix() == "application/boot_splash.png"):
                continue
            with self.subTest(asset=relative.as_posix()), Image.open(path) as source:
                # Sample the inside of opaque fills, keeping antialiased edges out.
                rgba = source.convert("RGBA")
                mask = rgba.getchannel("A").point([0] * 255 + [255])
                for dx, dy in ((1, 0), (0, 1)):
                    delta = ImageChops.difference(rgba, ImageChops.offset(rgba, dx, dy))
                    r, g, b, a = delta.split()
                    changed = ImageChops.lighter(ImageChops.lighter(r, g), ImageChops.lighter(b, a))
                    mask = ImageChops.subtract(mask, ImageChops.lighter(changed, ImageChops.offset(changed, -dx, -dy)))
                inside = mask.point([0] * 255 + [255])
                fills = Image.new("RGB", rgba.size, min(colors))
                fills.paste(rgba, mask=inside)
                samples = fills.getcolors(65536)
                self.assertIsNotNone(samples, "Too many flat colours")
                outside = {rgb for _, rgb in samples if rgb not in colors}
                self.assertFalse(outside, f"Fill outside Panda.gpl: {sorted(outside)[:5]}")

    def test_backgrounds(self) -> None:
        from PIL import Image
        from .background_art import CLEAR_RECT, REFERENCE_SIZE, measure, report

        backgrounds: dict[Path, list[str]] = {}
        for path in sorted((ROOT / "game_data/campaign/levels").glob("*.tres")):
            resource = TextResource.read(path).battle_content()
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
                resource = TextResource.read(path)
                for target in resource.external.values():
                    self.assertTrue(target.is_file(), f"{path.relative_to(ROOT)}: missing {target.relative_to(ROOT)}")
                for section in resource.sections.values():
                    for field, literal in section.items():
                        if field.endswith("_path"):
                            target = json.loads(literal)
                            if target:
                                self.assertTrue(target.startswith("res://"), f"{field}: {target}")
                                self.assertTrue((ROOT / target.removeprefix("res://")).is_file(), f"{field}: {target}")
        keeper = TextResource.read(ROOT / "game_data/campaign/time_library_keeper.tres").battle_content()
        self.assertEqual(len(keeper.references(keeper.sections[""]["waves"])), 3)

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

        campaign = TextResource.read(ROOT / "game_data/campaign/main_campaign.tres")
        for zone_reference in campaign.references(campaign.sections[""]["zones"]):
            zone_resource, zone = campaign.resolve(zone_reference)
            for level_reference in zone_resource.references(zone["levels"]):
                level_resource, level = zone_resource.resolve(level_reference)
                with self.subTest(level=level_resource.path.stem):
                    battle = level_resource.battle_content()
                    waves = [battle.resolve(ref) for ref in battle.references(battle.sections[""]["waves"])]
                    is_boss = level.get("is_boss") == "true"
                    self.assertEqual(len(waves), 3 if is_boss else 1)
                    for resource, wave in waves:
                        enemies = [resource.resolve(ref)[1] for ref in resource.references(wave["enemies"])]
                        self.assertEqual(any(roles[int(e.get("role", "0"))] == "BOSS" for e in enemies), is_boss)

    def test_player_text(self) -> None:
        author_notes = re.compile(
            r"новых (?:грузинских )?слов и форм здесь нет"
            r"|контекст задачи|требования задачи|по тз|\bTODO\b|\bplaceholder\b",
            re.IGNORECASE,
        )
        for path in sorted((ROOT / "game_data").rglob("*.tres")):
            for section, fields in TextResource.read(path).sections.items():
                for field in ("title", "display_name", "description", "instruction", "text"):
                    if field in fields:
                        with self.subTest(resource=path.relative_to(ROOT), section=section, field=field):
                            self.assertNotRegex(json.loads(fields[field]), author_notes,
                                                "Player-facing text must not contain authoring notes")

    def test_answers(self) -> None:
        from .authored_data import catalog, enum

        allowed_tags = enum("LearningTag")
        paths = [entry.resource.path for entry in catalog("learning", "learning_topic.gd")]
        catalog_ids = {TextResource.read(path).sections[""]["id"] for path in paths}
        self.assertTrue(paths, "No learning topics found")
        for path in paths:
            resource = TextResource.read(path)
            topic = resource.sections[""]
            for field in ("id", "title", "description", "instruction"):
                self.assertTrue(json.loads(topic[field]).strip(), f"{path}: empty {field}")
            tags = [int(value) for value in re.findall(r"\d+", topic.get("tags", ""))]
            self.assertTrue(tags and set(tags) <= set(allowed_tags.values()), f"{path}: missing or invalid tags")
            self.assertEqual(len(tags), len(set(tags)), f"{path}: duplicate tags")
            questions = resource.references(topic["questions"])
            self.assertGreaterEqual(len(questions), 3, f"{path}: insufficient questions")
            # A knowledge ID may recur across topics; each course owns its history.
            identities: set[str] = set()
            texts: set[str] = set()
            answers: set[str] = set()
            for reference in questions:
                question = resource.resolve(reference)[1]
                identity = json.loads(question["id"])
                with self.subTest(topic=path.stem, question=identity):
                    self.assertTrue(identity.strip(), str(path))
                    self.assertNotIn(identity, identities, f"Duplicate question ID: {identity}")
                    identities.add(identity)
                    text = json.loads(question["text"]).strip()
                    self.assertTrue(text, identity)
                    self.assertNotIn(text.lower(), texts, f"{identity}: repeated question text")
                    texts.add(text.lower())
                    if allowed_tags["WORDS_IN_CONTEXT"] in tags:
                        self.assertNotRegex(text, "[A-Za-zა-ჰ]", f"{identity}: context prompt must be Russian")
                    answer = json.loads(question["correct_answer"])
                    answers.add(answer.strip().lower())
                    self.assertTrue(1 <= len(answer.split()) <= 3, f"{identity}: answer must have 1–3 words: {answer}")
                    self.assertNotRegex(answer, r"[А-Яа-яЁё]|\.\.\.|…", f"{identity}: course-language/numeric answers must be complete")
                    if allowed_tags["GEORGIAN"] in tags:
                        self.assertRegex(answer, r"[ა-ჰ]", f"{identity}: Georgian answers must use Georgian letters")
                        self.assertNotRegex(answer, r"[A-Za-z]", f"{identity}: Georgian answers cannot fall back to English")
            self.assertGreaterEqual(len(answers), 3, f"{path}: need three distinct answer choices")

        campaign = TextResource.read(ROOT / "game_data/campaign/main_campaign.tres")
        slots: dict[str, dict[str, str]] = {}
        for zone_reference in campaign.references(campaign.sections[""]["zones"]):
            zone_resource, zone = campaign.resolve(zone_reference)
            for level_reference in zone_resource.references(zone["levels"]):
                level_resource, level = zone_resource.resolve(level_reference)
                if level.get("is_boss") == "true":
                    continue
                _, topic = level_resource.resolve(level_resource.references(level["topic"])[0])
                identity = json.loads(topic["id"])
                slots[identity] = topic
        course_ids: set[str] = set()
        for entry in catalog("learning", "learning_course.gd"):
            path = entry.resource.path
            resource = TextResource.read(path)
            course = resource.sections[""]
            identity = json.loads(course["id"])
            self.assertNotIn(identity, course_ids, f"{path}: duplicate course identity")
            course_ids.add(identity)
            self.assertTrue(json.loads(course["title"]).strip(), f"{path}: course needs a visible name")
            self.assertIn("answer_font", course, f"{path}: course needs an explicit font for answer text")
            self.assertEqual(len(resource.references(course["answer_font"])), 1,
                             f"{path}: course needs one font Resource for answer text")
            bindings = re.findall(r'"([^"\n]+)": (ExtResource|SubResource)\("([^"\n]+)"\)', path.read_text(encoding="utf-8"))
            bound: set[str] = set()
            expected = set(slots) | {f"{identity}_library_{tier}" for tier in range(1, 4)}
            for slot, kind, reference in bindings:
                self.assertIn(slot, expected, f"{path}: unknown lesson slot {slot}")
                self.assertNotIn(slot, bound, f"{path}: repeated lesson binding {slot}")
                bound.add(slot)
                topic_resource, topic = resource.resolve((kind, reference))
                self.assertIn(topic["id"], catalog_ids,
                              f"{path}: bound topic must belong to the learning catalog")
                self.assertTrue(topic_resource.path.is_relative_to(path.parent / "topics"),
                                f"{path}: all learning content belongs beside its course")
                tags = {int(value) for value in re.findall(r"\d+", topic["tags"])}
                if identity == "ka":
                    self.assertFalse(tags & {allowed_tags["MATH"], allowed_tags["COUNTING"]},
                                     f"{path}: Georgian lessons must teach language, not arithmetic")
                if allowed_tags["MATH"] not in tags:
                    language_tag = {"en": "ENGLISH", "ka": "GEORGIAN"}[identity]
                    self.assertIn(allowed_tags[language_tag], tags, f"{path}: {slot} uses the wrong language")
                    self.assertNotIn(allowed_tags["ENGLISH" if identity == "ka" else "GEORGIAN"], tags,
                                     f"{path}: {slot} mixes learning languages")
                    if identity == "ka":
                        for question_reference in topic_resource.references(topic["questions"]):
                            question = topic_resource.resolve(question_reference)[1]
                            self.assertNotIn("английск", json.loads(question["text"]).lower(),
                                             f"{path}: {slot} still asks for an English word")
            self.assertEqual(bound, expected, f"{path}: each course needs all island and Library lessons")
        self.assertIn("en", course_ids, "Existing saves need the original English course")
        self.assertIn("ka", course_ids, "The Georgian course must be available")

    def test_georgian_progression(self) -> None:
        self._check_word_progression("ka")

    def test_english_progression(self) -> None:
        self._check_word_progression("en")

    def _check_word_progression(self, language: str) -> None:
        from .authored_data import Content, catalog, enum

        tags: dict[str, int] = enum("LearningTag")
        course: TextResource = next(
            entry.resource for entry in catalog("learning", "learning_course.gd") if entry.identity == language)
        bindings: dict[str, Content] = {
            slot: Content(*course.resolve((kind, reference)))
            for slot, kind, reference in re.findall(
                r'"([^"\n]+)": (ExtResource|SubResource)\("([^"\n]+)"\)',
                course.path.read_text(encoding="utf-8"))
        }
        vocabulary: set[str] = set()
        nouns: set[str] = set()
        adjectives: set[str] = set()
        voices: dict[str, Path] = {}
        knowledge: dict[str, tuple[str, str]] = {}
        campaign: Content = Content.read(ROOT / "game_data/campaign/main_campaign.tres")
        for zone_index, zone in enumerate(campaign.entries("zones")):
            for level in zone.entries("levels"):
                if level.value("is_boss", False):
                    continue
                topic: Content = bindings[level.one("topic").identity]
                topic_tags: set[int] = {
                    int(value) for value in re.findall(r"\d+", topic.fields["tags"])
                }
                introductory: bool = bool(topic_tags & {tags["NOUNS"], tags["ADJECTIVES"], tags["VERBS"]})
                mathematical: bool = tags["MATH"] in topic_tags
                combination: bool = not introductory and not topic_tags & {
                    tags["QUIZ"], tags["WORDS_IN_CONTEXT"], tags["REVIEW"]
                }
                new_words: set[str] = set()
                for entry in topic.entries("questions"):
                    answer: str = entry.value("correct_answer")
                    words: list[str] = answer.split()
                    with self.subTest(course=language, zone=zone.identity, lesson=topic.identity, question=entry.identity):
                        if introductory or zone_index == 0:
                            self.assertEqual(len(words), 1,
                                             "Introduce words separately; the first island has no combinations")
                        if introductory:
                            new_words.add(answer)
                        elif not mathematical:
                            self.assertFalse(set(words) - vocabulary,
                                             f"{entry.identity}: practice uses words/forms not introduced earlier: "
                                             f"{set(words) - vocabulary}")
                            if combination:
                                self.assertEqual(len(words), 2, "Combine one familiar adjective and one familiar noun")
                                self.assertIn(words[0], adjectives, "Introduce the adjective before combining it")
                                self.assertIn(words[1], nouns, "Introduce the noun before combining it")
                            else:
                                self.assertEqual(len(words), 1, "Quizzes and gaps reinforce individual familiar words")
                        pronunciation: Path = entry.resource.external[
                            entry.resource.references(entry.fields["pronunciation"])[0][1]]
                        self.assertTrue(pronunciation.is_file(), f"{entry.identity}: missing pronunciation")
                        self.assertRegex(pronunciation.stem, "^" + language + r"_[a-z]+(?:_[a-z]+)*$",
                                         "Pronunciation filenames start with the language and describe the spoken word")
                        self.assertEqual(voices.setdefault(answer, pronunciation), pronunciation,
                                         "The same spoken answer reuses one recording")
                        meaning: tuple[str, str] = (entry.value("text"), answer)
                        self.assertEqual(knowledge.setdefault(entry.identity, meaning), meaning,
                                         "A knowledge ID cannot inherit history from a different task")
                self.assertLessEqual(len(new_words - vocabulary), 8,
                                     f"{topic.identity}: introduce at most eight new words in one lesson")
                vocabulary.update(new_words)
                if tags["NOUNS"] in topic_tags:
                    nouns.update(new_words)
                if tags["ADJECTIVES"] in topic_tags:
                    adjectives.update(new_words)

    def test_pets(self) -> None:
        from PIL import Image

        paths = sorted((ROOT / "game_data/skill/pets/content").glob("*.tres"))
        self.assertTrue(paths, "No pet Resources found")
        for path in paths:
            with self.subTest(pet=path.stem):
                resource = TextResource.read(path)
                pet = resource.sections[""]
                forms = resource.references(pet["actor"])
                self.assertEqual(len(forms), 1, str(path))
                for reference in forms:
                    owner, form = resource.resolve(reference)
                    texture = owner.external[owner.references(form["texture"])[0][1]]
                    with Image.open(texture) as image:
                        self.assertEqual(image.format, "PNG", str(texture))
                        alpha = image.convert("RGBA").getchannel("A").point(lambda value: 255 if value > 127 else 0)
                    bounds = alpha.getbbox()
                    self.assertIsNotNone(bounds, f"{texture}: empty silhouette")

        campaign = TextResource.read(ROOT / "game_data/campaign/main_campaign.tres")
        for index, zone_reference in enumerate(campaign.references(campaign.sections[""]["zones"])):
            zone_resource, zone = campaign.resolve(zone_reference)
            with self.subTest(zone=json.loads(zone["id"])):
                companions: list[str] = []
                for level_reference in zone_resource.references(zone["levels"]):
                    level_resource, level = zone_resource.resolve(level_reference)
                    if "reward" not in level:
                        continue
                    _, reward = level_resource.resolve(level_resource.references(level["reward"])[0])
                    if "pet" in reward:
                        companions.append(json.loads(reward["id"]))
                self.assertEqual(len(companions), 1 if index % 2 == 0 else 0,
                                 f"{zone_resource.path}: one companion on alternating islands starting with the forest; found {companions}")


if __name__ == "__main__":
    unittest.main()
