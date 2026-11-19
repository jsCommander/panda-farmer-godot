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
		actor.configure(data.forms[0], pool, 0, 0)
	elif form < data.forms.size() - 1:
		form += 1
		actor.data = data.forms[form]
	else:
		actor.health = actor.data.max_health
		return
	actor.health = actor.data.max_health
	refresh(owner_summoning)


func refresh(owner_summoning: int) -> void:
	actor.base_attack = data.forms[form].attack + floori(owner_summoning * data.summoning_scaling)


func finish_answer(turn: int, previous: Dictionary[int, BattleStatusEffect]) -> void:
	SkillEffectResolver.tick(actor, SkillEffectData.Kind.WEAKEN, previous, turn)
	SkillEffectResolver.tick_modifiers(actor, previous, turn)
