"""Validate authored Resource fields and source PNGs without loading a game."""

import re
import unittest
from decimal import Decimal

from PIL import Image

from .authored_data import Content, catalog, constant, enum
from .resource_checks_test import ROOT


class CatalogTest(unittest.TestCase):
    def test_resource_identity_and_required_fields(self) -> None:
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
                    if domain in ("item", "enemy"):
                        self.assertTrue(entry.resource.references(entry.fields["texture"]))
                    if domain == "enemy":
                        self.assertGreater(entry.value("max_health", 1), 0)
                        self.assertGreater(entry.value("strength", 1), 0)
                        self.assertGreaterEqual(entry.value("magic", 1), 0)
                        self.assertGreaterEqual(entry.value("physical_defense"), 0)
                        self.assertGreaterEqual(entry.value("magic_defense"), 0)
                        self.assertGreaterEqual(entry.value("money_reward", 3), 0)
                        self.assertEqual(len(entry.entries("skills")), 1)
                        self.assertTrue(entry.resource.references(entry.fields["rig_scene"]))
                        self.assertTrue(entry.resource.references(entry.fields["defeated_texture"]))
                    if domain == "item":
                        self.assertIn(entry.value("slot"), enum("EquipmentSlotKind").values())
                        for stat in constant("ITEM_STAT_PRICES"):
                            self.assertGreaterEqual(entry.value(stat), 0)
                    if domain == "skill":
                        self.assertTrue(entry.entries("effects"))
                        self.assertTrue(entry.resource.references(entry.fields["icon_texture"]))

    def test_skill_categories_and_pet_forms(self) -> None:
        kinds = enum("SkillKind")
        effect_kinds = enum("Kind", "game_data/skill_effect/skill_effect_data.gd")
        damage_kinds = {effect_kinds[name] for name in ("DAMAGE", "POISON", "BURN", "REFLECT")}
        for skill in catalog("skill", "skill_data.gd"):
            with self.subTest(skill=skill.identity):
                slot = skill.one("slot")
                effects = skill.entries("effects")
                actions = {effect.value("kind") for effect in effects}
                self.assertIn(skill.value("target_rule"), enum("TargetRule").values())
                if skill.value("pet_attack", False):
                    self.assertIsNone(slot)
                    self.assertFalse(skill.value("ordinary_attack", False))
                if slot is not None:
                    self.assertIn(slot.value("kind"), kinds.values())
                    self.assertGreater(slot.value("threshold", 1), 0)
                    self.assertFalse(skill.value("ordinary_attack", False))
                    if slot.value("kind") in (kinds["PET"], kinds["SUPPORT"]):
                        self.assertTrue(actions.isdisjoint(damage_kinds))
                    if slot.value("kind") == kinds["PET"]:
                        self.assertEqual(actions, {effect_kinds["SUMMON"]})
                    if slot.value("kind") == kinds["ATTACK"]:
                        self.assertTrue(actions & damage_kinds)
                pet = skill.one("pet")
                summon = skill.one("enemy_summon")
                if effect_kinds["SUMMON"] in actions:
                    self.assertNotEqual(pet is None, summon is None, "A summon has exactly one recipient configuration")
                else:
                    self.assertIsNone(summon)
                if summon is not None:
                    self.assertIsNone(slot)
                    self.assertFalse(skill.value("ordinary_attack", False) or skill.value("pet_attack", False))
                    self.assertTrue(summon.entries("variants"))
                if pet is not None:
                    self.assertEqual(slot.value("kind"), kinds["PET"])
                    self.assertEqual(len(pet.entries("upgrades")), 2, pet.identity)
                    self.assertTrue(pet.entries("final_form_effects"), pet.identity)
                    for form in pet.entries("actor") + pet.entries("upgrades"):
                        self.assertTrue(form.value("display_name", ""), form.identity)
                        self.assertGreater(form.value("max_health", 1), 0, form.identity)
                        self.assertEqual(len(form.entries("skills")), 1, form.identity)
                        self.assertTrue(form.entries("skills")[0].value("pet_attack", False), form.identity)

    def test_effect_contracts(self) -> None:
        script = "game_data/skill_effect/skill_effect_data.gd"
        kinds, targets = enum("Kind", script), enum("Target", script)
        changes = {kinds[name] for name in ("MODIFY_STAT", "ADD_STAT", "WEAKEN")}
        lasting = changes | {kinds[name] for name in ("POISON", "BURN", "FREEZE", "REFLECT")}
        damage = {kinds[name] for name in ("DAMAGE", "POISON", "BURN", "REFLECT")}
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
                magnitude = Decimal(effect.fields.get("magnitude", "1.0"))
                duration = effect.value("duration")
                self.assertGreater(magnitude, 0)
                self.assertEqual(magnitude * 10, (magnitude * 10).to_integral_value())
                self.assertGreaterEqual(duration, -1)
                if kind in lasting:
                    self.assertNotEqual(duration, 0)
                if duration == -1:
                    self.assertIn(kind, changes)
                if kind in (kinds["SUMMON"], kinds["FREEZE"], kinds["REFLECT"]):
                    self.assertEqual(target, targets["SELF"])
                if kind in (kinds["SHIELD"], kinds["CLEANSE"]):
                    self.assertIn(target, [targets[name] for name in ("SELF", "PET", "ALL_ALLIES", "ALLY")])
                if kind in changes:
                    self.assertIn(effect.value("modified_stat"), [value for name, value in enum("CombatStat").items() if name != "NONE"])
                    self.assertIn(effect.value("modifier_sign", -1), (-1, 1))
                if kind in (kinds["MODIFY_STAT"], kinds["WEAKEN"]):
                    self.assertLessEqual(magnitude, Decimal(str(constant("MAX_STAT_MODIFIER"))))
                if kind == kinds["WEAKEN"]:
                    self.assertEqual(effect.value("modifier_sign", -1), -1)
                if kind in (kinds["ADD_STAT"], kinds["SHIELD"], kinds["SUMMON"]):
                    self.assertEqual(magnitude, magnitude.to_integral_value())
                if kind == kinds["SUMMON"]:
                    self.assertEqual(magnitude, 1)
                if kind == kinds["HEAL"]:
                    self.assertLessEqual(magnitude, 1)
                if effect.fields.get("tick_scene", "null") != "null":
                    self.assertIn(kind, (kinds["POISON"], kinds["BURN"]))
                if effect.value("damage_symbol") != enum("DamageSymbol")["DEFAULT"]:
                    self.assertIn(kind, damage)

    def test_starting_loadout_and_reward_assignments(self) -> None:
        player = Content.read(ROOT / "game_data/player/player.tres")
        starters = [slot.one("skill") for slot in player.entries("skill_slots") if slot.one("skill") is not None]
        self.assertTrue(starters)
        starter_ids = {skill.identity for skill in starters}
        campaign = Content.read(ROOT / "game_data/campaign/main_campaign.tres")
        rewarded: set[str] = set()
        for zone in campaign.entries("zones"):
            for level in zone.entries("levels"):
                reward = level.one("gold_reward")
                if reward is not None:
                    rewarded.add(reward.identity)
        self.assertTrue(starter_ids.isdisjoint(rewarded))
        for skill in catalog("skill", "skill_data.gd"):
            if skill.one("slot") is not None or skill.value("ordinary_attack", False):
                self.assertIn(skill.identity, rewarded | starter_ids)
                if skill.identity in starter_ids:
                    self.assertEqual(skill.value("rarity"), enum("Rarity")["COMMON"])
        for slot in player.entries("equipment_slots"):
            self.assertFalse(slot.value("item_id", ""))

    def test_boss_forms_and_unpaid_summons(self) -> None:
        boss_role = enum("EnemyRole")["BOSS"]
        campaign = Content.read(ROOT / "game_data/campaign/main_campaign.tres")
        for zone in campaign.entries("zones"):
            paid_regular: set[int] = set()
            for level in zone.entries("levels"):
                is_boss = level.value("is_boss", False)
                bosses = []
                for wave in level.entries("waves"):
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

    def test_card_art_and_creature_source_canvases(self) -> None:
        owners: dict[str, str] = {}
        for skill in catalog("skill", "skill_data.gd"):
            path = skill.resource.external[skill.resource.references(skill.fields["icon_texture"])[0][1]]
            self.assertTrue(path.is_relative_to(ROOT / "assets/battle/icons/skills/cards"), skill.identity)
            if skill.value("ordinary_attack", False) or skill.value("pet_attack", False) or skill.one("slot") is not None:
                self.assertNotIn(str(path), owners, f"Shared illustration: {skill.identity} / {owners.get(str(path))}")
                owners[str(path)] = skill.identity
            for field in ("cast_texture", "hit_texture", "after_hit_texture"):
                for reference in skill.resource.references(skill.fields[field]) if skill.fields.get(field, "null") != "null" else []:
                    self.assertFalse(skill.resource.external[reference[1]].is_relative_to(ROOT / "assets/battle/icons/skills/cards"))
        actors = [(enemy, False) for enemy in catalog("enemy", "enemy_data.gd")]
        for pet in catalog("skill", "pet_data.gd"):
            actors.extend((form, True) for form in pet.entries("actor") + pet.entries("upgrades"))
        for actor, pet in actors:
            boss = actor.value("role") == enum("EnemyRole")["BOSS"]
            expected = (760, 480) if boss else (540, 420) if pet else (660, 480)
            for field in ("texture", "defeated_texture"):
                if field not in actor.fields:
                    continue
                path = actor.resource.external[actor.resource.references(actor.fields[field])[0][1]]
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
