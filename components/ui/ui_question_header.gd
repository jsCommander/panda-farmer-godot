extends GridContainer

# --- @onready ---

@onready var prompt: Label = %PromptLabel
@onready var panel: PanelContainer = %QuestionPanel
@onready var answers: BattleAnswers = %Answers

# --- Public ---

func set_prompt(text: String) -> void:
	prompt.text = text
	var length: int = text.length()
	prompt.add_theme_font_size_override("font_size", 40 if length > 30 else (54 if length > 16 else 72))
