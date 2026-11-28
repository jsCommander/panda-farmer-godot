class_name Constants extends RefCounted

# --- Enums ---

enum BattleState { AWAITING_ANSWER, RESOLVING, VICTORY, DEFEAT }
enum BattleTurnType { PLAYER_ATTACK, ENEMY_ATTACK, PLAYER_SKILL }
enum BattleOutcome { ACTIVE, VICTORY, DEFEAT }
enum BattleEventType { SKILL_USED, HEALTH_CHANGED, DAMAGE_ABSORBED, EFFECT_TICKED, STATUS_APPLIED, STATUS_CHANGED, STATUS_REMOVED, ACTION_BLOCKED, ACTOR_DEFEATED, ACTOR_SPAWNED, WAVE_STARTED, BATTLE_FINISHED, ACTOR_FORM_CHANGED }
enum Sfx { HIT, BLOCK, COUNTER, WIN, LOSE, COIN, CLICK, HOVER, PURCHASE, EQUIP, MENU_OPEN, MENU_CLOSE, DASH, SPAWN, SKILL_ATTACK, SKILL_SUPPORT, ULTIMATE, BURN, POISON, FREEZE, CORRECT, FOOTSTEP, LANDING, ISLAND_CHARGE, ISLAND_REVEAL }
enum Music { MAP, BATTLE }
enum EquipmentSlotKind { HEAD, HAND }
enum Rarity { COMMON = 0, UNCOMMON = 1, RARE = 2, EPIC = 3, LEGENDARY = 4, MYTHIC = 5 }
enum BuildArchetype { WARRIOR_SINGLE = 0, WARRIOR_MULTI = 1, WARRIOR_DEFENSE = 2, MAGE_SINGLE = 3, MAGE_MULTI = 4, MAGE_DEFENSE = 5 }
enum EnemyRole { WARRIOR, MAGE, TANK, BOSS }
enum EnemySpecialRule { ALTERNATE, WOUNDED_ALLY }
enum SkillEffectType { LIGHTNING, FIREBALL, SHIELD, HEAL, ICE, DRAIN, METEOR, RENEWAL, THORNS, CHAIN, POISON, IMPACT }
enum SkillKind { ATTACK, SUPPORT, ULTIMATE, TACTIC }
enum SkillTrigger { CORRECT_ANSWER, CORRECT_CHARGE, MISTAKE_CHARGE, COMBO_CHARGE }
# Explicit values keep authored Resource stat IDs stable.
enum CombatStat { NONE, STRENGTH, MAGIC, PHYSICAL_DEFENSE = 4, MAGIC_DEFENSE = 7 }
enum DamageSymbol { DEFAULT, PHYSICAL, MAGICAL, POISON, FIRE, BLEEDING, WATER, LIGHTNING, WIND }
enum TargetRule { FIRST_ALIVE, HIGHEST_HEALTH, LOWEST_HEALTH, UNAFFLICTED }
enum DevConsoleCommand { RESET_PROGRESS, GRANT_RESOURCES, RESET_PURCHASES, REVEAL_CODEX, RESET_CODEX }
enum LearningTag {
	ENGLISH = 0, NOUNS = 1, ADJECTIVES = 2, VERBS = 3, WORDS_IN_CONTEXT = 4,
	MATH = 5, COUNTING = 6, WORLD = 7, QUIZ = 8, REVIEW = 9,
}

# --- Constants ---

const SECONDS_PER_DAY: int = 86_400
const LEARNING_CONFIDENT_MIN_ANSWERS: int = 3
const LEARNING_CONFIDENT_ACCURACY: float = 80.0
const ZONES_PER_RARITY: int = 3
const RARITY_NAMES: Array[String] = ["Обычный", "Необычный", "Редкий", "Эпический", "Легендарный", "Мифический"]
const ORDINARY_ATTACK_BUDGETS: Array[int] = [100, 200, 300, 400, 500, 600]
const ACTIVE_SKILL_BUDGETS: Array[int] = [200, 400, 600, 800, 1000, 1200]
const ULTIMATE_BUDGETS: Array[int] = [1000, 2000, 3000, 4000, 5000, 6000]
const ARCHETYPE_NAMES: Array[String] = [
	"Воин — атака одного", "Воин — атака многих", "Воин — защита",
	"Маг — атака одного", "Маг — атака многих", "Маг — защита",
]

const MAP_SCENE: String = "res://levels/world/world_map.tscn"
const BATTLE_SCENE: String = "res://levels/battle/battle_level.tscn"
const MAX_ENEMIES: int = 6
const FORM_ACTOR_SLOT: int = 4
const BATTLE_PLAYER_SLOT: int = -1
const BATTLE_PET_SLOT: int = -2
const BATTLE_NO_SLOT: int = -3
const MAX_SHIELD: int = 5
const MAX_STAT_MODIFIER: float = 0.5
const MISTAKE_DAMAGE: int = 1
const MAX_MONEY: int = 2_000_000_000
const APPROACH_DURATION: float = 0.22
const IMPACT_DURATION: float = 0.12
const RETURN_DURATION: float = 0.20
const FEEDBACK_DURATION: float = 0.10
const SKILL_DURATION: float = 0.55
const ULTIMATE_DURATION: float = 0.85
const IMPACT_EFFECT_DURATION: float = 0.40
const STATUS_TICK_DURATION: float = 0.30
const WAVE_TRANSITION_DURATION: float = 0.45
const SHAKE_STRENGTH: float = 4.0
const HIDDEN_MAP_TITLE: String = "???"
const DEV_MONEY: int = 1_000_000
const STAT_IDS: Array[String] = ["max_health", "strength", "physical_defense", "magic_defense", "magic"]
const STAT_NAMES: Array[String] = ["Здоровье", "Сила", "Физическая защита", "Магическая защита", "Интеллект"]


# --- Public ---

static func is_dev_console_enabled() -> bool:
	# Debug exports are not editor runs; custom feature tags cannot enable this in a template.
	return OS.has_feature("editor_runtime") and not OS.has_feature("template") and not Engine.is_editor_hint()


static func is_dev_console_shortcut(event: InputEvent) -> bool:
	return is_dev_console_enabled() and event is InputEventKey and event.pressed and not event.echo \
		and not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed \
		and (event.physical_keycode == KEY_QUOTELEFT or event.keycode in [KEY_QUOTELEFT, KEY_ASCIITILDE])
