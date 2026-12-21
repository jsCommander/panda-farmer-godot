class_name ContentPatchUtils

# --- Constants ---

const PACK_LIMIT: int = 128 * 1024 * 1024
const PACK_MAGIC: int = 0x43504447
const PACK_FORMAT: int = 4
const PACK_HEADER_SIZE: int = 112
const PACK_RELATIVE_FILE_BASE: int = 2

# --- Public ---

static func read_manifest(json: String, channel: String) -> Dictionary:
	var data: Variant = JSON.parse_string(json)
	if not data is Dictionary or data.get("channel") != channel or not data.has("patch"):
		return {}
	var revision: Variant = data.get("revision")
	if not revision is float or revision < 1.0 or revision > 2147483647.0 or revision != floorf(revision):
		return {}
	var base: Variant = data.get("base")
	var patch: Variant = data.get("patch")
	if not _valid_pack(base):
		return {}
	var base_revision: Variant = base.get("revision")
	if not base_revision is float or base_revision < 1.0 or base_revision > revision or base_revision != floorf(base_revision):
		return {}
	if patch == null and base_revision != revision:
		return {}
	if patch != null and (not _valid_pack(patch) or base_revision >= revision
			or patch.get("baseSha256") != base["sha256"] or patch["sha256"] == base["sha256"]):
		return {}
	return data


static func allowed_url(url: String, allow_local_http: bool) -> bool:
	return url.begins_with("https://") or (allow_local_http and url.begins_with("http://127.0.0.1:"))


static func is_game_pack(file: FileAccess) -> bool:
	# Check both packs before either changes res://. Godot 4.7 game exports
	# are standalone, unencrypted PCKs with a directory after the file data.
	var size: int = file.get_length()
	if size < PACK_HEADER_SIZE + 4 or file.get_32() != PACK_MAGIC or file.get_32() != PACK_FORMAT:
		return false
	var engine: Dictionary = Engine.get_version_info()
	if file.get_32() != engine["major"] or file.get_32() != engine["minor"]:
		return false
	file.get_32() # Engine patch version does not affect the PCK format.
	var flags: int = file.get_32()
	var file_base: int = file.get_64()
	var directory: int = file.get_64()
	return flags == PACK_RELATIVE_FILE_BASE and file_base >= PACK_HEADER_SIZE \
		and directory >= file_base and directory <= size - 4


# --- Private ---

static func _valid_pack(pack: Variant) -> bool:
	if not pack is Dictionary:
		return false
	var size: Variant = pack.get("size")
	if not size is float or size < 1.0 or size > PACK_LIMIT or size != floorf(size):
		return false
	var digest: Variant = pack.get("sha256")
	return digest is String and RegEx.create_from_string("\\A[0-9a-f]{64}\\z").search(digest) != null
