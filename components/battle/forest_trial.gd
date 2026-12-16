class_name ForestTrial extends RefCounted

class Fighter extends RefCounted:
	var kind: int
	var slot: int
	var ally: bool
	var hp: int
	var max_hp: int
	var power: int
	var initiative: int
	var shield: int

class Action extends RefCounted:
	var target: Fighter
	var healing: bool

# --- Enums ---

enum Kind { STUMP, GOBLIN, MUSHROOM, SPROUT }
enum Gear { NONE, HAMMER, STAFF }
enum Skill { STRIKE, HEAL, ULTIMATE }

# --- Constants ---

const NAMES: Array[String] = ["Пень", "Гоблин", "Гриб", "Росток"]
const ROLES: Array[String] = ["Защитник", "Боец", "Лекарь", "Боец"]
const ART: Array[Texture2D] = [
	preload("res://assets/battle/enemies/forest_stump.png"),
	preload("res://assets/battle/enemies/forest_goblin.png"),
	preload("res://assets/battle/enemies/forest_mushroom_round.png"),
	preload("res://assets/battle/pets/forest/form_1.png"),
]
const GEAR_NAMES: Array[String] = ["Без предмета", "Корнелом · удар +2", "Посох чащи · лечение +2"]
const SKILL_NAMES: Array[String] = ["Удар", "Лечение", "Ульта"]
const COSTS: Array[int] = [1, 1, 3]
const MAX_CHARGES: int = 5
const BARK_SHIELD: int = 2
const DEFAULT_ROSTER: Array[int] = [Kind.STUMP, Kind.GOBLIN, Kind.MUSHROOM, Kind.SPROUT]
const HP: Array[int] = [14, 9, 8, 8]
const POWER: Array[int] = [2, 3, 2, 3]
const INITIATIVE: Array[int] = [2, 4, 5, 3]

# --- State ---

var allies: Array[Fighter] = []
var enemies: Array[Fighter] = []
var charges: int = 0
var streak: int = 0
var gear: int

# --- Lifecycle ---

func _init(roster: Array[int], equipment: int, advanced: bool, leader: int) -> void:
	gear = equipment
	var opponents: Array[int] = [leader, -1, Kind.MUSHROOM, -1, -1, -1]
	if advanced:
		opponents.assign([Kind.STUMP, leader, Kind.MUSHROOM, Kind.GOBLIN, Kind.SPROUT, Kind.GOBLIN])
	elif leader == Kind.MUSHROOM:
		opponents[2] = Kind.GOBLIN
	for slot: int in range(DEFAULT_ROSTER.size()):
		allies.append(_fighter(roster[slot], slot, true, 0))
	for slot: int in range(opponents.size()):
		enemies.append(_fighter(opponents[slot], slot, false, 3 if advanced else 0))


# --- Public ---

func earn(correct: bool) -> int:
	streak = streak + 1 if correct else 0
	var reward: int = 3 if streak > 0 and streak % 3 == 0 else int(correct)
	var previous: int = charges
	charges = mini(MAX_CHARGES, charges + reward)
	return charges - previous


func initiative_order() -> Array[Fighter]:
	var order: Array[Fighter] = []
	for fighter: Fighter in allies + enemies:
		if fighter != null and fighter.hp > 0:
			order.append(fighter)
	order.sort_custom(func(a: Fighter, b: Fighter) -> bool:
		if a.initiative != b.initiative:
			return a.initiative > b.initiative
		if a.ally != b.ally:
			return a.ally
		return a.slot < b.slot)
	return order


func act(fighter: Fighter) -> Action:
	var own: Array[Fighter] = allies if fighter.ally else enemies
	var other: Array[Fighter] = enemies if fighter.ally else allies
	var target: Fighter = wounded(own) if fighter.kind == Kind.MUSHROOM else null
	var action: Action = Action.new()
	if target != null:
		action.target = target
		action.healing = true
		_heal(target, fighter.power)
		return action
	target = front(other)
	if target == null:
		return null
	action.target = target
	_hit(target, fighter.power)
	if fighter.kind == Kind.STUMP:
		fighter.shield = BARK_SHIELD
	return action


func cast(skill: int) -> Array[Fighter]:
	var targets: Array[Fighter] = []
	if charges < COSTS[skill]:
		return targets
	match skill:
		Skill.STRIKE:
			var target: Fighter = front(enemies)
			_hit(target, 4 + (2 if gear == Gear.HAMMER else 0))
			targets.append(target)
		Skill.HEAL:
			var target: Fighter = wounded(allies)
			if target == null:
				return targets
			_heal(target, 4 + (2 if gear == Gear.STAFF else 0))
			targets.append(target)
		Skill.ULTIMATE:
			for target: Fighter in enemies:
				if target != null and target.hp > 0:
					_hit(target, 5)
					targets.append(target)
	charges -= COSTS[skill]
	return targets


func front(team: Array[Fighter]) -> Fighter:
	for fighter: Fighter in team:
		if fighter != null and fighter.hp > 0:
			return fighter
	return null


func wounded(team: Array[Fighter]) -> Fighter:
	var target: Fighter
	for fighter: Fighter in team:
		if fighter == null or fighter.hp <= 0 or fighter.hp == fighter.max_hp:
			continue
		if target == null or float(fighter.hp) / fighter.max_hp < float(target.hp) / target.max_hp:
			target = fighter
	return target


# --- Private ---

func _fighter(kind: int, slot: int, ally: bool, bonus_health: int) -> Fighter:
	if kind < 0:
		return null
	var fighter: Fighter = Fighter.new()
	fighter.kind = kind
	fighter.slot = slot
	fighter.ally = ally
	fighter.max_hp = HP[kind] + bonus_health
	fighter.hp = fighter.max_hp
	fighter.power = POWER[kind]
	fighter.initiative = INITIATIVE[kind]
	return fighter


func _hit(target: Fighter, power: int) -> void:
	var absorbed: int = mini(power, target.shield)
	target.shield -= absorbed
	target.hp = maxi(0, target.hp - (power - absorbed))


func _heal(target: Fighter, power: int) -> void:
	target.hp = mini(target.max_hp, target.hp + power)
