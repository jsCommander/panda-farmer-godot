class_name BossPhaseData extends Resource

# --- Exports ---

@export var boss: CombatantData
@export var helpers: Array[CombatantData] = []
@export var attack_particle: Texture2D
## Optional body/tick artwork for poison inflicted during this phase.
@export var poison_particle: Texture2D
## Generic phase presentation artwork; null preserves the approved forest leaves.
@export var transition_particle: Texture2D
@export_range(0.5, 3.0) var transformation_duration: float = 1.6

# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if boss == null:
		errors.append("Boss phase needs a combatant.")
	else:
		errors.append_array(boss.validate())
		if boss.texture == null or boss.defeated_texture == null:
			errors.append("Boss phase needs standing and weakened artwork.")
	if helpers.is_empty() or helpers.size() > 4 or attack_particle == null:
		errors.append("Boss phase needs 1–4 helpers and attack artwork.")
	for helper: CombatantData in helpers:
		if helper == null:
			errors.append("Boss helper is missing.")
		else:
			errors.append_array(helper.validate())
	return errors
