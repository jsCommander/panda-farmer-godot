"""Validate authored Resource fields and source PNGs without loading a game."""

import json
import re
import unittest
from decimal import Decimal
from pathlib import Path

from PIL import Image, ImageChops

from .authored_data import Content, catalog, constant, enum, pet_action_ids
from .resource_checks_test import ROOT, TextResource

FLIGHT_SCENES = ("projectile_particles.tscn", "lightning_particles.tscn",
                 "arc_particles.tscn", "air_drop_particles.tscn")


class CatalogTest(unittest.TestCase):
    def test_island_guides_and_dialogue(self) -> None:
        campaign = ROOT / "game_data/campaign"
        for path in [*(campaign / "zones").glob("*.tres"), campaign / "time_library.tres"]:
            with self.subTest(island=path.stem):
                zone = Content.read(path)
                refs = zone.resource.references(zone.fields.get("guide", ""))
                self.assertEqual(len(refs), 1, "Assign a guide texture to the island")
                texture = zone.resource.external[refs[0][1]]
                with Image.open(texture) as image:
                    image.verify()
                for field in ("guide_name", "opening", "request", "ending"):
                    self.assertTrue(zone.value(field, "").strip(), field)

    def test_island_recipes_cover_craftable_content_once(self) -> None:
        source = (ROOT / "globals/crafting.gd").read_text()
        zones = {p.stem for p in (ROOT / "game_data/campaign/zones").glob("*.tres")} | {"time_library"}
        starters = {"mage_fireball", "common_heal"}
        for key, domain in (("ITEMS", "item"), ("SKILLS", "skill")):
            block = source.split(f"const {key}:", 1)[1].split("= ", 1)[1].split("\n}", 1)[0]
            shops = json.loads(block.rstrip(",") + "}")
            self.assertEqual(set(shops), zones)
            expected = {entry.identity for entry in catalog(domain, f"{domain}_data.gd")
                        if domain == "item" or "slot" in entry.fields} - starters
            listed = [key for group in shops.values() for key in group]
            if domain == "skill":
                legacy = json.loads(source.split("const LEGACY:", 1)[1].split("= ", 1)[1].split("\n}", 1)[0].rstrip(",") + "}")
                self.assertLessEqual(set(legacy), zones)
                cards = {entry.identity: entry for entry in catalog("skill", "skill_data.gd")
                         if entry.identity in starters or entry.identity in listed}
                spells = [card for card in cards.values() if not card.one("pet")]
                self.assertEqual(len(spells), 12)
                self.assertEqual({card.value("element") for card in spells}, set(enum("Element").values()))
                listed.extend(key for group in legacy.values() for key in group)
            self.assertCountEqual(listed, expected)

    def test_campaign_music_is_loadable_and_loops(self) -> None:
        for path in (ROOT / "game_data/campaign").rglob("*.tres"):
            text = path.read_text()
            if 'script_class="CampaignLevelData"' not in text:
                continue
            with self.subTest(resource=path.name):
                track = Content.read(path).asset("battle_music")
                self.assertRegex(track, r"^res://assets/audio/music/[^/]+\.ogg$")
                audio = ROOT / track.removeprefix("res://")
                with audio.open("rb") as stream:
                    self.assertEqual(stream.read(4), b"OggS")
                settings = audio.with_suffix(".ogg.import").read_text()
                self.assertIn(f'source_file="{track}"', settings)
                self.assertIn("loop=true", settings)

    def test_resource_identity_and_required_fields(self) -> None:
        skill_fields = {"script", "id"} | set(re.findall(
            r"(?m)^@export[^\n]*\bvar (\w+):", (ROOT / "game_data/skill/skill_data.gd").read_text()))
        domains = (("skill", "skill_data.gd"), ("skill_effect", "skill_effect_data.gd"),
                   ("item", "item_data.gd"), ("enemy", "enemy_data.gd"))
        for domain, schema in domains:
            identities: set[str] = set()
            for entry in catalog(domain, schema):
                with self.subTest(resource=str(entry.resource.path.relative_to(ROOT))):
                    self.assertTrue(entry.identity.strip())
                    self.assertNotIn(entry.identity, identities)
                    identities.add(entry.identity)
                    self.assertTrue(entry.value("display_name", "").strip())
                    if domain != "skill_effect":
                        self.assertTrue(entry.value("description", "").strip())
                    if domain in ("skill", "item"):
                        self.assertIn(entry.value("rarity"), enum("Rarity").values())
                        archetypes = [int(value) for value in re.findall(r"\d+", entry.fields.get("archetypes", ""))]
                        self.assertEqual(len(archetypes), len(set(archetypes)), entry.identity)
                        self.assertTrue(set(archetypes) <= set(enum("BuildArchetype").values()), entry.identity)
                        if domain == "item" or entry.one("slot") is not None or entry.value("ordinary_attack", False):
                            self.assertTrue(archetypes, entry.identity)
                    if domain == "item":
                        self.assertTrue(entry.asset("texture").endswith(".png"))
                    if domain == "enemy":
                        self.assertIn(entry.value("role"), enum("EnemyRole").values())
                        self.assertGreaterEqual(entry.value("money_reward", 3), 0)
                        self.assertEqual(len(entry.entries("skills")), 1)
                        self.assertTrue(entry.asset("texture").endswith(".png"))
                        parts = entry.one("body_parts")
                        self.assertIsNotNone(parts, entry.identity)
                        self.assertTrue(entry.asset("body_parts").endswith(".tres"))
                        self.assertTrue(entry.asset("rig_scene").endswith(".tscn"), entry.identity)
                        self.assertTrue(parts.asset("motion").endswith(".tres"))
                        self.assertNotIn("defeated_texture", entry.fields)
                        self.assertNotIn("defeated_scale", entry.fields)
                        if not parts.value("full_canvas", False):
                            continue
                        self.assertNotEqual(entry.value("role"), enum("EnemyRole")["BOSS"])
                        layers = set()
                        for layer in ("body", "top", "eyes", "pupils", "mouth",
                                      "near_arm", "far_arm", "near_leg", "far_leg"):
                            path = (parts.one(layer).asset("texture") if layer in ("top", "near_arm", "far_arm", "near_leg", "far_leg")
                                    else parts.asset(layer + "_texture"))
                            self.assertTrue(path.endswith(".png"))
                            self.assertNotEqual(path, entry.asset("texture"))
                            self.assertNotIn(path, layers, entry.identity)
                            layers.add(path)
                            with Image.open(ROOT / path.removeprefix("res://")) as image:
                                self.assertEqual(image.size, (512, 512), path)
                                bounds = image.getchannel("A").getbbox()
                                self.assertIsNotNone(bounds, path)
                                self.assertGreaterEqual(bounds[0], 3, path)
                                self.assertLessEqual(bounds[2], 509, path)
                                self.assertGreaterEqual(bounds[1], 72, path)
                                self.assertLessEqual(bounds[3], 440, path)
                        for field in ("near_arm", "far_arm", "near_leg", "far_leg", "top",
                                      "far_eye", "near_eye", "lid_color", "mouth"):
                            self.assertIn(field, parts.fields)
                    if domain == "item":
                        self.assertIn(entry.value("slot"), enum("EquipmentSlotKind").values())
                        for stat in constant("ITEM_STAT_PRICES"):
                            self.assertGreaterEqual(entry.value(stat), 0)
                    if domain == "skill":
                        self.assertFalse(set(entry.fields) - skill_fields, "Unknown skill fields")
                        self.assertTrue(entry.entries("effects") or entry.one("pet") is not None)
                        self.assertTrue(entry.asset("icon_texture").endswith(".png"))
        for aura in catalog("cosmetic", "aura_data.gd"):
            with self.subTest(aura=str(aura.resource.path.relative_to(ROOT))):
                self.assertTrue(aura.resource.references(aura.fields["texture"]))

    def _rigged_actors(self):
        yield from catalog("enemy", "enemy_data.gd")
        for pet in catalog("skill", "pet_data.gd"):
            yield pet.one("actor")

    def test_enemy_motion_targets_the_selected_skeleton(self) -> None:
        for enemy in self._rigged_actors():
            parts = enemy.one("body_parts")
            with self.subTest(enemy=enemy.identity):
                scene = enemy.asset("rig_scene")
                tree = (ROOT / scene.removeprefix("res://")).read_text()
                kind = Path(scene).stem.removesuffix("_rig")
                self.assertEqual(parts.schema, kind + "_parts.gd")
                self.assertIn("preview_parts = ExtResource(", tree)
                self.assertIn("libraries = ", tree)
                nodes = {f"{parent}/{name}".removeprefix("./") for name, parent in
                         re.findall(r'^\[node name="([^"]+)"[^\n]*? parent="([^"]+)"', tree, re.M)}
                motion = parts.asset("motion")
                clip = (ROOT / motion.removeprefix("res://")).read_text()
                for action in ("idle", "attack", "cast", "fright", "flee"):
                    self.assertIn(f'&"{action}":', clip)
                targets = set(re.findall(r'/path = NodePath\("(Skeleton/[^":]+)', clip))
                self.assertTrue(targets)
                self.assertFalse(targets - nodes, targets - nodes)
                self.assertTrue(any(path.endswith("/Eyes") for path in targets))
                for key, value in parts.fields.items():
                    if not value.startswith("SubResource("):
                        continue
                    limb = parts.one(key)
                    name = "".join(word.title() for word in key.split("_"))
                    self.assertIn("Skeleton/" + name + "Art", nodes)
                    self.assertTrue(any(path.endswith("/" + name) for path in targets), name)
                    self.assertIn("pivot", limb.fields)
                    def numbers(field):
                        return [float(x) for x in limb.fields[field].split("(", 1)[1][:-1].split(",")]
                    weights = numbers("weights")
                    self.assertGreater(max(weights), 0)
                    self.assertGreaterEqual(len(weights), 4)
                    self.assertEqual(len(numbers("vertices")), 2 * len(weights))
                    self.assertEqual(len(numbers("uv")), 2 * len(weights))
                    end = [0] * len(weights)
                    if name in ("NearLeg", "FarLeg", "LeftTentacle", "RightTentacle", "Tail"):
                        self.assertIn("end", limb.fields)
                        end = numbers("end_weights")
                    for row in zip(weights, numbers("body_weights"), end, strict=True):
                        self.assertAlmostEqual(sum(row), 1.0, places=5)

    def test_cropped_rest_pose_preserves_visible_artwork_and_frame(self) -> None:
        libraries = {True: set(), False: set()}
        for enemy in self._rigged_actors():
            parts = enemy.one("body_parts")
            if parts.value("full_canvas", False):
                continue
            with self.subTest(enemy=enemy.identity):
                boss = enemy.value("role") == enum("EnemyRole")["BOSS"]
                libraries[boss].add(parts.asset("motion"))
                with Image.open(ROOT / enemy.asset("texture").removeprefix("res://")) as image:
                    original = image.convert("RGBA")
                pose = Image.new("RGBA", original.size)
                self.assertEqual("near_leg" in parts.fields, "far_leg" in parts.fields)
                if parts.asset("eyes_texture"):
                    self.assertIn("lid_color", parts.fields)
                    regions = parts.fields["eye_regions"].removeprefix("PackedVector4Array(").removesuffix(")")
                    coords = [float(value) for value in regions.split(",")]
                    self.assertIn(len(coords), (4, 8, 12, 16))
                    self.assertTrue(all(size > 0 for size in coords[2::4] + coords[3::4]))
                if parts.asset("pupils_texture"):
                    self.assertTrue(parts.asset("eyes_texture"))
                layers = [(parts, "body")]
                layers.extend((parts.one(k), "") for k, v in parts.fields.items() if v.startswith("SubResource("))
                layers.extend((parts, k) for k in ("mouth", "eyes", "pupils"))
                for layer_data, key in layers:
                    prefix = key + "_" if key else ""
                    path = layer_data.asset(prefix + "texture")
                    if key in ("mouth", "eyes", "pupils") and not path:
                        continue
                    self.assertTrue(path.endswith(".png"))
                    self.assertNotEqual(path, enemy.asset("texture"))
                    offset = layer_data.fields[prefix + "offset" if key else "vertices"]
                    x, y = (int(float(v)) for v in offset.split("(", 1)[1][:-1].split(",")[:2])
                    with Image.open(ROOT / path.removeprefix("res://")) as layer:
                        self.assertIsNotNone(layer.getchannel("A").getbbox())
                        pose.alpha_composite(layer.convert("RGBA"), (x + pose.width // 2, y + pose.height))
                self.assertEqual(pose.getchannel("A").tobytes(), original.getchannel("A").tobytes())
                difference = ImageChops.difference(original, pose).convert("RGB")
                difference.paste((0, 0, 0), mask=original.getchannel("A").point(lambda a: 255 if a == 0 else 0))
                self.assertIsNone(difference.getbbox(), enemy.identity)
        self.assertTrue(libraries[True].isdisjoint(libraries[False]))

    def test_elements(self) -> None:
        elements = enum("Element")
        kinds = enum("Kind", "game_data/skill_effect/skill_effect_data.gd")
        for skill in catalog("skill", "skill_data.gd"):
            with self.subTest(skill=skill.identity):
                element = skill.value("element", None)
                self.assertIn(element, elements.values())
                if skill.one("pet"):
                    self.assertEqual(element, skill.one("pet").one("actor").one("skills").value("element"))
                for effect in skill.entries("effects"):
                    for kind, school in (("HEAL", "WATER"), ("BURN", "FIRE"), ("FROST", "ICE"),
                                         ("VULNERABILITY", "POISON")):
                        if effect.value("kind") == kinds[kind]:
                            self.assertEqual(element, elements[school])
                if skill.value("elemental_hit", False):
                    self.assertIn(kinds["DAMAGE"], [e.value("kind") for e in skill.entries("effects")])
                    if skill.asset("cast_scene").endswith(FLIGHT_SCENES):
                        self.assertTrue(skill.asset("cast_texture"))

    def test_enemy_spell_presentation(self) -> None:
        cast = enum("Motion", "game_data/skill/skill_data.gd")["CAST"]
        damage = enum("Kind", "game_data/skill_effect/skill_effect_data.gd")["DAMAGE"]
        for enemy in catalog("enemy", "enemy_data.gd"):
            skill = enemy.one("skills")
            with self.subTest(enemy=enemy.identity):
                if not skill.value("ranged", False):
                    self.assertNotEqual(skill.value("motion"), cast)
                    continue
                self.assertEqual(skill.value("motion"), cast)
                if any(effect.value("kind", damage) == damage for effect in skill.entries("effects")):
                    self.assertTrue(skill.asset("cast_scene").endswith(FLIGHT_SCENES))
                    self.assertTrue(skill.asset("cast_texture"))

    def test_ranged_player_and_companion_damage_has_flight(self) -> None:
        pets = pet_action_ids()
        damage = enum("Kind", "game_data/skill_effect/skill_effect_data.gd")["DAMAGE"]
        for skill in catalog("skill", "skill_data.gd"):
            if skill.identity in pets:
                self.assertEqual(skill.value("motion"), enum("Motion", "game_data/skill/skill_data.gd")["CAST"], skill.identity)
            elif skill.one("slot") is None and not (skill.value("ordinary_attack", False) and skill.value("ranged", False)):
                continue
            if any(effect.value("kind", damage) == damage for effect in skill.entries("effects")):
                self.assertTrue(skill.asset("cast_scene").endswith(FLIGHT_SCENES), skill.identity)
                self.assertTrue(skill.asset("cast_texture"), skill.identity)

    def test_character_stats_and_starting_slots(self) -> None:
        player = Content.read(ROOT / "game_data/player/player.tres")
        characters = [player] + catalog("enemy", "enemy_data.gd")
        for pet in catalog("skill", "pet_data.gd"):
            characters.extend(pet.entries("actor"))
        for character in characters:
            with self.subTest(character=character.identity):
                self.assertGreater(character.value("max_health", 1), 0)
                self.assertGreater(character.value("strength", 1), 0)
                self.assertGreaterEqual(character.value("magic", 1), 0)
                self.assertGreaterEqual(character.value("physical_defense"), 0)
                self.assertGreaterEqual(character.value("magic_defense"), 0)
        self.assertGreaterEqual(player.value("money"), 0)
        self.assertEqual([slot.identity for slot in player.entries("skill_slots")],
                         ["card_1", "card_2", "card_3", "card_4", "pet"])
        for field in ("equipment_slots", "skill_slots"):
            seen: set[str] = set()
            for slot in player.entries(field):
                with self.subTest(slot=slot.identity):
                    self.assertTrue(slot.identity.strip())
                    self.assertNotIn(slot.identity, seen)
                    seen.add(slot.identity)
                    if field == "equipment_slots":
                        self.assertIn(slot.value("kind"), enum("EquipmentSlotKind").values())
                        continue
                    self.assertIn(slot.value("kind"), enum("SkillKind").values())
                    self.assertGreater(slot.value("threshold", 1), 0)
                    skill = slot.one("skill")
                    if skill is not None:
                        self.assertFalse(skill.value("ordinary_attack", False))
                        self.assertIsNotNone(skill.one("slot"))
                        self.assertEqual(skill.one("slot").value("kind"), slot.value("kind"))

    def test_skill_categories_and_pet_forms(self) -> None:
        kinds = enum("SkillKind")
        effect_script = "game_data/skill_effect/skill_effect_data.gd"
        effect_kinds = enum("Kind", effect_script)
        targets = enum("Target", effect_script)
        mass_targets = {targets["ALL_OPPONENTS"], targets["ALL_ALLIES"]}
        damage_kinds = {effect_kinds[name] for name in ("DAMAGE", "POISON", "BURN", "REFLECT")}
        for skill in catalog("skill", "skill_data.gd"):
            with self.subTest(skill=skill.identity):
                slot = skill.one("slot")
                effects = skill.entries("effects")
                self.assertLessEqual(len(effects), 3, "A skill may contain at most three effects")
                scopes = {effect.value("target") in mass_targets for effect in effects
                          if effect.value("target") != targets["SELF"]}
                self.assertLessEqual(len(scopes), 1, "A skill must not mix single-target and mass effects")
                actions = {effect.value("kind") for effect in effects}
                self.assertIn(skill.value("target_rule"), enum("TargetRule").values())
                if slot is not None:
                    self.assertIn(slot.value("kind"), kinds.values())
                    self.assertGreater(slot.value("threshold", 1), 0)
                    self.assertFalse(skill.value("ordinary_attack", False))
                    if slot.value("kind") in (kinds["PET"], kinds["SUPPORT"]):
                        self.assertTrue(actions.isdisjoint(damage_kinds))
                    if slot.value("kind") == kinds["PET"]:
                        self.assertFalse(actions)
                        self.assertIsNotNone(skill.one("pet"))
                    if slot.value("kind") == kinds["ATTACK"]:
                        self.assertTrue(actions & damage_kinds)
                    if slot.value("kind") == kinds["SUPPORT"]:
                        self.assertTrue(actions <= {effect_kinds[name] for name in
                                                   ("HEAL", "CLEANSE", "SHIELD", "FREEZE", "MODIFY_STAT")})
                pet = skill.one("pet")
                if pet is not None:
                    self.assertIn(pet.resource.path, skill.resource.external.values())
                summon = skill.one("enemy_summon")
                if effect_kinds["SUMMON"] in actions:
                    self.assertIsNotNone(summon)
                else:
                    self.assertIsNone(summon)
                if summon is not None:
                    self.assertIsNone(slot)
                    self.assertFalse(skill.value("ordinary_attack", False))
                    self.assertGreaterEqual(summon.value("count", 1), 0)
                    self.assertTrue(summon.entries("variants"))
                    for variant in summon.entries("variants"):
                        self.assertNotEqual(variant.value("role"), enum("EnemyRole")["BOSS"])
                if pet is not None:
                    self.assertEqual(pet.schema, "pet_data.gd")
                    self.assertIsNotNone(slot)
                    self.assertEqual(slot.value("kind"), kinds["PET"])
        for pet in catalog("skill", "pet_data.gd"):
            with self.subTest(pet=pet.identity):
                self.assertTrue(pet.identity.strip())
                self.assertTrue(pet.value("display_name", "").strip())
                self.assertEqual(len(pet.entries("actor")), 1)
                self.assertNotIn("upgrades", pet.fields)
                self.assertNotIn("final_form_effects", pet.fields)
                actor = pet.one("actor")
                self.assertEqual(actor.one("body_parts").schema, Path(actor.asset("rig_scene")).stem.replace("_rig", "_parts.gd"))
                for form in pet.entries("actor"):
                    self.assertTrue(form.value("display_name", "").strip(), form.identity)
                    self.assertGreaterEqual(form.value("money_reward", 3), 0, form.identity)
                    self.assertIn(form.value("role"), enum("EnemyRole").values(), form.identity)
                    self.assertTrue(form.asset("texture").endswith(".png"), form.identity)
                    self.assertTrue(form.asset("rig_scene").endswith(".tscn"), form.identity)
                    self.assertEqual(len(form.entries("skills")), 1, form.identity)
                    for action in form.entries("skills"):
                        self.assertIsNone(action.one("slot"), action.identity)
                        self.assertFalse(action.value("ordinary_attack", False), action.identity)
                        self.assertIsNone(action.one("enemy_summon"), action.identity)

    def test_effect_contracts(self) -> None:
        script = "game_data/skill_effect/skill_effect_data.gd"
        kinds, targets = enum("Kind", script), enum("Target", script)
        changes = {kinds[name] for name in ("MODIFY_STAT", "ADD_STAT", "WEAKEN")}
        lasting = changes | {kinds[name] for name in ("POISON", "VULNERABILITY", "BURN", "FREEZE", "FROST", "REFLECT")}
        damage = {kinds[name] for name in ("DAMAGE", "POISON", "VULNERABILITY", "BURN", "REFLECT")}
        value_fields = {"damage_multiplier", "heal_fraction", "shield_hp",
                        "stat_change_fraction", "stat_change_points"}
        schema = (ROOT / script).read_text()
        schema_fields = {"script", "id"} | set(re.findall(r"(?m)^@export[^\n]*\bvar (\w+):", schema))
        steps: dict[str, Decimal] = {
            field: Decimal(arguments.split(",")[2].strip() if len(arguments.split(",")) > 2 else "1")
            for arguments, field in re.findall(r"@export_range\(([^)]+)\) var (\w+):", schema)
        }
        effects = catalog("skill_effect", "skill_effect_data.gd")
        for skill in catalog("skill", "skill_data.gd"):
            effects.extend(skill.entries("effects"))
        for effect in effects:
            with self.subTest(effect=effect.identity, resource=str(effect.resource.path.relative_to(ROOT))):
                kind, target = effect.value("kind"), effect.value("target")
                self.assertIn(kind, kinds.values())
                self.assertIn(target, targets.values())
                self.assertNotIn(target, (targets["DISTRIBUTED_OPPONENTS"], targets["WEAKEST_OPPONENTS"]))
                self.assertIn(effect.value("damage_type"), enum("DamageType", script).values())
                self.assertIn(effect.value("damage_symbol"), enum("DamageSymbol").values())
                if "tick_sfx" in effect.fields:
                    [(kind_ref, audio_id)] = effect.resource.references(effect.fields["tick_sfx"])
                    self.assertEqual(kind_ref, "ExtResource")
                    audio = effect.resource.external[audio_id]
                    self.assertIn(audio.suffix, {".wav", ".ogg", ".mp3"})
                    self.assertTrue(audio.is_file(), audio)
                self.assertFalse(set(effect.fields) - schema_fields, "Unknown effect fields")
                field = ("damage_multiplier" if kind in damage else
                         {kinds["HEAL"]: "heal_fraction", kinds["SHIELD"]: "shield_hp",
                          kinds["MODIFY_STAT"]: "stat_change_fraction", kinds["WEAKEN"]: "stat_change_fraction",
                          kinds["ADD_STAT"]: "stat_change_points"}.get(kind))
                self.assertFalse((set(effect.fields) & value_fields) - {field},
                                 "An effect must use only the value field matching its kind")
                if field:
                    quantity = Decimal(effect.fields.get(field, "1.0") if kind in damage else effect.fields[field])
                    self.assertTrue(quantity.is_finite())
                    self.assertGreater(quantity, 0)
                    units = quantity / steps[field]
                    self.assertEqual(units, units.to_integral_value(), f"{field} must follow its authored step")
                duration = effect.value("duration")
                self.assertGreaterEqual(duration, -1)
                if kind in lasting:
                    self.assertNotEqual(duration, 0)
                if duration == -1:
                    self.assertIn(kind, changes)
                if kind in (kinds["SUMMON"], kinds["REFLECT"]):
                    self.assertEqual(target, targets["SELF"])
                if kind in (kinds["FREEZE"], kinds["FROST"]):
                    self.assertIn(target, (targets["OPPONENT"], targets["ALL_OPPONENTS"]))
                if kind in (kinds["SHIELD"], kinds["CLEANSE"]):
                    self.assertIn(target, [targets[name] for name in ("SELF", "PET", "ALL_ALLIES", "ALLY")])
                if kind in changes:
                    self.assertIn(effect.value("modified_stat"), [value for name, value in enum("CombatStat").items() if name != "NONE"])
                    self.assertIn(effect.value("modifier_sign", -1), (-1, 1))
                if kind in (kinds["MODIFY_STAT"], kinds["WEAKEN"]):
                    self.assertLessEqual(quantity, Decimal(str(constant("MAX_STAT_MODIFIER"))))
                if kind == kinds["WEAKEN"]:
                    self.assertEqual(effect.value("modifier_sign", -1), -1)
                if kind in (kinds["ADD_STAT"], kinds["SHIELD"]):
                    self.assertEqual(quantity, quantity.to_integral_value())
                    self.assertIsInstance(effect.value(field), int)
                if kind == kinds["HEAL"]:
                    self.assertLessEqual(quantity, 1)
                if effect.fields.get("tick_scene", "null") != "null":
                    self.assertIn(kind, (kinds["POISON"], kinds["BURN"]))
                if effect.value("damage_symbol") != enum("DamageSymbol")["DEFAULT"]:
                    self.assertIn(kind, damage)

    def test_campaign_lessons_and_rewards(self) -> None:
        campaign = Content.read(ROOT / "game_data/campaign/main_campaign.tres")
        self.assertTrue(campaign.identity.strip())
        self.assertTrue(campaign.value("title", "").strip())
        self.assertTrue(campaign.entries("zones"))
        zone_ids: set[str] = set()
        level_ids: set[str] = set()
        rewards: set[tuple[str, str]] = set()
        for zone in campaign.entries("zones"):
            with self.subTest(zone=zone.identity):
                self.assertTrue(zone.identity.strip())
                self.assertNotIn(zone.identity, zone_ids)
                zone_ids.add(zone.identity)
                self.assertTrue(zone.resource.references(zone.fields["particle_texture"]))
                levels = zone.entries("levels")
                self.assertTrue(levels)
                if any(level.value("is_boss", False) for level in levels):
                    self.assertTrue(any(not level.value("is_boss", False) for level in levels),
                                    "Boss review needs ordinary lessons in its zone")
                for level in levels:
                    with self.subTest(level=level.identity):
                        self.assertTrue(level.identity.strip())
                        self.assertNotIn(level.identity, level_ids)
                        level_ids.add(level.identity)
                        self.assertTrue(level.value("display_name", "").strip())
                        self.assertNotIn("background_texture", level.fields)
                        self.assertNotIn("waves", level.fields)
                        battle = level.battle_content()
                        self.assertEqual(battle.schema, "battle_content.gd")
                        self.assertIn(battle.resource.path, level.resource.external.values(),
                                      "The catalog must load the battle with its lesson")
                        self.assertTrue(battle.resource.references(battle.fields["background_texture"]))
                        self.assertTrue(battle.entries("waves"))
                        if level.value("is_boss", False):
                            self.assertIsNone(level.one("topic"))
                        else:
                            self.assertIsNotNone(level.one("topic"))
                        reward = level.one("reward")
                        if reward is not None:
                            self.assertIn(reward.schema, ("item_data.gd", "skill_data.gd"))
                            self.assertTrue(reward.identity.strip())
                            key = (reward.schema, reward.identity)
                            self.assertNotIn(key, rewards, "A reward needs one unambiguous unlock source")
                            rewards.add(key)

    def test_map_reaches_each_lesson_in_campaign_order(self) -> None:
        from .equipment_fit_test import nodes, vector

        path = ROOT / "levels/world/world_map.tscn"
        music = ROOT / Content.read(path).asset("music").removeprefix("res://")
        self.assertTrue(music.is_file(), music)
        settings = music.with_suffix(music.suffix + ".import").read_text()
        self.assertIn(f'source_file="res://{music.relative_to(ROOT)}"', settings)
        self.assertIn("loop=true", settings)
        world = TextResource.read(path)
        external, scene_nodes = nodes(path)
        canvas_name, canvas = next((name, fields) for name, fields in scene_nodes.items()
                                   if fields.get("script") is not None
                                   and external[world.references(fields["script"])[0][1]]
                                   == ROOT / "components/ui/map/ui_map_canvas.gd")
        campaign = Content(*world.resolve(world.references(canvas["campaign"])[0]))
        expected_zones = {zone.identity for zone in campaign.entries("zones")}
        seen_zones: set[str] = set()
        for header in re.findall(r'(?m)^\[node ([^\n]+)\]', path.read_text(encoding="utf-8")):
            if f'parent="{canvas_name}"' not in header:
                continue
            instance = re.search(r'instance=(ExtResource\("[^"\n]+"\))', header)
            if instance is None:
                continue
            island = Content(*world.resolve(world.references(instance[1])[0]))
            if island.schema != "ui_map_island.gd":
                continue
            zone = island.one("zone")
            with self.subTest(island=str(island.resource.path.relative_to(ROOT))):
                points = island.entries("points")
                if island.fields.get("generated_zone_id"):
                    self.assertIsNone(zone)
                    self.assertTrue(points and all(point.one("level") is None for point in points),
                                    "Generated islands bind their levels to authored points at runtime")
                else:
                    self.assertIsNotNone(zone)
                    self.assertIn(zone.identity, expected_zones)
                    self.assertNotIn(zone.identity, seen_zones, "An island must occur only once on the route")
                    seen_zones.add(zone.identity)
                    self.assertEqual([point.one("level").identity for point in points],
                                     [level.identity for level in zone.entries("levels")],
                                     "Each lesson needs a reachable marker in campaign order")
                positions = [vector(point.fields["position"]).real for point in points]
                self.assertTrue(all(left < right for left, right in zip(positions, positions[1:])),
                                "The route must progress from left to right, ending at the boss")
        self.assertEqual(seen_zones, expected_zones, "Every campaign island needs a route on the map")

    def test_starting_loadout_and_reward_assignments(self) -> None:
        player = Content.read(ROOT / "game_data/player/player.tres")
        self.assertTrue(all(slot.one("skill") is None for slot in player.entries("skill_slots")),
                        "The captain teaches the player to fill the empty amulet")
        source = (ROOT / "globals/crafting.gd").read_text()
        starter_ids = set(json.loads(source.split("const STARTERS:", 1)[1].split("= ", 1)[1].splitlines()[0]))
        self.assertEqual(starter_ids, {"mage_fireball", "common_heal"})
        campaign = Content.read(ROOT / "game_data/campaign/main_campaign.tres")
        rewarded: set[str] = set()
        for zone in campaign.entries("zones"):
            for level in zone.entries("levels"):
                reward = level.one("reward")
                if reward is not None:
                    self.assertTrue(reward.identity)
                    rewarded.add(reward.identity)
        self.assertTrue(starter_ids.isdisjoint(rewarded), "A level reward must offer an alternative to the free starting loadout")
        skills = catalog("skill", "skill_data.gd")
        support = next(skill for skill in skills if skill.identity == "common_heal")
        self.assertTrue(any(effect.value("kind") == enum("Kind", "game_data/skill_effect/skill_effect_data.gd")["HEAL"]
                            and effect.value("target") in {enum("Target", "game_data/skill_effect/skill_effect_data.gd")[name]
                                                          for name in ("SELF", "ALLY", "ALL_ALLIES")}
                            for effect in support.entries("effects")),
                        "Starting support must be able to heal the panda")
        library = Content.read(ROOT / "game_data/campaign/time_library.tres")
        library_ids = library.string_array("skill_reward_ids")
        weapon_attacks = set()
        for item in catalog("item", "item_data.gd"):
            attack = item.one("basic_attack")
            if item.value("slot") == enum("EquipmentSlotKind")["HAND"]:
                self.assertIsNotNone(attack, item.identity)
                self.assertTrue(attack.value("ordinary_attack", False), item.identity)
                weapon_attacks.add(attack.identity)
            else:
                self.assertIsNone(attack, item.identity)
        self.assertTrue(weapon_attacks.isdisjoint(rewarded | set(library_ids)))
        self.assertEqual(len(set(library_ids)), len(library_ids))
        self.assertTrue(set(library_ids) <= {skill.identity for skill in skills})
        for skill in skills:
            if skill.value("ordinary_attack", False):
                self.assertIn(skill.identity, weapon_attacks | starter_ids)
                continue
            equippable = skill.one("slot") is not None
            if skill.identity in library_ids:
                self.assertTrue(equippable, "Library skills must be equippable")
                self.assertEqual(skill.value("rarity"), enum("Rarity")["MYTHIC"])
                self.assertNotIn(skill.identity, rewarded | starter_ids)
            elif equippable:
                self.assertIn(skill.identity, rewarded | starter_ids)
            if skill.identity in starter_ids:
                self.assertEqual(skill.value("rarity"), enum("Rarity")["COMMON"])
        for slot in player.entries("equipment_slots"):
            self.assertFalse(slot.value("item_id", ""))
        item_ids = {item.identity for item in catalog("item", "item_data.gd")}
        self.assertTrue(item_ids.isdisjoint(skill.identity for skill in skills if
                                          skill.one("slot") is not None or skill.value("ordinary_attack", False)))

    def test_boss_forms_and_unpaid_summons(self) -> None:
        boss_role = enum("EnemyRole")["BOSS"]
        campaign = Content.read(ROOT / "game_data/campaign/main_campaign.tres")
        for zone in campaign.entries("zones"):
            paid_regular: set[int] = set()
            for level in zone.entries("levels"):
                is_boss = level.value("is_boss", False)
                bosses = []
                for wave in level.battle_content().entries("waves"):
                    forms = [enemy for enemy in wave.entries("enemies") if enemy.value("role") == boss_role]
                    self.assertEqual(len(forms), int(is_boss), level.identity)
                    bosses.extend(forms)
                    for enemy in wave.entries("enemies"):
                        if enemy.value("role") != boss_role and enemy.value("money_reward", 3) > 0:
                            paid_regular.add(enemy.value("money_reward", 3))
                if is_boss:
                    with self.subTest(level=level.identity):
                        self.assertEqual(len(bosses), 3)
                        self.assertEqual([boss.value("money_reward", 3) for boss in bosses[:-1]], [0, 0])
                        self.assertGreater(bosses[-1].value("money_reward", 3), 0)
                        self.assertTrue(all(left.value("max_health", 1) < right.value("max_health", 1)
                                            for left, right in zip(bosses, bosses[1:])))
            self.assertEqual(len(paid_regular), 1, zone.identity)
        for skill in catalog("skill", "skill_data.gd"):
            summon = skill.one("enemy_summon")
            if summon is not None:
                for variant in summon.entries("variants"):
                    self.assertEqual(variant.value("money_reward", 3), 0, variant.identity)

    def test_boss_transitions(self) -> None:
        for path in (ROOT / "game_data/battle/levels").glob("*.tres"):
            for wave in Content.read(path).entries("waves")[1:]:
                with self.subTest(phase=wave.resource.path.stem):
                    self.assertTrue(wave.value("boss_line", "").strip())
                    self.assertTrue(wave.value("panda_reply", "").strip())

    def test_registry_contains_playable_content_by_id(self) -> None:
        registry = Content.read(ROOT / "game_data/registry/registry_data.tres")
        self.assertEqual(registry.asset("player"), "res://game_data/player/player.tres")
        self.assertEqual(registry.asset("campaign"), "res://game_data/campaign/main_campaign.tres")
        groups = dict(re.findall(r"(?ms)^(\w+) = \{\n(.*?)^\}", registry.resource.path.read_text()))
        for name, entries in {
            "items": [*catalog("item", "item_data.gd"), Content.read(ROOT / "game_data/player/twig.tres")],
            "skills": [skill for skill in catalog("skill", "skill_data.gd")
                       if skill.value("ordinary_attack", False) or skill.one("slot") is not None],
            "enemies": catalog("enemy", "enemy_data.gd"),
            "topics": catalog("learning", "learning_topic.gd"),
            "courses": catalog("learning", "learning_course.gd"),
            "levels": catalog("campaign/levels", "campaign_level_data.gd"),
        }.items():
            with self.subTest(group=name):
                refs = re.findall(r'(?m)^(".*?"): ExtResource\("([^"]+)"\)', groups[name])
                actual = {json.loads(key): registry.resource.external[ref] for key, ref in refs}
                self.assertEqual(len(actual), len(entries))
                self.assertEqual(actual, {entry.identity: entry.resource.path for entry in entries},
                                 "Regenerate with python3 scripts/generate_data_registry.py")

    def test_campaign_includes_authored_zones_and_lessons(self) -> None:
        campaign = Content.read(ROOT / "game_data/campaign/main_campaign.tres")
        zones = campaign.entries("zones")
        self.assertEqual({zone.identity: zone.resource.path for zone in zones}, {
            zone.identity: zone.resource.path for zone in catalog("campaign/zones", "zone_data.gd")
        })
        self.assertEqual({level.resource.path for zone in zones for level in zone.entries("levels")},
                         {level.resource.path for level in catalog("campaign/levels", "campaign_level_data.gd")})

    def test_card_art_and_creature_source_canvases(self) -> None:
        owners: dict[str, str] = {}
        pet_actions = pet_action_ids()
        for skill in catalog("skill", "skill_data.gd"):
            path = ROOT / skill.asset("icon_texture").removeprefix("res://")
            self.assertTrue(path.is_relative_to(ROOT / "assets/images/icons/skills/cards"), skill.identity)
            if skill.value("ordinary_attack", False) or skill.identity in pet_actions or skill.one("slot") is not None:
                self.assertNotIn(str(path), owners, f"Shared illustration: {skill.identity} / {owners.get(str(path))}")
                owners[str(path)] = skill.identity
            for field in ("cast_texture", "hit_texture", "after_hit_texture"):
                effect_path = skill.asset(field)
                if effect_path:
                    self.assertFalse(effect_path.startswith("res://assets/images/icons/skills/cards/"))
        actors = [(enemy, False) for enemy in catalog("enemy", "enemy_data.gd")]
        for pet in catalog("skill", "pet_data.gd"):
            actors.extend((form, True) for form in pet.entries("actor"))
        for actor, pet in actors:
            boss = actor.value("role") == enum("EnemyRole")["BOSS"]
            expected = (760, 480) if boss else (540, 420) if pet else (506, 368)
            for field in ("texture",):
                image_path = actor.asset(field)
                if not image_path:
                    continue
                path = ROOT / image_path.removeprefix("res://")
                with self.subTest(image=str(path.relative_to(ROOT))), Image.open(path) as image:
                    self.assertEqual(image.format, "PNG")
                    self.assertEqual(image.size, expected)
                    alpha = image.convert("RGBA").getchannel("A")
                    bounds = alpha.getbbox()
                    self.assertIsNotNone(bounds)
                    self.assertEqual(bounds[3], expected[1])
                    self.assertLessEqual(abs(bounds[0] + bounds[2] - expected[0]), 1)
                    if not boss:
                        self.assertEqual(bounds[1], 0)


if __name__ == "__main__":
    unittest.main()
