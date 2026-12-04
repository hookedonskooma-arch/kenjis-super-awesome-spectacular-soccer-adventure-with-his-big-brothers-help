extends RefCounted
## Local save / load / autosave for Grau Academy (HNC owned).
## - Version must be a finite, positive, integral, supported number. Newer versions lock (read-only).
## - Primary and backup are each classified as missing / unreadable / invalid / current / newer.
##   A usable backup is always consulted before falling back to defaults.
## - Damaged files are archived by rename to a collision-safe ".corrupt-<stamp>[-n]" name, never deleted.
## - Never writes over a newer-version file or a recoverable backup with defaults.
## - Exactly-once match rewards via a reward ledger keyed by unique match id.
## - Injectable path for tests: SaveGame.new("user://test_save.json").

const SAVE_VERSION := 1
const DEFAULT_PATH := "user://grau_academy_save.json"
const MAX_COUNT := 1000000
const RANKS := ["D","D+","C-","C","C+","B-","B","B+","A-","A","A+","S-","S","S+"]
const POSITIONS := ["GK","DEF","MID","FWD"]

var path := DEFAULT_PATH
var status := "new" # new | loaded | backup_loaded | corrupt_archived | newer_version
var locked := false # true when a newer-version file exists on disk: never write
var lock_reason := ""
var recovered_from_backup := false
var data: Dictionary = {}

func _init(save_path: String = DEFAULT_PATH) -> void:
	path = save_path
	data = default_profile()

static func default_profile() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"tickets": 0,
		"roster": [{"uid": "kenji", "name": "Kenji", "rank": "C", "position": "FWD", "source": "starter"}],
		"lineup": {"GK": "", "DEF": "", "MID": "", "FWD": "kenji"},
		"team": "grau",
		"appearance": {"kit_primary": "#420309", "kit_secondary": "#b05e10"},
		"opponent_team": "blue",
		"tutorial_done": false,
		"matches_played": 0,
		"matches_won": 0,
		"reward_ledger": [],
		"match": null,
		"saved_at": 0,
	}

func backup_path() -> String:
	return path + ".bak"

# ---------------- file classification ----------------
## Returns {"kind": missing|unreadable|invalid|current|newer, "data": Dictionary or null}
func _classify(file_path: String) -> Dictionary:
	if not FileAccess.file_exists(file_path):
		return {"kind": "missing", "data": null}
	var file := FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		return {"kind": "unreadable", "data": null}
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		return {"kind": "invalid", "data": null}
	var parsed: Variant = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"kind": "invalid", "data": null} # literal null, arrays, scalars
	var d: Dictionary = parsed
	if not d.has("version"):
		return {"kind": "invalid", "data": null}
	var v: Variant = d["version"]
	if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
		return {"kind": "invalid", "data": null}
	var f := float(v)
	if not is_finite(f) or f <= 0.0 or f != floor(f):
		return {"kind": "invalid", "data": null}
	if f > float(SAVE_VERSION):
		return {"kind": "newer", "data": d}
	if int(f) == SAVE_VERSION:
		return {"kind": "current", "data": d}
	return {"kind": "invalid", "data": null} # older unsupported versions

## Rename a damaged file to a collision-safe archive name. Never overwrites an existing file.
func _archive(file_path: String) -> String:
	if not FileAccess.file_exists(file_path):
		return ""
	var dir := DirAccess.open(file_path.get_base_dir())
	if dir == null:
		return ""
	var base := file_path + ".corrupt-" + str(int(Time.get_unix_time_from_system())) + "-" + str(Time.get_ticks_usec())
	var target := base
	var n := 1
	while FileAccess.file_exists(target) or DirAccess.dir_exists_absolute(target):
		target = base + "-" + str(n)
		n += 1
	if dir.rename(file_path, target) != OK or not FileAccess.file_exists(target):
		return ""
	return target

func _lock(reason: String) -> void:
	locked = true
	lock_reason = reason
	status = "newer_version"
	data = default_profile()

func load_profile() -> Dictionary:
	locked = false
	lock_reason = ""
	recovered_from_backup = false
	var primary := _classify(path)
	var backup := _classify(backup_path())
	var pk: String = primary["kind"]
	var bk: String = backup["kind"]

	if pk == "current":
		data = _sanitize(primary["data"])
		status = "loaded"
		if bk == "newer":
			# Don't let a later save rotate a newer-version backup away.
			locked = true
			lock_reason = "backup is from a newer version"
		return data
	if pk == "newer":
		_lock("save is from a newer version")
		return data
	if bk == "newer":
		_lock("backup is from a newer version")
		return data

	# Primary is missing, unreadable or invalid, and neither file is newer.
	if pk != "missing":
		_archive(path)
	if bk == "current":
		data = _sanitize(backup["data"])
		recovered_from_backup = true
		status = "backup_loaded" if pk != "missing" else "backup_loaded"
		return data
	# No usable backup.
	if bk != "missing":
		_archive(backup_path())
	data = default_profile()
	if pk == "missing" and bk == "missing":
		status = "new"
	else:
		status = "corrupt_archived"
	return data

# ---------------- typed sanitizing ----------------
func _count(value: Variant, fallback: int) -> int:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return fallback
	var f := float(value)
	if is_nan(f):
		return fallback
	if f == INF:
		return MAX_COUNT
	if f == -INF or f < 0.0:
		return 0
	if f != floor(f):
		return fallback
	return int(minf(f, float(MAX_COUNT)))

func _finite_number(value: Variant) -> bool:
	return (typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT) and is_finite(float(value))

func _sanitize_match(value: Variant) -> Variant:
	if typeof(value) != TYPE_DICTIONARY:
		return null
	var m: Dictionary = value
	if typeof(m.get("id")) != TYPE_STRING or str(m.get("id")).is_empty():
		return null
	var out := {"id": str(m["id"])}
	out["time_left"] = float(m["time_left"]) if _finite_number(m.get("time_left")) else 0.0
	var score: Variant = m.get("score")
	if typeof(score) == TYPE_ARRAY and score.size() == 2 and _finite_number(score[0]) and _finite_number(score[1]):
		out["score"] = [maxi(0, int(score[0])), maxi(0, int(score[1]))]
	else:
		out["score"] = [0, 0]
	var players: Variant = m.get("players")
	if typeof(players) == TYPE_ARRAY:
		var clean_players: Array = []
		var ok := true
		for e in players:
			if typeof(e) != TYPE_ARRAY or e.size() != 3:
				ok = false
				break
			for c in e:
				if not _finite_number(c):
					ok = false
			if ok:
				clean_players.append([float(e[0]), float(e[1]), float(e[2])])
		if ok:
			out["players"] = clean_players
	var owner: Variant = m.get("owner")
	if typeof(owner) == TYPE_INT or typeof(owner) == TYPE_FLOAT:
		if _finite_number(owner):
			out["owner"] = int(owner)
	if typeof(m.get("state")) == TYPE_STRING:
		out["state"] = m["state"]
	var ball: Variant = m.get("ball")
	if typeof(ball) == TYPE_ARRAY and ball.size() == 2 and _finite_number(ball[0]) and _finite_number(ball[1]):
		out["ball"] = [float(ball[0]), float(ball[1])]
	if _finite_number(m.get("power_cooldown")):
		out["power_cooldown"] = maxf(0.0, float(m["power_cooldown"]))
	for key in ["kickoff_team"]:
		if _finite_number(m.get(key)):
			out[key] = clampi(int(m[key]), 0, 1)
	if _finite_number(m.get("state_timer")):
		out["state_timer"] = maxf(0.0, float(m["state_timer"]))
	var cond: Variant = _sanitize_conditions(m.get("conditions"))
	if cond != null:
		out["conditions"] = cond
	var hl: Variant = m.get("home_lineup")
	var gi: Variant = m.get("home_gk_index")
	if typeof(hl) == TYPE_ARRAY and hl.size() == 3 and typeof(gi) in [TYPE_INT, TYPE_FLOAT] and int(gi) in [0, 2]:
		var lock: Array = []
		var ok := true
		for u in hl:
			if typeof(u) != TYPE_STRING or str(u).length() > 64:
				ok = false
			else:
				lock.append(str(u))
		if ok:
			out["home_lineup"] = lock
			out["home_gk_index"] = int(gi)
			var tactical: Variant = m.get("home_tactical_slots")
			if tactical is Array and tactical.size() == 3:
				var roles_ok := true
				for i in range(3):
					if not tactical[i] is String or not tactical[i] in ["GK", "DEF", "MID", "FWD"]:
						roles_ok = false
					elif (tactical[i] == "GK") != (i == int(gi)):
						roles_ok = false
				if roles_ok:
					out["home_tactical_slots"] = tactical.duplicate()
	return out

const CONDITION_PRESETS := ["default", "sunny", "overcast", "rain"]
const CONDITION_SURFACES := ["auto", "dry", "wet"]

func _sanitize_conditions(value: Variant) -> Variant:
	if typeof(value) != TYPE_DICTIONARY:
		return null
	var preset: Variant = value.get("preset", "default")
	var surface: Variant = value.get("surface", "auto")
	preset = preset.to_lower() if typeof(preset) == TYPE_STRING and preset.to_lower() in CONDITION_PRESETS else "default"
	surface = surface.to_lower() if typeof(surface) == TYPE_STRING and surface.to_lower() in CONDITION_SURFACES else "auto"
	return {"preset": preset, "surface": surface}

func _sanitize(parsed: Dictionary) -> Dictionary:
	var clean := default_profile()
	clean["tickets"] = _count(parsed.get("tickets"), 0)
	var seen := {}
	if typeof(parsed.get("roster")) == TYPE_ARRAY:
		var roster: Array = []
		for entry in parsed["roster"]:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			if typeof(entry.get("uid")) != TYPE_STRING or str(entry.get("uid")).is_empty():
				continue
			if typeof(entry.get("name")) != TYPE_STRING:
				continue
			var uid: String = entry["uid"]
			if seen.has(uid):
				continue
			seen[uid] = true
			var rank: String = entry["rank"] if typeof(entry.get("rank")) == TYPE_STRING and RANKS.has(entry["rank"]) else "D"
			var position: String = entry["position"] if typeof(entry.get("position")) == TYPE_STRING and POSITIONS.has(entry["position"]) else "MID"
			var source: String = entry["source"] if typeof(entry.get("source")) == TYPE_STRING else "recruit"
			roster.append({"uid": uid, "name": entry["name"], "rank": rank, "position": position, "source": source})
		if not roster.is_empty():
			clean["roster"] = roster
		else:
			seen = {"kenji": true}
	else:
		seen = {"kenji": true}
	if typeof(parsed.get("lineup")) == TYPE_DICTIONARY:
		var used := {}
		for slot in POSITIONS:
			var uid: Variant = parsed["lineup"].get(slot, "")
			if typeof(uid) == TYPE_STRING and not str(uid).is_empty() and seen.has(uid) and not used.has(uid):
				clean["lineup"][slot] = uid
				used[uid] = true
			else:
				clean["lineup"][slot] = ""
	for key in ["team", "opponent_team"]:
		if typeof(parsed.get(key)) == TYPE_STRING and not str(parsed[key]).is_empty():
			clean[key] = parsed[key]
	if typeof(parsed.get("appearance")) == TYPE_DICTIONARY:
		for key in ["kit_primary", "kit_secondary"]:
			var value: Variant = parsed["appearance"].get(key)
			if typeof(value) == TYPE_STRING and Color.html_is_valid(value):
				clean["appearance"][key] = value
	if typeof(parsed.get("tutorial_done")) == TYPE_BOOL:
		clean["tutorial_done"] = parsed["tutorial_done"]
	clean["matches_played"] = _count(parsed.get("matches_played"), 0)
	clean["matches_won"] = _count(parsed.get("matches_won"), 0)
	if typeof(parsed.get("reward_ledger")) == TYPE_ARRAY:
		var ledger: Array = []
		for id in parsed["reward_ledger"]:
			if typeof(id) == TYPE_STRING and not str(id).is_empty() and not ledger.has(id):
				ledger.append(id)
		clean["reward_ledger"] = ledger
	clean["match"] = _sanitize_match(parsed.get("match"))
	var pref: Variant = _sanitize_conditions(parsed.get("conditions"))
	clean["conditions"] = pref if pref != null else {"preset": "default", "surface": "auto"}
	clean["matches_won"] = mini(int(clean["matches_won"]), int(clean["matches_played"]))
	return clean

# ---------------- writing ----------------
func _unique_name(base: String) -> String:
	var target := base
	var n := 1
	while FileAccess.file_exists(target) or DirAccess.dir_exists_absolute(target):
		target = base + "-" + str(n)
		n += 1
	return target

## Stricter than version classification: every present field must have its proper type.
func _structurally_valid(d: Variant) -> bool:
	if typeof(d) != TYPE_DICTIONARY:
		return false
	var p: Dictionary = d
	for key in ["tickets", "matches_played", "matches_won"]:
		if p.has(key):
			var v: Variant = p[key]
			if (typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT) or not is_finite(float(v)) or float(v) < 0.0 or float(v) != floor(float(v)):
				return false
	if p.has("tutorial_done") and typeof(p["tutorial_done"]) != TYPE_BOOL:
		return false
	if p.has("roster") and typeof(p["roster"]) != TYPE_ARRAY:
		return false
	if p.has("lineup") and typeof(p["lineup"]) != TYPE_DICTIONARY:
		return false
	if p.has("reward_ledger") and typeof(p["reward_ledger"]) != TYPE_ARRAY:
		return false
	if p.has("appearance") and typeof(p["appearance"]) != TYPE_DICTIONARY:
		return false
	for key in ["team", "opponent_team"]:
		if p.has(key) and typeof(p[key]) != TYPE_STRING:
			return false
	if p.has("match") and p["match"] != null:
		if typeof(p["match"]) != TYPE_DICTIONARY or typeof(p["match"].get("id")) != TYPE_STRING:
			return false
	return true

func _copy_verified(from: String, to: String) -> bool:
	var dir := DirAccess.open(from.get_base_dir())
	if dir == null:
		return false
	if dir.copy(from, to) != OK:
		return false
	return _classify(to)["kind"] == _classify(from)["kind"]

func _remove_if_file(p: String) -> void:
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(p)

## Crash-safe save:
## 1. write the new profile to a unique temp file, read it back and validate it;
## 2. only then rotate the old primary into the backup (only if that primary fully validates),
## 3. move the temp into place. On any failure nothing that was good is lost and false is returned.
func save_profile() -> bool:
	if locked:
		return false
	var primary := _classify(path)
	var backup := _classify(backup_path())
	if primary["kind"] == "newer" or backup["kind"] == "newer":
		locked = true
		lock_reason = "a newer-version save exists on disk"
		return false
	var dir := DirAccess.open(path.get_base_dir())
	if dir == null:
		return false
	data["version"] = SAVE_VERSION
	data["saved_at"] = int(Time.get_unix_time_from_system())
	# 1. temp write + read-back validation
	var tmp := path + ".tmp"
	if DirAccess.dir_exists_absolute(tmp):
		return false # temp destination blocked: fail without touching primary or backup
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.flush()
	file.close()
	var check := _classify(tmp)
	if check["kind"] != "current":
		_remove_if_file(tmp)
		return false
	# 2. rotate primary -> backup only if the primary is structurally valid,
	#    and never overwrite a good (current or newer) backup with anything else.
	if primary["kind"] == "current" and _structurally_valid(primary["data"]) and backup["kind"] != "newer":
		var staging := _unique_name(backup_path() + ".staging")
		if not _copy_verified(path, staging):
			_remove_if_file(staging)
			_remove_if_file(tmp)
			return false
		if dir.rename(staging, backup_path()) != OK:
			_remove_if_file(staging)
			_remove_if_file(tmp)
			return false
	elif primary["kind"] == "invalid" or primary["kind"] == "unreadable":
		# Keep the damaged primary as an archive (collision-safe) instead of losing it.
		if _archive(path) == "":
			_remove_if_file(tmp)
			return false
	# 3. temp -> primary
	if dir.rename(tmp, path) != OK:
		_remove_if_file(tmp)
		return false
	# No backup yet (first save, or backup missing/damaged): seed it from the new good primary.
	var backup_now := _classify(backup_path())
	if backup_now["kind"] == "missing" or ((backup_now["kind"] == "invalid" or backup_now["kind"] == "unreadable") and not recovered_from_backup):
		var staging2 := _unique_name(backup_path() + ".staging")
		if _copy_verified(path, staging2):
			dir.rename(staging2, backup_path())
		_remove_if_file(staging2)
	recovered_from_backup = false
	return true

## Awards a finished match exactly once. Returns tickets actually granted.
func award_match(match_id: String, won: bool) -> int:
	if match_id.is_empty() or data["reward_ledger"].has(match_id):
		return 0
	data["reward_ledger"].append(match_id)
	data["matches_played"] = int(data["matches_played"]) + 1
	var granted := 0
	if won:
		granted = 1
		data["tickets"] = int(data["tickets"]) + 1
		data["matches_won"] = int(data["matches_won"]) + 1
	return granted

func clear_match_snapshot() -> void:
	data["match"] = null
