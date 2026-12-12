@tool
class_name TopicTag extends Label

# --- Constants ---

const THEMES: Dictionary[int, StringName] = {
	Constants.LearningTag.ENGLISH: &"TopicTagEnglish",
	Constants.LearningTag.GEORGIAN: &"TopicTagGeorgian",
	Constants.LearningTag.NOUNS: &"TopicTagNouns",
	Constants.LearningTag.ADJECTIVES: &"TopicTagAdjectives",
	Constants.LearningTag.VERBS: &"TopicTagVerbs",
	Constants.LearningTag.WORDS_IN_CONTEXT: &"TopicTagContext",
	Constants.LearningTag.READING: &"TopicTagContext",
	Constants.LearningTag.MATH: &"TopicTagMath",
	Constants.LearningTag.COUNTING: &"TopicTagCounting",
	Constants.LearningTag.WORLD: &"TopicTagWorld",
	Constants.LearningTag.QUIZ: &"TopicTagQuiz",
	Constants.LearningTag.REVIEW: &"TopicTagReview",
}

# --- Public ---

func configure(tag: Constants.LearningTag) -> void:
	text = LearningText.tag_name(tag)
	theme_type_variation = THEMES[tag]
