class_name LearningTopicRow extends PanelContainer

# --- Constants ---

const STATUS_THEMES: Dictionary[String, StringName] = {
	"В процессе": &"CatalogStatusLearning",
	"Выучено": &"CatalogStatusLearned",
	"Закрыта": &"CatalogStatusLocked",
}

# --- @onready ---

@onready var title: Label = %TopicTitle
@onready var status: Label = %Status
@onready var questions: Label = %Questions
@onready var answers: Label = %Answers

# --- State ---

var topic_id: String = ""

# --- Public ---

func configure(topic: LearningTopic, progress: Dictionary[String, QuestionProgress], available: bool) -> void:
	topic_id = topic.id
	title.text = topic.title if available else "???"
	status.visible = true
	questions.visible = available
	answers.visible = available
	answers.text = ""
	status.text = "Закрыта"
	status.theme_type_variation = STATUS_THEMES[status.text]
	questions.text = ""
	answers.tooltip_text = ""
	accessibility_name = "???, Закрыта"
	if available:
		var columns: Dictionary[String, String] = LearningText.topic_columns(topic, progress)
		answers.text = columns.answers
		status.text = columns.status
		status.theme_type_variation = STATUS_THEMES[status.text]
		questions.text = columns.questions
		answers.tooltip_text = "Нет ответов" if answers.text == "—" else ""
		accessibility_name = "%s, вопросов в теме %s, правильных ответов: %s, статус: %s" % [
			title.text, questions.text, answers.text if answers.text != "—" else "нет ответов", status.text]
