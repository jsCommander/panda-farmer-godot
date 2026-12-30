class_name PetPen extends Control

# --- @onready ---

@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var DR: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
@onready var AM: GameAudioManager = Services.require(Constants.SERVICE_AUDIO) as GameAudioManager
@onready var yard: Control = %Yard
@onready var title: Label = %Title
@onready var description: Label = %Description
@onready var take: Button = %Take
@onready var marker: TextureRect = %Marker

# --- State ---

var animals: Dictionary[String, Button] = {}
var _rigs: Dictionary[String, BaseEnemyRig] = {}
var _selected: SkillData

# --- Lifecycle ---

func _ready() -> void:
	take.pressed.connect(_on_take)

# --- Handlers ---

func _on_take() -> void:
	SB.skill_equip_requested.emit("pet", _selected.id)
	if PD.player.skill_slot("pet").skill == _selected:
		AM.play_ui_sfx(Constants.Sfx.CONFIRM)
		_refresh()


func _on_selected(skill: SkillData) -> void:
	_selected = skill
	AM.play_ui_sfx(Constants.Sfx.MAGIC)
	_refresh()
	var jump: Tween = create_tween()
	var rig: BaseEnemyRig = _rigs[skill.id]
	jump.tween_property(rig, "position:y", -28.0, 0.13).as_relative()
	jump.tween_property(rig, "position:y", 28.0, 0.15).as_relative()

# --- Public ---

func visit() -> void:
	for animal: Button in animals.values():
		animal.queue_free()
	animals.clear()
	_rigs.clear()
	_selected = PD.player.skill_slot("pet").skill
	var owned: Array[SkillData] = DR.find_skills(PD.player.skill_slot("pet").accepts)
	owned = owned.filter(func(skill: SkillData) -> bool: return skill.id in PD.campaign.owned_skill_ids)
	for skill: SkillData in owned:
		if _selected == null:
			_selected = skill
		var animal: Button = Button.new()
		animal.flat = true
		animal.accessibility_name = skill.display_name
		animal.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		animal.pressed.connect(_on_selected.bind(skill))
		yard.add_child(animal)
		animals[skill.id] = animal
		var actor: EnemyData = skill.pet.actor
		var rig: BaseEnemyRig = actor.rig_scene.instantiate() as BaseEnemyRig
		_rigs[skill.id] = rig
		var shade: Sprite2D = GroundedSprite.flat_shadow(220 if owned.size() <= 4 else 150)
		animal.add_child(shade)
		animal.add_child(rig)
		rig.configure(actor.body_parts, 0.72 if owned.size() <= 4 else 0.48, true)
		rig.position = Vector2(135, 250)
		shade.position = rig.position
		animal.size = Vector2(270, 260)
	for i: int in animals.size():
		var row: int = i / 5
		var count: int = mini(5, animals.size() - row * 5)
		var animal: Button = animals.values()[i]
		animal.position = Vector2(825 + (i % 5 - (count - 1) * 0.5) * 295,
			278 if animals.size() <= 5 else 137 + row * 258)
	_refresh()
	show()

# --- Private ---

func _refresh() -> void:
	marker.visible = _selected != null
	take.visible = _selected != null and PD.player.skill_slot("pet").skill != _selected
	if _selected == null:
		title.text = "Вольер пока пуст"
		description.text = "Купи у торговца рецепт питомца и отнеси его кузнецу."
		return
	marker.position = animals[_selected.id].position + Vector2(94, 246)
	title.text = _selected.display_name + ("" if take.visible else " · С тобой")
	description.text = _selected.description + "\n" + SkillText.behavior(_selected.pet.actor.skills[0])
