extends Node

# --- Constants ---

const BALANCE: SkillBudget = preload("res://game_data/skill/balance.tres")
const LOG_DIRECTORY: String = "res://releases/ui-review"

# --- State ---

var _log_file: FileAccess
var _checked: int = 0
var _over_budget: int = 0
var _incomplete: int = 0
var _unbudgeted: int = 0

# --- Lifecycle ---

func _ready() -> void:
	if SD.enabled or not OS.get_cmdline_user_args().has("--test-profile"):
		Log.log_error(name, "Use -- --test-profile to protect real progress.")
		get_tree().quit(1)
		return
	_run.call_deferred()

# --- Private ---

func _run() -> void:
	var directory_error: Error = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(LOG_DIRECTORY))
	if directory_error != OK:
		Log.log_error(name, "Cannot create report directory: %s" % error_string(directory_error))
		get_tree().quit(1)
		return
	var log_path: String = LOG_DIRECTORY.path_join("skill-budget-%d-%d.log" % [
		int(Time.get_unix_time_from_system()), Time.get_ticks_usec()])
	_log_file = FileAccess.open(log_path, FileAccess.WRITE)
	if _log_file == null:
		Log.log_error(name, "Cannot write %s: %s" % [log_path, error_string(FileAccess.get_open_error())])
		get_tree().quit(1)
		return
	var skill_ids: Array[String] = []
	skill_ids.assign(DR.skills.keys())
	skill_ids.sort()
	_record("START skills=%d balance=%s log=%s" % [skill_ids.size(), BALANCE.resource_path, log_path])
	if skill_ids.is_empty():
		_incomplete += 1
		_record("INCOMPLETE no skills found in DR.skills", true)
	for id: String in skill_ids:
		_report_skill(DR.skills[id])
	var status: String = "INCOMPLETE" if _incomplete > 0 else ("OVER_BUDGET" if _over_budget > 0 else "OK")
	_record("SUMMARY status=%s visited=%d checked=%d over_budget=%d incomplete=%d unbudgeted=%d" % [
		status, skill_ids.size(), _checked, _over_budget, _incomplete, _unbudgeted])
	_log_file.flush()
	var write_error: Error = _log_file.get_error()
	_log_file.close()
	if write_error != OK:
		Log.log_error(name, "Cannot finish %s: %s" % [log_path, error_string(write_error)])
	AM.shutdown()
	await get_tree().create_timer(0.15, true, false, true).timeout
	# Budget warnings are the report's result, not a reason to abort the scan.
	get_tree().quit(0 if write_error == OK and _incomplete == 0 and _over_budget == 0 else 1)


func _report_skill(skill: SkillData) -> void:
	var issues: PackedStringArray = []
	var breakdown: PackedStringArray = []
	var total: int = 0
	var has_budget: bool = skill.ordinary_attack or skill.pet_attack or skill.slot != null
	var budget: float = -1.0
	if skill.ordinary_attack:
		budget = BALANCE.ordinary_attack_budget
		if skill.slot != null:
			issues.append("ordinary attack also has a charged slot")
	elif skill.slot != null:
		budget = skill.slot.power_budget
	elif skill.pet_attack:
		budget = BALANCE.pet_attack_budget
	else:
		_unbudgeted += 1
	if has_budget and (not is_finite(budget) or budget <= 0.0):
		issues.append("invalid budget")
	if skill.effects.is_empty():
		issues.append("empty effect list")
	for entry: Dictionary in BALANCE.breakdown(skill):
		if entry.cost < 0:
			issues.append(str(entry.get("error", "Invalid price steps")))
			continue
		total += int(entry.cost)
		breakdown.append("%s=%d+%d=%d" % [entry.parameter, entry.base, entry.additional, entry.cost])
	var identity: String = "%s path=%s" % [skill.id, skill.resource_path]
	var budget_text: String = "%.2f" % budget if has_budget else "none"
	var details: String = "budget=%s effects={%s}" % [budget_text, ", ".join(breakdown)]
	if not issues.is_empty():
		_incomplete += 1
		_record("INCOMPLETE %s cost=unknown known_subtotal=%d %s reasons={%s}" % [
			identity, total, details, "; ".join(issues)], true)
		return
	if not has_budget:
		_record("UNBUDGETED %s cost=%d %s" % [identity, total, details])
		return
	_checked += 1
	if total > budget:
		_over_budget += 1
		_record("OVER_BUDGET %s cost=%d %s excess=%.2f" % [identity, total, details, total - budget], true)
	else:
		_record("OK %s cost=%d %s" % [identity, total, details])


func _record(message: String, warning: bool = false) -> void:
	if warning:
		Log.log_warn(name, message)
	else:
		Log.log_info(name, message)
	_log_file.store_line(Log.get_log_message("WARN" if warning else "INFO", name, message))
