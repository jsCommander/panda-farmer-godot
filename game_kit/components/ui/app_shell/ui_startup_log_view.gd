extends BaseStartupLogView

# --- @onready ---

@onready var lines: RichTextLabel = %Lines

# --- Public ---

func replace_entries(entries: Array[StartupLogEntry]) -> void:
	lines.clear()
	for entry: StartupLogEntry in entries:
		append_entry(entry)


func append_entry(entry: StartupLogEntry) -> void:
	var seconds: float = float(entry.elapsed_ms) / 1000.0
	var prefix: String = ""
	match entry.level:
		StartupLogEntry.Level.WARNING:
			prefix = "Предупреждение: "
		StartupLogEntry.Level.ERROR:
			prefix = "Ошибка: "
	lines.push_color(get_theme_color(&"font_color", &"Muted"))
	lines.add_text("%05.2f  " % seconds)
	lines.pop()
	lines.push_color(get_theme_color(&"font_color", &"Label"))
	lines.add_text(prefix + entry.message + "\n")
	lines.pop()
