"""Validate authored Resource fields and source PNGs without loading a game."""

import json
import re
import unittest
from decimal import Decimal

from PIL import Image

from .authored_data import Content, catalog, constant, enum, pet_action_ids
from .resource_checks_test import ROOT, TextResource


class CatalogTest(unittest.TestCase):
    def test_map_has_the_artwork_and_descriptions_needed_by_its_dialogs(self) -> None:
        manifest = TextResource.read(ROOT / "game_data/catalog/map_catalog.tres")
        blocks = re.findall(r"(?ms)^(\w+) = \{\n(.*?)^\}", manifest.path.read_text())
        maps = {
            name: {json.loads(key): manifest.external[ref] for key, ref in
                   re.findall(r'(?m)^(".*?"): ExtResource\("([^"]+)"\)', body)}
            for name, body in blocks
        }
        startup = TextResource.read(ROOT / "game_data/catalog/main_catalog.tres")
        for kind, body in re.findall(r"(?ms)^(items|skills) = Dictionary\[String, String\]\((\{.*?^\})\)",
                                     startup.path.read_text()):
            self.assertEqual(maps[kind], {key: ROOT / path.removeprefix("res://")
                                          for key, path in json.loads(body).items()})
        for enemy in catalog("enemy", "enemy_data.gd"):
            self.assertEqual(maps["enemies"][enemy.identity], enemy.resource.path)
            self.assertEqual(maps["portraits"][enemy.identity], ROOT / "assets/ui/codex" / f"{enemy.identity}.png")
        for entry in catalog("item", "item_data.gd") + catalog("skill", "skill_data.gd"):
            for field in ("texture_path", "particle_texture_path", "icon_texture_path"):
                if path := entry.value(field, ""):
                    self.assertEqual(maps["textures"][path], ROOT / path.removeprefix("res://"))
            if pet := entry.value("pet_path", ""):
                self.assertEqual(maps["pets"][entry.identity], ROOT / pet.removeprefix("res://"))

    def test_campaign_music_is_loadable_and_loops(self) -> None:
        for path in (ROOT / "game_data/campaign").rglob("*.tres"):
            text = path.read_text()
            if 'script_class="CampaignLevelData"' not in text:
                continue
            match = re.search(r'^battle_music_path = "([^"]+)"', text, re.MULTILINE)
            with self.subTest(resource=path.name):
                self.assertIsNotNone(match)
                self.assertRegex(match[1], r"^res://assets/audio/music/[^/]+\.ogg$")
                audio = ROOT / match[1].removeprefix("res://")
                with audio.open("rb") as stream:
                    self.assertEqual(stream.read(4), b"OggS")
                settings = audio.with_suffix(".ogg.import").read_text()
                self.assertIn(f'source_file="{match[1]}"', settings)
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
                        self.assertTrue(entry.value("texture_path", "").endswith(".png"))
                    if domain == "enemy":
                        self.assertIn(entry.value("role"), enum("EnemyRole").values())
                        self.assertGreaterEqual(entry.value("money_reward", 3), 0)
                        self.assertEqual(len(entry.entries("skills")), 1)
                        self.assertTrue(entry.value("texture_path", "").endswith(".png"))
                        self.assertTrue(entry.value("rig_scene_path", "").endswith(".tscn"))
                        self.assertTrue(entry.value("defeated_texture_path", "").endswith(".png"))
                    if domain == "item":
                        self.assertIn(entry.value("slot"), enum("EquipmentSlotKind").values())
                        for stat in constant("ITEM_STAT_PRICES"):
                            self.assertGreaterEqual(entry.value(stat), 0)
                    if domain == "skill":
                        self.assertFalse(set(entry.fields) - skill_fields, "Unknown skill fields")
                        self.assertTrue(entry.entries("effects"))
                        self.assertTrue(entry.value("icon_texture_path", "").endswith(".png"))
        for aura in catalog("cosmetic", "aura_data.gd"):
            with self.subTest(aura=str(aura.resource.path.relative_to(ROOT))):
                self.assertTrue(aura.resource.references(aura.fields["texture"]))

    def test_character_stats_and_starting_slots(self) -> None:
        player = Content.read(ROOT / "game_data/player/player.tres")
        characters = [player] + catalog("enemy", "enemy_data.gd")
        for pet in catalog("skill", "pet_data.gd"):
            characters.extend(pet.entries("actor") + pet.entries("upgrades"))
        for character in characters:
            with self.subTest(character=character.identity):
                self.assertGreater(character.value("max_health", 1), 0)
                self.assertGreater(character.value("strength", 1), 0)
                self.assertGreaterEqual(character.value("magic", 1), 0)
                self.assertGreaterEqual(character.value("physical_defense"), 0)
                self.assertGreaterEqual(character.value("magic_defense"), 0)
        self.assertGreaterEqual(player.value("money"), 0)
        self.assertEqual(sum(slot.value("trigger", enum("SkillTrigger")["CORRECT_CHARGE"])
                             == enum("SkillTrigger")["CORRECT_ANSWER"]
                             for slot in player.entries("skill_slots")), 1,
                         "Correct answers need exactly one ordinary attack")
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
                    trigger = slot.value("trigger", enum("SkillTrigger")["CORRECT_CHARGE"])
                    self.assertIn(trigger, enum("SkillTrigger").values())
                    self.assertGreater(slot.value("threshold", 1), 0)
                    skill = slot.one("skill")
                    if trigger == enum("SkillTrigger")["CORRECT_ANSWER"]:
                        self.assertIsNotNone(skill, "The ordinary answer action needs its starting attack")
                        self.assertTrue(skill.value("ordinary_attack", False))
                        self.assertIsNone(skill.one("slot"))
                    elif skill is not None:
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
                    self.assertIn(slot.value("trigger", enum("SkillTrigger")["CORRECT_CHARGE"]), enum("SkillTrigger").values())
                    self.assertFalse(skill.value("ordinary_attack", False))
                    if slot.value("kind") in (kinds["PET"], kinds["SUPPORT"]):
                        self.assertTrue(actions.isdisjoint(damage_kinds))
                    if slot.value("kind") == kinds["PET"]:
                        self.assertEqual(actions, {effect_kinds["SUMMON"]})
                    if slot.value("kind") == kinds["ATTACK"]:
                        self.assertTrue(actions & damage_kinds)
                    if slot.value("kind") == kinds["SUPPORT"]:
                        self.assertTrue(actions <= {effect_kinds[name] for name in
                                                   ("HEAL", "CLEANSE", "SHIELD", "FREEZE", "MODIFY_STAT")})
                self.assertNotIn("pet", skill.fields, "Summon skills store a path to the pet")
                pet = skill.at_path("pet_path")
                summon = skill.one("enemy_summon")
                if effect_kinds["SUMMON"] in actions:
                    self.assertNotEqual(pet is None, summon is None, "A summon has exactly one recipient configuration")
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
                self.assertEqual(len(pet.entries("upgrades")), 2)
                self.assertTrue(pet.entries("final_form_effects"))
                for effect in pet.entries("final_form_effects"):
                    self.assertEqual(effect.value("target"), enum("Target", "game_data/skill_effect/skill_effect_data.gd")["PET"])
                    if effect.value("kind") != effect_kinds["SHIELD"]:
                        self.assertEqual(effect.value("kind"), effect_kinds["MODIFY_STAT"])
                        self.assertEqual(effect.value("modifier_sign", -1), 1)
                        self.assertGreater(effect.value("duration"), 0)
                for form in pet.entries("actor") + pet.entries("upgrades"):
                    self.assertTrue(form.value("display_name", "").strip(), form.identity)
                    self.assertGreaterEqual(form.value("money_reward", 3), 0, form.identity)
                    self.assertIn(form.value("role"), enum("EnemyRole").values(), form.identity)
                    self.assertTrue(form.value("texture_path", "").endswith(".png"), form.identity)
                    self.assertTrue(form.value("rig_scene_path", "").endswith(".tscn"), form.identity)
                    self.assertEqual(len(form.entries("skills")), 1, form.identity)
                    for action in form.entries("skills"):
                        self.assertIsNone(action.one("slot"), action.identity)
                        self.assertFalse(action.value("ordinary_attack", False), action.identity)
                        self.assertIsNone(action.one("enemy_summon"), action.identity)

    def test_effect_contracts(self) -> None:
        script = "game_data/skill_effect/skill_effect_data.gd"
        kinds, targets = enum("Kind", script), enum("Target", script)
        changes = {kinds[name] for name in ("MODIFY_STAT", "ADD_STAT", "WEAKEN")}
        lasting = changes | {kinds[name] for name in ("POISON", "BURN", "FREEZE", "REFLECT")}
        damage = {kinds[name] for name in ("DAMAGE", "POISON", "BURN", "REFLECT")}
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
                if kind == kinds["FREEZE"]:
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
                        self.assertNotIn(battle.resource.path, level.resource.external.values(),
                                         "The battle must be reachable only through its path string")
                        self.assertTrue(battle.resource.references(battle.fields["background_texture"]))
                        self.assertTrue(battle.entries("waves"))
                        if level.value("is_boss", False):
                            self.assertIsNone(level.one("topic"))
                        else:
                            self.assertIsNotNone(level.one("topic"))
                        reward = level.at_path("reward_path")
                        if reward is not None:
                            self.assertIn(reward.schema, ("item_data.gd", "skill_data.gd"))
                            self.assertTrue(reward.identity.strip())
                            key = (reward.schema, reward.identity)
                            self.assertNotIn(key, rewards, "A reward needs one unambiguous unlock source")
                            rewards.add(key)

    def test_map_reaches_each_lesson_in_campaign_order(self) -> None:
        from .equipment_fit_test import nodes, vector

        data = Content.read(ROOT / "game_data/campaign/world_map.tres")
        path = ROOT / data.value("scene_path").removeprefix("res://")
        music = ROOT / data.value("music_path").removeprefix("res://")
        self.assertTrue(music.is_file(), music)
        settings = music.with_suffix(music.suffix + ".import").read_text()
        self.assertIn(f'source_file="{data.value("music_path")}"', settings)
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
        starters = [slot.one("skill") for slot in player.entries("skill_slots") if slot.one("skill") is not None]
        self.assertTrue(starters)
        starter_ids = {skill.identity for skill in starters}
        campaign = Content.read(ROOT / "game_data/campaign/main_campaign.tres")
        rewarded: set[str] = set()
        for zone in campaign.entries("zones"):
            for level in zone.entries("levels"):
                reward = level.at_path("reward_path")
                if reward is not None:
                    self.assertEqual(level.value("reward_id"), reward.identity)
                    rewarded.add(reward.identity)
        self.assertTrue(starter_ids.isdisjoint(rewarded), "A level reward must offer an alternative to the free starting loadout")
        support = next(slot for slot in player.entries("skill_slots")
                       if slot.value("kind") == enum("SkillKind")["SUPPORT"])
        self.assertIsNotNone(support.one("skill"), "The starting loadout needs defensive support")
        self.assertTrue(any(effect.value("kind") == enum("Kind", "game_data/skill_effect/skill_effect_data.gd")["HEAL"]
                            and effect.value("target") in {enum("Target", "game_data/skill_effect/skill_effect_data.gd")[name]
                                                          for name in ("SELF", "ALLY", "ALL_ALLIES")}
                            for effect in support.one("skill").entries("effects")),
                        "Starting support must be able to heal the panda")
        skills = catalog("skill", "skill_data.gd")
        library = Content.read(ROOT / "game_data/campaign/time_library.tres")
        library_ids = library.string_array("skill_reward_ids")
        self.assertEqual(len(set(library_ids)), len(library_ids))
        self.assertTrue(set(library_ids) <= {skill.identity for skill in skills})
        for skill in skills:
            equippable = skill.one("slot") is not None or skill.value("ordinary_attack", False)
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

    def test_startup_catalog_covers_player_content_and_codex(self) -> None:
        manifest = TextResource.read(ROOT / "game_data/catalog/main_catalog.tres")
        self.assertTrue(all(path.suffix == ".gd" for path in manifest.external.values()),
                        "The startup index must not load gameplay resources or portraits")
        text = manifest.path.read_text(encoding="utf-8")
        records = re.findall(r"(?ms)^(\w+) = Dictionary\[String, String\]\((\{.*?^\})\)", text)
        paths = {kind: json.loads(entries) for kind, entries in records}
        skills = [skill for skill in catalog("skill", "skill_data.gd")
                  if skill.value("ordinary_attack", False) or skill.one("slot") is not None]
        enemies = catalog("enemy", "enemy_data.gd")
        campaign = Content.read(ROOT / "game_data/campaign/main_campaign.tres")
        zones = campaign.entries("zones")
        for kind, expected in {
            "items": catalog("item", "item_data.gd"), "skills": skills,
            "courses": catalog("learning", "learning_course.gd"), "topics": catalog("learning", "learning_topic.gd"),
            "zones": zones, "levels": [level for zone in zones for level in zone.entries("levels")],
        }.items():
            self.assertEqual(paths[kind], {
                entry.identity: "res://" + entry.resource.path.relative_to(ROOT).as_posix() for entry in expected
            }, kind)

        entries: dict[str, Content] = {}
        for key, ref in re.findall(r'(?m)^("(?:\\.|[^"\\])*"): SubResource\("([^"]+)"\),?$', text):
            identity = json.loads(key)
            self.assertNotIn(identity, entries)
            entries[identity] = Content(manifest, manifest.sections[ref])
        self.assertEqual(set(entries), {enemy.identity for enemy in enemies})
        for enemy in enemies:
            with self.subTest(enemy=enemy.identity):
                entry = entries[enemy.identity]
                self.assertEqual(entry.value("data_path"), "res://" + enemy.resource.path.relative_to(ROOT).as_posix())
                self.assertEqual(entry.value("display_name"), enemy.value("display_name"))
                self.assertEqual(entry.value("zone_id"), enemy.value("zone_id"))
                portrait_path = ROOT / entry.value("portrait_path").removeprefix("res://")
                source_path = ROOT / enemy.value("texture_path").removeprefix("res://")
                self.assertNotEqual(portrait_path, source_path)
                with Image.open(portrait_path) as portrait, Image.open(source_path) as source:
                    self.assertEqual(portrait.format, "PNG")
                    self.assertLessEqual(max(portrait.size), 192)
                    self.assertEqual(portrait.convert("RGBA").getbbox(), (0, 0, *portrait.size))
                    left, top, right, bottom = source.convert("RGBA").getbbox()
                    expected_height = portrait.width * (bottom - top) / (right - left)
                    self.assertAlmostEqual(expected_height, portrait.height, delta=1.5)

    def test_card_art_and_creature_source_canvases(self) -> None:
        owners: dict[str, str] = {}
        pet_actions = pet_action_ids()
        for skill in catalog("skill", "skill_data.gd"):
            path = ROOT / skill.value("icon_texture_path").removeprefix("res://")
            self.assertTrue(path.is_relative_to(ROOT / "assets/battle/icons/skills/cards"), skill.identity)
            if skill.value("ordinary_attack", False) or skill.identity in pet_actions or skill.one("slot") is not None:
                self.assertNotIn(str(path), owners, f"Shared illustration: {skill.identity} / {owners.get(str(path))}")
                owners[str(path)] = skill.identity
            for field in ("cast_texture_path", "hit_texture_path", "after_hit_texture_path"):
                effect_path = skill.value(field, "")
                if effect_path:
                    self.assertFalse(effect_path.startswith("res://assets/battle/icons/skills/cards/"))
        actors = [(enemy, False) for enemy in catalog("enemy", "enemy_data.gd")]
        for pet in catalog("skill", "pet_data.gd"):
            actors.extend((form, True) for form in pet.entries("actor") + pet.entries("upgrades"))
        for actor, pet in actors:
            boss = actor.value("role") == enum("EnemyRole")["BOSS"]
            expected = (760, 480) if boss else (540, 420) if pet else (660, 480)
            for field in ("texture_path", "defeated_texture_path"):
                image_path = actor.value(field, "")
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
