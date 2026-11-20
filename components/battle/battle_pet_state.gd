class_name BattlePetState extends RefCounted

# --- State ---

var data: PetData
var form: int = 0
var actor: BattleCombatantState = BattleCombatantState.new()

# --- Public ---

func summon(content: PetData, owner_summoning: int) -> void:
	if data == null:
		data = content
		var pool: Array[int] = [data.forms[0].max_health]
		actor.configure(data.forms[0], pool, 0)
	elif form < data.forms.size() - 1:
		form += 1
		actor.data = data.forms[form]
	else:
		actor.health = actor.data.max_health
		return
	actor.health = actor.data.max_health
	refresh(owner_summoning)


func refresh(owner_summoning: int) -> void:
	actor.base_strength = data.forms[form].strength + floori(owner_summoning * data.summoning_scaling)


func finish_answer(turn: int, previous: Dictionary[int, BattleStatusEffect]) -> void:
	actor.apply_snapshot(BattleBalance.tick(actor, SkillEffectData.Kind.WEAKEN, previous, turn).caster)
	actor.apply_snapshot(BattleBalance.tick_modifiers(actor, previous, turn))


func snapshot() -> BattlePetState:
	var result: BattlePetState = BattlePetState.new()
	result.data = data
	result.form = form
	result.actor = actor.snapshot()
	return result


func apply_snapshot(source: BattlePetState) -> void:
	data = source.data
	form = source.form
	actor.apply_snapshot(source.actor)
