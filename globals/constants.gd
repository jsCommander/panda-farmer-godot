class_name Constants extends RefCounted

# --- Enums ---

enum BattleState { AWAITING_ANSWER, RESOLVING, VICTORY, DEFEAT, CHOOSING_CHALLENGE, BOSS_TRANSITION, BOSS_SUMMONING }
enum Sfx { HIT, BLOCK, COUNTER, WIN, LOSE, COIN, CLICK, HOVER, PURCHASE, EQUIP, MENU_OPEN, MENU_CLOSE, DASH, SPAWN, SKILL_ATTACK, SKILL_SUPPORT, ULTIMATE, BURN, POISON, FREEZE, CORRECT, FOOTSTEP, LANDING }
enum Music { MAP, BATTLE }
enum EquipmentSlotKind { HEAD, HAND }
enum SkillVisual { LIGHTNING, FIREBALL, SHIELD, HEAL, ICE, DRAIN, METEOR, RENEWAL, THORNS, CHAIN, POISON }
enum SkillKind { ATTACK, SUPPORT, ULTIMATE }
enum CombatStat { NONE, STRENGTH, MAGIC, SUMMONING, DEFENSE, OUTGOING_DAMAGE, DOT_VULNERABILITY }
enum TargetRule { FIRST_ALIVE, HIGHEST_HEALTH, LOWEST_HEALTH, UNAFFLICTED }
enum DevConsoleCommand { RESET_PROGRESS, GRANT_RESOURCES, RESET_PURCHASES, REVEAL_CODEX, RESET_CODEX }

# --- Constants ---

const MAP_SCENE: String = "res://levels/world/world_map.tscn"
const BATTLE_SCENE: String = "res://levels/battle/battle_level.tscn"
const BOSS_SLOT: int = 4
const HIDDEN_MAP_TITLE: String = "???"
const DEV_MONEY: int = 1_000_000
const STAT_IDS: Array[String] = ["max_health", "strength", "defense", "magic", "summoning"]


# --- Public ---

static func is_dev_console_enabled() -> bool:
	# Debug exports are not editor runs; custom feature tags cannot enable this in a template.
	return OS.has_feature("editor_runtime") and not OS.has_feature("template") and not Engine.is_editor_hint()


static func is_dev_console_shortcut(event: InputEvent) -> bool:
	return is_dev_console_enabled() and event is InputEventKey and event.pressed and not event.echo \
		and not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed \
		and (event.physical_keycode == KEY_QUOTELEFT or event.keycode in [KEY_QUOTELEFT, KEY_ASCIITILDE])
