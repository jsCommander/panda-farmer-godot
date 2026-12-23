class_name Constants extends RefCounted

# --- Enums ---

enum BattleState { AWAITING_ANSWER, RESOLVING, VICTORY, DEFEAT }
enum BattleTurnType { PLAYER_ATTACK, ENEMY_ATTACK, PLAYER_SKILL }
enum BattleOutcome { ACTIVE, VICTORY, DEFEAT }
enum LevelState { LOCKED = -1, UNLOCKED = 0, COMPLETED = 1, GOLD = 2 }
enum BattleEventType { SKILL_USED, HEALTH_CHANGED, DAMAGE_ABSORBED, EFFECT_TICKED, STATUS_APPLIED, STATUS_CHANGED, STATUS_REMOVED, ACTION_BLOCKED, ACTOR_DEFEATED, ACTOR_SPAWNED, WAVE_STARTED, BATTLE_FINISHED, ACTOR_FORM_CHANGED }
enum EquipmentSlotKind { HEAD, HAND }
enum Rarity { COMMON = 0, UNCOMMON = 1, RARE = 2, EPIC = 3, LEGENDARY = 4, MYTHIC = 5 }
enum BuildArchetype { WARRIOR_SINGLE = 0, WARRIOR_MULTI = 1, WARRIOR_DEFENSE = 2, MAGE_SINGLE = 3, MAGE_MULTI = 4, MAGE_DEFENSE = 5 }
enum EnemyRole { DAMAGE, SUPPORT, TANK, BOSS }
enum SkillEffectType { LIGHTNING, FIREBALL, SHIELD, HEAL, ICE, DRAIN, METEOR, RENEWAL, THORNS, CHAIN, POISON, IMPACT }
enum SkillKind { ATTACK, SUPPORT, ULTIMATE, PET }
enum SkillTrigger { CORRECT_ANSWER, CORRECT_CHARGE, MISTAKE_CHARGE, COMBO_CHARGE }
# Явные значения сохраняют ID характеристик в авторских ресурсах.
enum CombatStat { NONE, STRENGTH, MAGIC, PHYSICAL_DEFENSE = 4, MAGIC_DEFENSE = 7 }
enum DamageSymbol { DEFAULT, PHYSICAL, MAGICAL, POISON, FIRE, BLEEDING, WATER, LIGHTNING, WIND }
enum TargetRule { FIRST_ALIVE, HIGHEST_HEALTH, LOWEST_HEALTH, UNAFFLICTED }
enum DevConsoleCommand { RESET_PROGRESS, GRANT_RESOURCES, RESET_PURCHASES, REVEAL_CODEX, RESET_CODEX }
enum LearningTag {
	ENGLISH = 0, NOUNS = 1, ADJECTIVES = 2, VERBS = 3, WORDS_IN_CONTEXT = 4,
	MATH = 5, COUNTING = 6, WORLD = 7, QUIZ = 8, REVIEW = 9,
	GEORGIAN = 10, READING = 11,
}

# --- Constants ---

class Sfx:
	const CLICK: AudioStream = preload("res://assets/audio/sfx/ui_click.wav")
	const HOVER: AudioStream = preload("res://assets/audio/sfx/ui_hover.wav")
	const MENU_OPEN: AudioStream = preload("res://assets/audio/sfx/ui_open.wav")
	const MENU_CLOSE: AudioStream = preload("res://assets/audio/sfx/ui_back.wav")
	const CONFIRM: AudioStream = preload("res://assets/audio/sfx/ui_confirm.wav")
	const DASH: AudioStream = preload("res://assets/audio/sfx/whoosh.wav")
	const LANDING: AudioStream = preload("res://assets/audio/sfx/landing.wav")
	const FOOTSTEP: AudioStream = preload("res://assets/audio/sfx/footstep.wav")
	const MAGIC: AudioStream = preload("res://assets/audio/sfx/magic.wav")
	const HIT: AudioStream = preload("res://assets/audio/sfx/hit.wav")
	const CORRECT: AudioStream = preload("res://assets/audio/sfx/correct.wav")
	const INCORRECT: AudioStream = preload("res://assets/audio/sfx/incorrect.wav")
	const COMPLETE: AudioStream = preload("res://assets/audio/sfx/complete.wav")
	const REWARD: AudioStream = preload("res://assets/audio/sfx/reward.wav")


const SERVICE_SIGNAL_BUS: StringName = &"SB"
const SERVICE_DATA_REGISTRY: StringName = &"DR"
const SERVICE_SAVE_DATA: StringName = &"SD"
const SERVICE_PLAYER_STATE: StringName = &"PD"
const SERVICE_AUDIO: StringName = &"AM"

const EQUIPMENT_LEVEL_XP: int = 10
const MAX_PROGRESSION_COUNTER: int = 2_000_000_000
const MAX_COMBAT_SCALING: float = 1_000_000.0
const SKILL_LEVEL_XP: int = 10
const ORDINARY_ATTACK_LEVEL_XP: int = 40
const SECONDS_PER_DAY: int = 86_400
const DEFAULT_LEARNING_LANGUAGE: String = "en"
const LEARNING_CONFIDENT_MIN_ANSWERS: int = 3
const LEARNING_CONFIDENT_ACCURACY: float = 80.0
const ZONES_PER_RARITY: int = 3
const RARITY_NAMES: Array[String] = ["Обычный", "Необычный", "Редкий", "Эпический", "Легендарный", "Мифический"]
const ORDINARY_ATTACK_BUDGETS: Array[int] = [100, 200, 300, 400, 500, 600]
const ACTIVE_SKILL_BUDGETS: Array[int] = [200, 400, 600, 800, 1000, 1200]
const ITEM_BUDGETS: Array[int] = ACTIVE_SKILL_BUDGETS
const PET_ACTION_BUDGETS: Array[int] = ORDINARY_ATTACK_BUDGETS
const PET_STAT_BUDGETS: Array[int] = [160, 240, 320, 400, 480, 560]
const PET_FORM_STAT_PERCENTAGES: Array[int] = [100, 130, 160]
const SUMMON_INCLUDED_ACTION_COST: int = 100
const SUMMON_INCLUDED_EMPOWERMENT_COST: int = 200
const ITEM_STAT_PRICES: Dictionary[String, int] = {
	"health_bonus": 8, "strength_bonus": 40, "magic_bonus": 40,
	"physical_defense_bonus": 16, "magic_defense_bonus": 16,
}
# Цена за множитель урона, долю здоровья/характеристики, HP щита или действие.
const SKILL_EFFECT_PRICES: Dictionary[String, int] = {
	"single_physical_damage": 100,
	"single_magical_damage": 100,
	"mass_physical_damage": 250,
	"mass_magical_damage": 250,
	"single_periodic_physical_damage": 80,
	"single_periodic_magical_damage": 80,
	"mass_periodic_physical_damage": 240,
	"mass_periodic_magical_damage": 240,
	"single_heal": 1000,
	"mass_heal": 2000,
	"single_buff": 100,
	"mass_buff": 200,
	"single_debuff": 100,
	"mass_debuff": 300,
	"physical_reflect": 80,
	"magical_reflect": 80,
	"shield": 25,
	"single_freeze": 300,
	"mass_freeze": 900,
	"summon": 200,
	"single_cleanse": 100,
	"mass_cleanse": 200,
}
const ULTIMATE_BUDGETS: Array[int] = [400, 800, 1200, 1600, 2000, 2400]

const WORLD_MAP: MapData = preload("res://game_data/campaign/world_map.tres")
const BATTLE_SCENE: String = "res://levels/battle/battle_level.tscn"
const MAX_ENEMIES: int = 6
const MAX_BOSS_ENEMIES: int = 5
const FORM_ACTOR_SLOT: int = 4
const BATTLE_PLAYER_SLOT: int = -1
const BATTLE_PET_SLOT: int = -2
const BATTLE_NO_SLOT: int = -3
const PET_FORM_HEIGHTS: Array[float] = [120.0, 160.0, 200.0]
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
	# Отладочный экспорт — не запуск из редактора; теги не включают консоль в шаблоне экспорта.
	return OS.has_feature("editor_runtime") and not OS.has_feature("template") and not Engine.is_editor_hint()


static func is_dev_console_shortcut(event: InputEvent) -> bool:
	return is_dev_console_enabled() and event is InputEventKey and event.pressed and not event.echo \
		and not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed \
		and (event.physical_keycode == KEY_QUOTELEFT or event.keycode in [KEY_QUOTELEFT, KEY_ASCIITILDE])
