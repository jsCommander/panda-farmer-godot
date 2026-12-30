"""Check authored budgets, reward catalogs and income without starting Godot.

This is a content audit, not a second combat simulation. Tariffs, budget tables
and serialized enums are read from their shared declarations. Runtime price,
damage, charge and purchase behavior is exercised on explicit Godot fixtures.
"""

from __future__ import annotations

import json
import unittest
from collections import defaultdict
from decimal import Decimal, ROUND_HALF_UP

from .authored_data import Content, catalog, constant, enum
from .resource_checks_test import ROOT


def stat_points(content: Content, actor: bool = False) -> int:
    fields = {"health_bonus": "max_health", "strength_bonus": "strength", "magic_bonus": "magic",
              "physical_defense_bonus": "physical_defense", "magic_defense_bonus": "magic_defense"}
    return sum(int(content.value(fields[key] if actor else key, 1 if actor and key in
                                 ("health_bonus", "strength_bonus", "magic_bonus") else 0)) * tariff
               for key, tariff in constant("ITEM_STAT_PRICES").items())


def effect_points(effects: list[Content]) -> int:
    """Apply the authoring tariff to quantities; do not resolve battle effects."""
    kinds = enum("Kind", "game_data/skill_effect/skill_effect_data.gd")
    targets = enum("Target", "game_data/skill_effect/skill_effect_data.gd")
    quantities: dict[str, Decimal] = defaultdict(Decimal)
    for effect in effects:
        kind = effect.value("kind", kinds["DAMAGE"])
        duration = effect.value("duration")
        if duration == -1 or kind == kinds["ADD_STAT"]:
            raise ValueError(f"{effect.resource.path}: unpriced permanent or flat card effect {effect.identity}")
        target = effect.value("target", targets["OPPONENT"])
        scope = "mass_" if target in (targets["ALL_OPPONENTS"], targets["ALL_ALLIES"]) else "single_"
        damage = "magical" if effect.value("damage_type") else "physical"
        fixed = {kinds["SHIELD"]: "shield", kinds["SUMMON"]: "summon"}
        if kind in fixed:
            parameter = fixed[kind]
        elif kind == kinds["DAMAGE"]:
            parameter = scope + damage + "_damage"
        elif kind in (kinds["POISON"], kinds["VULNERABILITY"], kinds["BURN"]):
            parameter = scope + "periodic_" + damage + "_damage"
        elif kind == kinds["REFLECT"]:
            parameter = damage + "_reflect"
        elif kind in (kinds["MODIFY_STAT"], kinds["WEAKEN"]):
            parameter = scope + ("debuff" if kind == kinds["WEAKEN"] or effect.value("modifier_sign", -1) < 0 else "buff")
        else:
            parameter = scope + {kinds["HEAL"]: "heal", kinds["CLEANSE"]: "cleanse", kinds["FREEZE"]: "freeze", kinds["FROST"]: "freeze"}[kind]
        if kind in (kinds["DAMAGE"], kinds["POISON"], kinds["VULNERABILITY"], kinds["BURN"], kinds["REFLECT"]):
            quantity = Decimal(effect.fields.get("damage_multiplier", "1.0"))
        elif kind == kinds["HEAL"]:
            quantity = Decimal(effect.fields["heal_fraction"])
        elif kind == kinds["SHIELD"]:
            quantity = Decimal(effect.fields["shield_hp"])
        elif kind in (kinds["MODIFY_STAT"], kinds["WEAKEN"]):
            quantity = Decimal(effect.fields["stat_change_fraction"])
        else:
            quantity = Decimal(1)
        if kind in (kinds["FREEZE"], kinds["FROST"]):
            quantity = Decimal(duration)
        elif kind in (kinds["POISON"], kinds["VULNERABILITY"], kinds["BURN"], kinds["MODIFY_STAT"], kinds["WEAKEN"], kinds["REFLECT"]):
            quantity *= duration
        quantities[parameter] += quantity
    tariffs = constant("SKILL_EFFECT_PRICES")
    return sum(int((quantity * tariffs[parameter]).quantize(Decimal(1), rounding=ROUND_HALF_UP))
               for parameter, quantity in quantities.items())


def purchase_points(content: Content) -> int:
    if content.schema == "item_data.gd":
        return stat_points(content)
    total = effect_points(content.entries("effects"))
    pet = content.one("pet")
    if pet is not None:
        forms = pet.entries("actor")
        action_cost = max(effect_points(action.entries("effects")) for form in forms for action in form.entries("skills"))
        total = constant("PET_BASE_PRICE") + max(0, action_cost - constant("PET_INCLUDED_ACTION_COST"))
    return total


def level_income(level: Content) -> int:
    battle = level.battle_content()
    return battle.value("victory_coins", 0) + sum(
        enemy.value("money_reward", 3) for wave in battle.entries("waves") for enemy in wave.entries("enemies"))


class BalanceTest(unittest.TestCase):
    def test_authored_budgets(self) -> None:
        for table in ("ITEM_STAT_PRICES", "SKILL_EFFECT_PRICES"):
            for parameter, tariff in constant(table).items():
                self.assertTrue(parameter and isinstance(tariff, int) and tariff > 0, f"Constants.{table}: {parameter}={tariff}")
        for item in catalog("item", "item_data.gd"):
            with self.subTest(item=str(item.resource.path.relative_to(ROOT))):
                self.assertLessEqual(stat_points(item), constant("ITEM_BUDGETS")[item.value("rarity")])
        kinds = enum("SkillKind")
        effect_schema = "game_data/skill_effect/skill_effect_data.gd"
        damage_kind = enum("Kind", effect_schema)["DAMAGE"]
        effect_targets = enum("Target", effect_schema)
        opponent_targets = {effect_targets[name] for name in ("OPPONENT", "ALL_OPPONENTS")}
        magical = enum("DamageType", effect_schema)["MAGICAL"]
        for skill in catalog("skill", "skill_data.gd"):
            slot = skill.one("slot")
            table = ("ORDINARY_ATTACK_BUDGETS" if skill.value("ordinary_attack", False) else
                     "ULTIMATE_BUDGETS" if slot is not None and slot.value("kind") == kinds["ULTIMATE"] else
                     "ACTIVE_SKILL_BUDGETS" if slot is not None else "")
            if not table:
                continue
            with self.subTest(skill=str(skill.resource.path.relative_to(ROOT))):
                rarity = skill.value("rarity")
                self.assertLessEqual(purchase_points(skill), constant(table)[rarity], skill.identity)
                pet = skill.one("pet")
                if pet is not None:
                    for form in pet.entries("actor"):
                        self.assertLessEqual(stat_points(form, actor=True),
                                             constant("PET_STAT_BUDGETS")[rarity], form.identity)
                        for action in form.entries("skills"):
                            self.assertEqual(action.value("rarity"), rarity, action.identity)
                            self.assertLessEqual(effect_points(action.entries("effects")),
                                                 constant("PET_ACTION_BUDGETS")[rarity], action.identity)
                            self.assertTrue(any(
                                effect.value("kind") == damage_kind
                                and effect.value("target") in opponent_targets
                                and effect.value("damage_multiplier", 1.0) > 0
                                and form.value("magic" if effect.value("damage_type") == magical else "strength", 1) > 0
                                for effect in action.entries("effects")
                            ), f"{form.identity}: {action.identity} must deal direct damage to an enemy")

    def test_reward_catalogs(self) -> None:
        campaign = Content.read(ROOT / "game_data/campaign/main_campaign.tres")
        equipment = enum("EquipmentSlotKind")
        source = (ROOT / "globals/crafting.gd").read_text()
        shops = json.loads(source.split("const ITEMS:", 1)[1].split("= ", 1)[1].split("\n}", 1)[0].rstrip(",") + "}")
        regions = json.loads(source.split("const REGIONS:", 1)[1].split("= ", 1)[1].split("\n]", 1)[0].rstrip(",") + "]")
        self.assertCountEqual(regions, [zone.identity for zone in campaign.entries("zones")])
        rewarded: set[str] = set()
        kinds = enum("SkillKind")
        for index, zone in enumerate(campaign.entries("zones")):
            slots: set[int] = set()
            early_categories: set[int] = set()
            with self.subTest(zone=zone.identity):
                for level in zone.entries("levels"):
                    reward = level.one("reward")
                    if reward is None:
                        continue
                    self.assertNotIn(reward.identity, rewarded, f"Duplicate reward in {level.identity}")
                    rewarded.add(reward.identity)
                    self.assertEqual(reward.value("rarity"), index // constant("ZONES_PER_RARITY"), reward.identity)
                    self.assertNotEqual(reward.fields.get("archetypes", "Array[int]([])"), "Array[int]([])", reward.identity)
                    if reward.schema == "item_data.gd":
                        slots.add(reward.value("slot"))
                    elif not reward.value("ordinary_attack", False):
                        slot = reward.one("slot")
                        self.assertIsNotNone(slot, reward.identity)
                        if index == 0 and not level.value("is_boss", False):
                            early_categories.add(slot.value("kind"))
                self.assertEqual(slots, {equipment["HEAD"], equipment["HAND"]}, "Each island supplies headwear and a weapon")
                if index == 0:
                    self.assertEqual(early_categories, set(kinds.values()), "All charged categories open before the first boss")
        items = catalog("item", "item_data.gd")
        for region in regions[:len(enum("Element"))]:
            self.assertCountEqual([item.value("slot") for item in items if item.identity in shops[region]
                                   and item.value("slot") in (equipment["BODY"], equipment["FEET"])],
                                  [equipment["BODY"], equipment["FEET"]], region)
        library = Content.read(ROOT / "game_data/campaign/time_library.tres")
        keeper_rewards = library.string_array("equipment_reward_ids")
        self.assertTrue(keeper_rewards)
        self.assertEqual(len(set(keeper_rewards)), len(keeper_rewards))
        self.assertTrue(set(keeper_rewards) <= {item.identity for item in items})
        for item in items:
            if item.identity in keeper_rewards:
                self.assertEqual(item.value("rarity"), enum("Rarity")["MYTHIC"])
                self.assertIn(item.value("growth_stat"), set(enum("CombatStat").values()) - {enum("CombatStat")["NONE"]})
                self.assertNotIn(item.identity, rewarded)
            elif item.value("slot") in (equipment["BODY"], equipment["FEET"]):
                self.assertNotIn(item.identity, rewarded)
                self.assertEqual(sum(item.identity in shops[zone] for zone in regions[:5]), 1)
            else:
                self.assertIn(item.identity, rewarded)

    def test_enemy_support_content(self) -> None:
        support = enum("EnemyRole")["SUPPORT"]
        kinds = enum("Kind", "game_data/skill_effect/skill_effect_data.gd")
        targets = enum("Target", "game_data/skill_effect/skill_effect_data.gd")
        for enemy in catalog("enemy", "enemy_data.gd"):
            if enemy.value("role") != support:
                continue
            with self.subTest(enemy=enemy.identity):
                actions = enemy.entries("skills")
                self.assertEqual(len(actions), 1)
                skill = actions[0]
                self.assertIsNone(skill.one("slot"))
                self.assertTrue(skill.value("ranged", False))
                effects = skill.entries("effects")
                self.assertTrue(all(effect.value("target") == targets["ALL_ALLIES"] for effect in effects))
                self.assertTrue(all(effect.value("kind") not in (kinds["DAMAGE"], kinds["BURN"], kinds["POISON"], kinds["REFLECT"]) for effect in effects))
                self.assertGreaterEqual(sum(Decimal(effect.fields["heal_fraction"]) for effect in effects
                                            if effect.value("kind") == kinds["HEAL"]), Decimal("0.2"))
                self.assertTrue(any(effect.value("kind") == kinds["SHIELD"] or
                                    effect.value("kind") in (kinds["MODIFY_STAT"], kinds["ADD_STAT"]) and
                                    effect.value("modifier_sign", -1) > 0 for effect in effects))

    def test_island_income_funds_reward_choices(self) -> None:
        campaign = Content.read(ROOT / "game_data/campaign/main_campaign.tres")
        for zone in campaign.entries("zones"):
            with self.subTest(zone=zone.identity):
                levels = zone.entries("levels")
                lessons = [level_income(level) for level in levels if not level.value("is_boss", False)]
                bosses = [level_income(level) for level in levels if level.value("is_boss", False)]
                rewards = [reward for level in levels if (reward := level.one("reward")) is not None]
                prices = [purchase_points(reward) for reward in rewards]
                income, cost = sum(lessons) + sum(bosses), sum(prices)
                self.assertGreaterEqual(income * 100, cost * 70, f"income={income}, rewards={cost}")
                self.assertGreaterEqual(sum(lessons[:2]), prices[0], "First reward must be affordable within two lessons")
                self.assertGreaterEqual(sum(lessons) * 100, income * 70, "Coins must arrive before the boss")
                for boss in bosses:
                    self.assertGreater(boss, max(lessons), "Boss must pay more than an ordinary lesson")
                balance, count = income, 0
                for price in sorted(prices):
                    if price > balance:
                        break
                    balance -= price
                    count += 1
                self.assertGreaterEqual(count * 100, len(prices) * 70, "At least 70% of inexpensive rewards must be affordable")


if __name__ == "__main__":
    unittest.main()
