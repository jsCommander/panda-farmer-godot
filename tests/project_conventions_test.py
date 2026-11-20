"""Repository-wide checks for AGENTS.md; uses only the Python standard library."""

from __future__ import annotations

import hashlib
import re
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE_DIRS = ("autoloads", "components", "game_data", "game_kit", "globals", "levels", "scripts", "tests")
SECTIONS = ("Enums", "Constants", "Signals", "Exports", "@onready", "State", "Lifecycle", "Handlers", "Public", "Private")
LIFECYCLE = {
    "_init", "_enter_tree", "_exit_tree", "_ready", "_notification", "_process",
    "_physics_process", "_input", "_unhandled_input", "_unhandled_key_input",
    "_gui_input", "_draw", "_get_configuration_warnings", "_initialize", "_has_point",
}
DECLARATION = re.compile(r"^(?:(?:static )?(?:func|var)|const|enum|signal)\b|^@(?:onready|export\w*)\b")
SECTION_HEADER = re.compile(r"^# --- (.+) ---$")
LITERALS = re.compile(r'''\# [^\n]* | """[\s\S]*?""" | \x27\x27\x27[\s\S]*?\x27\x27\x27 | "(?:\\.|[^"\\])*" | \x27(?:\\.|[^\x27\\])*\x27''', re.VERBOSE)


def scripts() -> list[Path]:
    return sorted(path for directory in SOURCE_DIRS for path in (ROOT / directory).rglob("*.gd"))


def without_literals(source: str) -> str:
    return LITERALS.sub(lambda match: re.sub(r"[^\n]", " ", match.group()), source)


def section_for(declaration: str) -> str:
    if declaration.startswith("enum "):
        return "Enums"
    if declaration.startswith("const "):
        return "Constants"
    if declaration.startswith("signal "):
        return "Signals"
    if declaration.startswith("@export"):
        return "Exports"
    if declaration.startswith("@onready"):
        return "@onready"
    if re.match(r"(?:static )?var ", declaration):
        return "State"
    name = re.search(r"func (\w+)", declaration).group(1)
    if name in LIFECYCLE:
        return "Lifecycle"
    if name.startswith("_on_"):
        return "Handlers"
    return "Private" if name.startswith("_") else "Public"


class ProjectConventionsTest(unittest.TestCase):
    def test_documentation_layout(self) -> None:
        ignored = {".git", ".godot", "releases"}
        markdown = {
            path.relative_to(ROOT).as_posix()
            for path in ROOT.rglob("*.md")
            if path.relative_to(ROOT).parts[0] not in ignored
        }
        self.assertEqual(markdown, {
            "AGENTS.md", "README.md",
            "docs/BUSINESS_ENTITIES.ru.md", "docs/RESOURCES.ru.md",
            "docs/TESTING.ru.md",
            "tests/AGENTS.md",
            "docs/FDROID_PUBLISHING.ru.md",
        })

    def test_no_tracked_work_artifacts(self) -> None:
        tracked = subprocess.check_output(["git", "ls-files", "-z"], cwd=ROOT).decode().split("\0")
        for relative in filter(None, tracked):
            path = Path(relative)
            if not (ROOT / path).exists():
                continue
            with self.subTest(path=relative):
                self.assertNotIn(path.parts[0], {"audio_review", "releases", ".vscode"})
                self.assertNotEqual(path.name, ".DS_Store")
                self.assertFalse(path.name.endswith(("~", ".bak", ".tmp", ".log")))

    def test_section_order(self) -> None:
        for path in scripts():
            with self.subTest(path=path.relative_to(ROOT)):
                section = None
                previous = -1
                for line_number, line in enumerate(path.read_text().splitlines(), 1):
                    header = SECTION_HEADER.match(line)
                    if header:
                        section = header.group(1)
                        self.assertIn(section, SECTIONS, f"{path}:{line_number}")
                        index = SECTIONS.index(section)
                        self.assertGreater(index, previous, f"{path}:{line_number}: duplicate or out-of-order section")
                        previous = index
                    if DECLARATION.match(line):
                        self.assertEqual(section, section_for(line), f"{path}:{line_number}: missing/wrong section header")

    def test_explicit_types(self) -> None:
        for path in scripts():
            with self.subTest(path=path.relative_to(ROOT)):
                code = without_literals(path.read_text())
                self.assertIsNone(re.search(r"\b(?:var|const)\s+\w+\s*(?::=|=)", code), "Declarations need explicit types")
                for method in re.finditer(r"\bfunc(?:\s+\w+)?\s*\((.*?)\)\s*(->\s*[^\n:]+)?\s*:", code, re.DOTALL):
                    self.assertIsNotNone(method.group(2), f"Missing function/lambda return type: {method.group(0)}")
                    depth = 0
                    start = 0
                    arguments = method.group(1) + ","
                    for index, char in enumerate(arguments):
                        if char in "([{":
                            depth += 1
                        elif char in ")]}":
                            depth -= 1
                        elif char == "," and depth == 0:
                            argument = arguments[start:index].strip()
                            if argument:
                                self.assertRegex(argument, r"^\w+\s*:", f"{path}: untyped argument {argument}")
                            start = index + 1
                self.assertIsNone(re.search(r"\bfor\s+\w+\s+in\b", code), "Loop variables need explicit types")

    def test_cached_scene_references(self) -> None:
        for path in scripts():
            if path.relative_to(ROOT).parts[0] in ("tests", "scripts"):
                continue  # Tests intentionally inspect fixture internals; build scripts have no game scene.
            with self.subTest(path=path.relative_to(ROOT)):
                for line_number, line in enumerate(without_literals(path.read_text()).splitlines(), 1):
                    self.assertNotIn("$", line, f"{path}:{line_number}: use a typed @onready field with a unique name")
                    self.assertIsNone(re.search(r"\b(?:get_node(?:_or_null)?|find_child(?:ren)?)\s*\(", line),
                                      f"{path}:{line_number}: do not reach into scene internals by path/name")
                    if re.search(r"%[A-Z]\w*", line):
                        self.assertTrue(line.startswith("@onready var "), f"{path}:{line_number}: cache the reference once")

    def test_named_signal_handlers(self) -> None:
        for path in scripts():
            if path.relative_to(ROOT).parts[0] in ("tests", "scripts"):
                continue
            with self.subTest(path=path.relative_to(ROOT)):
                code = without_literals(path.read_text())
                for handler in re.findall(r"\.connect\(\s*(_\w+)", code):
                    self.assertTrue(handler.startswith("_on_"), f"{path}: signal handler {handler} must use _on_*")

    def test_scene_unique_names(self) -> None:
        scenes = sorted(scene for directory in ("components", "levels", "game_kit") for scene in (ROOT / directory).rglob("*.tscn"))

        def inherited_scene(scene: Path) -> Path | None:
            source = scene.read_text()
            root = re.search(r'^\[node [^\n]+\]', source, re.MULTILINE)
            instance = re.search(r'instance=ExtResource\("([^"]+)"\)', root.group())
            if not instance:
                return None
            resource = re.search(r'^\[ext_resource type="PackedScene" path="res://([^"]+)" id="' + re.escape(instance.group(1)) + r'"\]', source, re.MULTILINE)
            return ROOT / resource.group(1) if resource else None

        def concrete_scenes(scene: Path) -> list[Path]:
            children = [child for child in scenes if inherited_scene(child) == scene]
            return [leaf for child in children for leaf in concrete_scenes(child)] if children else [scene]

        def unique_names(scene: Path) -> set[str]:
            source = scene.read_text()
            names = {
                name for name, properties in re.findall(r'^\[node name="([^"]+)"[^\n]*\]\n([^\[]*)', source, re.MULTILINE)
                if re.search(r"^unique_name_in_owner = true$", properties, re.MULTILINE)
            }
            base = inherited_scene(scene)
            if base:
                names.update(unique_names(base))
            return names

        for scene in scenes:
            source = scene.read_text()
            for script in re.findall(r'\[ext_resource type="Script" path="res://([^"]+)"', source):
                references = set(re.findall(r"%([A-Z]\w*)", without_literals((ROOT / script).read_text())))
                # Abstract scenes such as BaseLevel get their UI contract from concrete descendants.
                for concrete in concrete_scenes(scene):
                    with self.subTest(scene=concrete.relative_to(ROOT), script=script):
                        missing = references - unique_names(concrete)
                        self.assertFalse(missing, f"{concrete}: references missing unique_name_in_owner: {missing}")

    def test_pure_globals_and_kit_boundary(self) -> None:
        for path in scripts():
            relative = path.relative_to(ROOT)
            if relative.parts[0] == "globals":
                with self.subTest(path=relative):
                    code = without_literals(path.read_text())
                    self.assertIsNone(re.search(r"\b(?:PD|SD|SB|DR|AM)\.", code),
                                      "Stateless helpers must receive inputs, not read autoload state")
                    self.assertIsNone(re.search(r"^(?:(?:static )?var |func |signal )", code, re.MULTILINE),
                                      "Stateful runtime objects belong in components, not stateless globals")
            if relative.parts[0] == "game_kit":
                with self.subTest(path=relative):
                    self.assertIsNone(re.search(r'res://(?:autoloads|components|levels|game_data|globals)/', path.read_text()),
                                      "The reusable kit must not depend on game code")

    def test_scanner_ignores_strings_and_comments(self) -> None:
        code = without_literals('var text: String = "%NotANode $NotAPath" # %NotAReference\nvar node: Button = %Button\n')
        self.assertNotIn("NotA", code)
        self.assertIn("%Button", code)
        self.assertEqual(code.count("\n"), 2)

    def test_particle_art_is_png_not_svg(self) -> None:
        directory = ROOT / "assets/battle/effects/particles"
        expected = {name + ".png" for name in (
            "flame", "ember", "smoke", "impact", "poison_drop", "poison_bubble", "toxic_puff", "thorn",
            "ice_shard", "snowflake", "frost_puff", "lightning", "heal_sparkle", "heal_leaf", "drain_mote", "speed_streak",
        )}
        self.assertEqual({path.name for path in directory.glob("*.png")}, expected)
        self.assertEqual(list(directory.rglob("*.svg")), [], "Particle art must be generated PNG, never SVG")
        for path in directory.glob("*.png"):
            with self.subTest(particle=path.name):
                self.assertEqual(path.read_bytes()[:8], b"\x89PNG\r\n\x1a\n")
        for name in ("skill_effect.gd", "combat_effect.gd", "ailment_effect.gd"):
            source = (ROOT / "components/effects" / name).read_text()
            self.assertNotRegex(source, r"\bdraw_(?:circle|arc|line|polyline|colored_polygon)\(",
                                "Use generated particle textures, not substitute primitive artwork")

    def test_forest_boss_uses_generated_png_poses(self) -> None:
        expected = {
            "phase_1.png": "af11741a68e7027ff3f105b2434ad7e34e68d9e7e231d021a7901cfa886fa1fd",
            "phase_1_weakened.png": "b6a89ac48924a272e81afc8db53f01ac064357559b5d22003913538374c89ddd",
            "phase_2.png": "f0e53fadad894d59f7f6b32c61c537cd30dbae3f136f2b558943b1ca6b4dbf52",
            "phase_2_weakened.png": "46faf2330cca57845078bae24b1bb0435b60eab56a9ffa51459b61043aacdc8d",
            "phase_3.png": "87de8da84582b85d32d99be7ef5e50a2e52789f8e22b461aa195e42205581bed",
            "phase_3_weakened.png": "0563bf27e9a919a20ef3740e8cdb68612b6facaa745d29ef7d00886e7255dc3b",
        }
        directory = ROOT / "assets/battle/bosses/forest"
        self.assertEqual({path.name for path in directory.glob("*.png")}, set(expected))
        self.assertEqual(list(directory.rglob("*.svg")), [])
        self.assertEqual(len(expected), 6)
        for name, digest in expected.items():
            path = directory / name
            with self.subTest(pose=path.name):
                self.assertEqual(path.read_bytes()[:8], b"\x89PNG\r\n\x1a\n")
                self.assertEqual(hashlib.sha256(path.read_bytes()).hexdigest(), digest)
        effect = (ROOT / "components/effects/boss_phase_effect.gd").read_text()
        self.assertNotIn("BattleParticleArt.IMPACT", effect,
                         "Boss transformations use an organic aura, never a blown-up impact particle")
        self.assertLessEqual(set(re.findall(r"BattleParticleArt\.([A-Z_]+)", effect)), {"HEAL_LEAF", "THORN"},
                             "Treant transformation and summoning particles must be natural leaves/thorns only")

    def test_ui_icons_are_png_not_svg(self) -> None:
        icon_directory = ROOT / "assets/battle/icons"
        self.assertEqual(list(icon_directory.rglob("*.svg")), [], "Generate missing UI icons with scripts/art/openai_image.py")
        for path in icon_directory.rglob("*.png"):
            with self.subTest(icon=path.relative_to(ROOT)):
                self.assertEqual(path.read_bytes()[:8], b"\x89PNG\r\n\x1a\n", "Icons must be real PNG files, not renamed SVGs")
        for directory in SOURCE_DIRS:
            for path in (ROOT / directory).rglob("*"):
                if path.suffix not in (".gd", ".tscn", ".tres"):
                    continue
                for icon in re.findall(r'res://assets/battle/icons/[^"\s]+', path.read_text()):
                    with self.subTest(source=path.relative_to(ROOT), icon=icon):
                        self.assertTrue(icon.endswith(".png"), "Gameplay/UI icons must use generated PNG artwork")
                        self.assertTrue((ROOT / icon.removeprefix("res://")).is_file(), "Referenced icon must exist")


if __name__ == "__main__":
    print(f"Checking project conventions across {len(scripts())} GDScript files", flush=True)
    unittest.main()
