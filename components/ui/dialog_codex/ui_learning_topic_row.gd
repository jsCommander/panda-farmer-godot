class_name LearningTopicRow extends PanelContainer

# --- Constants ---

const STATUS_THEMES: Dictionary[String, StringName] = {
	"В процессе": &"CatalogStatusLearning",
	"Выучено": &"CatalogStatusLearned",
	"Закрыта": &"CatalogStatusLocked",
	"Впереди": &"CatalogStatusLocked",
}

# --- @onready ---

@onready var title: Label = %TopicTitle
@onready var status: Label = %Status
@onready var questions: Label = %Questions
@onready var answers: Label = %Answers

# --- State ---

var topic_id: String = ""

# --- Public ---

func configure_block(course: QuestionPicker, index: int) -> void:
	topic_id = "block_%d" % (index + 1)
	var block: Array[QuestionPicker.Word] = course.block_words(index)
	var complete: bool = index < course.completed_blocks
	var available: bool = index <= course.completed_blocks
	var labels: PackedStringArray = []
	var learned: int = 0
	var shown: int = 0
	var correct: int = 0
	for word: QuestionPicker.Word in block:
		labels.append(word.variants[0].correct_answer)
		learned += int(complete or word.learned())
		shown += word.shown
		correct += word.correct
	title.text = "Блок %d" % (index + 1)
	if available:
		title.text += " · " + ", ".join(labels)
	questions.visible = available
	answers.visible = available
	questions.text = "%d из %d" % [learned, block.size()]
	answers.text = LearningText.accuracy(shown, correct)
	status.text = "Выучено" if complete else ("В процессе" if available else "Впереди")
	status.theme_type_variation = STATUS_THEMES[status.text]
	accessibility_name = title.text + ", " + status.text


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
	accessibility_name = "???, Закрыта"
	if available:
		var columns: Dictionary[String, String] = LearningText.topic_columns(topic, progress)
		answers.text = columns.answers
		status.text = columns.status
		status.theme_type_variation = STATUS_THEMES[status.text]
		questions.text = columns.questions
		accessibility_name = "%s, вопросов в теме %s, правильных ответов: %s, статус: %s" % [
			title.text, questions.text, answers.text if answers.text != "—" else "нет ответов", status.text]
