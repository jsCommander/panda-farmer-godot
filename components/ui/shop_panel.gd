extends Control

# --- Constants ---

const CARD: PackedScene = preload("res://components/ui/choice_card.tscn")

# --- @onready ---

@onready var grid: GridContainer = %ItemGrid

# --- Lifecycle ---

func _ready() -> void:
	SB.shop_requested.connect(_on_open_requested)
	SB.profile_changed.connect(_refresh)
	%CloseButton.pressed.connect(hide)
	%RemoveHeadButton.pressed.connect(func() -> void: SB.cosmetic_unequip_requested.emit(Constants.CosmeticSlot.HEAD))
	%RemoveHandButton.pressed.connect(func() -> void: SB.cosmetic_unequip_requested.emit(Constants.CosmeticSlot.HAND))
	hide()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		hide()

# --- Handlers ---

func _on_open_requested() -> void:
	_refresh()
	show()

# --- Private ---

func _refresh() -> void:
	%ShopCoins.text = "●  %d монет" % PD.profile.coins
	%EquipmentAttack.text = str(DR.campaign.zones[0].encounter.hit_damage + EquipmentUtils.attack(PD.profile, DR.cosmetics))
	%EquipmentDefense.text = str(EquipmentUtils.defense(PD.profile, DR.cosmetics))
	%RemoveHeadButton.disabled = not PD.profile.equipped_cosmetics.has(Constants.CosmeticSlot.HEAD)
	%RemoveHandButton.disabled = not PD.profile.equipped_cosmetics.has(Constants.CosmeticSlot.HAND)
	for child: Node in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	var items: Array[CosmeticData] = []
	items.assign(DR.cosmetics.values())
	items.sort_custom(func(a: CosmeticData, b: CosmeticData) -> bool: return a.price < b.price)
	for item: CosmeticData in items:
		var card: ChoiceCard = CARD.instantiate()
		grid.add_child(card)
		var slot: String = "На голову" if item.slot == Constants.CosmeticSlot.HEAD else "В руку"
		card.configure(item.display_name, slot + "\n" + item.description, item.texture)
		card.set_stats(item.attack_bonus, item.defense_bonus)
		var owned: bool = PD.profile.owned_cosmetics.has(item.id)
		var equipped: bool = PD.profile.equipped_cosmetics.get(item.slot, "") == item.id
		if owned:
			card.set_action("Надето" if equipped else "Надеть", equipped)
			card.activated.connect(func() -> void: SB.cosmetic_equip_requested.emit(item.id))
		else:
			if PD.profile.total_stars() < item.required_stars:
				card.set_action("Нужно %d ★" % item.required_stars, true)
				continue
			var affordable: bool = PD.profile.coins >= item.price
			card.set_action("Купить · %d ●" % item.price if affordable else "Нужно %d ●" % item.price, not affordable)
			card.activated.connect(func() -> void: SB.cosmetic_purchase_requested.emit(item.id))
