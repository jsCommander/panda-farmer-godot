@abstract
class_name BaseStartupLogView extends Control

# --- Public ---

@abstract func replace_entries(entries: Array[StartupLogEntry]) -> void
@abstract func append_entry(entry: StartupLogEntry) -> void
