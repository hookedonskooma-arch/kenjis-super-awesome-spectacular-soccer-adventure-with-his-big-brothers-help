extends SceneTree
const SaveGame = preload("res://save_game.gd")
var fails := 0
func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1
func write(p: String, t: String) -> void:
	var f := FileAccess.open(p, FileAccess.WRITE); f.store_string(t); f.close()
func read(p: String) -> String:
	return FileAccess.get_file_as_string(p) if FileAccess.file_exists(p) else "<missing>"
var case_no := 0
func fresh(files: Dictionary) -> String:
	case_no += 1
	var dir := "user://hnc_case_%d" % case_no
	DirAccess.make_dir_recursive_absolute(dir)
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir + "/" + f)
	for name in files.keys():
		write(dir + "/" + name, files[name])
	return dir + "/profile.json"
func archives(p: String) -> Array:
	var out: Array = []
	var base := p.get_file()
	for f in DirAccess.get_files_at(p.get_base_dir()):
		if f.begins_with(base + ".corrupt-"): out.append(f)
	return out
const GOOD := '{"version": 1, "tickets": 12, "roster": [{"uid": "kenji", "name": "Kenji", "rank": "C", "position": "FWD", "source": "starter"}], "lineup": {"GK": "", "DEF": "", "MID": "", "FWD": "kenji"}, "team": "grau", "tutorial_done": true, "matches_played": 2, "matches_won": 1, "reward_ledger": ["m1"], "match": {"id": "m2", "time_left": 42, "score": [1, 0]}}'
func variant_good(replace_from: String, replace_to: String) -> String:
	return GOOD.replace(replace_from, replace_to)
func _initialize() -> void:
	# --- basic round trip / rewards
	var p := fresh({})
	var s = SaveGame.new(p); s.load_profile()
	check(s.status == "new" and s.data["tickets"] == 0 and not s.locked, "fresh profile")
	check(s.award_match("m1", true) == 1, "win grants 1 ticket")
	check(s.award_match("m1", true) == 0 and s.data["tickets"] == 1, "same match id never pays twice")
	check(s.award_match("m2", false) == 0 and s.data["tickets"] == 1, "loss grants 0")
	s.data["match"] = {"id": "m3", "time_left": 42.0, "score": [1, 0]}
	check(s.save_profile(), "save writes")
	var t = SaveGame.new(p); t.load_profile()
	check(t.status == "loaded" and t.data["tickets"] == 1, "reload keeps tickets")
	check(t.data["match"] is Dictionary and t.data["match"]["id"] == "m3", "in-progress match snapshot restored")
	check(t.award_match("m1", true) == 0, "ledger survives reload")

	# --- (1) tutorial_done wrong types
	for bad in ["{}", "[]", '"false"', "1", "null"]:
		p = fresh({"profile.json": variant_good('"tutorial_done": true', '"tutorial_done": ' + bad)})
		s = SaveGame.new(p); s.load_profile()
		check(s.status == "loaded" and typeof(s.data.get("tutorial_done")) == TYPE_BOOL and s.data["tutorial_done"] == false and s.data["tickets"] == 12,
			"tutorial_done=%s -> default false, rest of profile kept (status %s)" % [bad, s.status])

	# --- (4) version validation
	for bad in ["1.9", '"1"', "0", "-1", "null", "true", "{}", "[]"]:
		p = fresh({"profile.json": variant_good('"version": 1', '"version": ' + bad)})
		s = SaveGame.new(p); s.load_profile()
		check(s.status == "corrupt_archived", "version=%s rejected (status %s)" % [bad, s.status])
	p = fresh({"profile.json": variant_good('"version": 1', '"version": 99')})
	s = SaveGame.new(p); s.load_profile()
	check(s.status == "newer_version" and s.locked and not s.save_profile() and read(p).contains("99"), "future version locked, never overwritten")

	# --- (2) missing / null primary with valid backup
	p = fresh({"profile.json.bak": GOOD})
	s = SaveGame.new(p); s.load_profile()
	check(s.status == "backup_loaded" and s.data["tickets"] == 12, "missing primary + valid backup -> backup (tickets %d)" % s.data["tickets"])
	check(s.save_profile() and read(p + ".bak").contains('"tickets": 12'), "save after backup recovery keeps backup intact")
	p = fresh({"profile.json": "null", "profile.json.bak": GOOD})
	s = SaveGame.new(p); s.load_profile()
	check(s.status == "backup_loaded" and s.data["tickets"] == 12, "literal null primary + valid backup -> backup")
	check(archives(p).size() == 1 and read(p.get_base_dir() + "/" + archives(p)[0]) == "null", "null primary archived, preserved verbatim")
	p = fresh({"profile.json": "{broken", "profile.json.bak": GOOD})
	s = SaveGame.new(p); s.load_profile()
	check(s.status == "backup_loaded" and s.data["tickets"] == 12 and archives(p).size() == 1, "corrupt primary -> backup, original archived")
	p = fresh({})
	s = SaveGame.new(p); s.load_profile()
	check(s.status == "new", "missing primary + missing backup -> new")

	# --- (3) missing primary + future backup
	p = fresh({"profile.json.bak": variant_good('"version": 1', '"version": 99')})
	s = SaveGame.new(p); s.load_profile()
	check(s.locked and s.status == "newer_version" and s.lock_reason != "", "missing primary + newer backup -> locked (%s)" % s.lock_reason)
	check(not s.save_profile() and read(p + ".bak").contains("99") and not FileAccess.file_exists(p), "locked: nothing written over newer backup")
	p = fresh({"profile.json": GOOD, "profile.json.bak": variant_good('"version": 1', '"version": 99')})
	s = SaveGame.new(p); s.load_profile()
	check(s.locked and s.data["tickets"] == 12, "valid primary + newer backup -> loaded but locked")
	check(not s.save_profile() and read(p + ".bak").contains("99"), "newer backup preserved")

	# --- archive collisions
	p = fresh({"profile.json": "{broken"})
	var stamp := str(int(Time.get_unix_time_from_system()))
	write(p + ".corrupt-" + stamp, "older archive A")
	write(p + ".corrupt-" + stamp + "-1", "older archive B")
	s = SaveGame.new(p); s.load_profile()
	var names := archives(p)
	check(names.size() == 3, "three distinct archives (%s)" % str(names))
	check(read(p + ".corrupt-" + stamp) == "older archive A" and read(p + ".corrupt-" + stamp + "-1") == "older archive B", "existing archives never clobbered")
	check(s.status == "corrupt_archived", "corrupt primary, no backup -> corrupt_archived")

	# --- field sanitizing
	p = fresh({"profile.json": variant_good('"tickets": 12', '"tickets": "7"')}); s = SaveGame.new(p); s.load_profile()
	check(s.data["tickets"] == 0, "string tickets -> 0")
	p = fresh({"profile.json": variant_good('"tickets": 12', '"tickets": -7')}); s = SaveGame.new(p); s.load_profile()
	check(s.data["tickets"] == 0, "negative tickets -> 0")
	p = fresh({"profile.json": variant_good('"tickets": 12', '"tickets": 1e30')}); s = SaveGame.new(p); s.load_profile()
	check(s.data["tickets"] <= SaveGame.MAX_COUNT, "huge tickets clamped (%d)" % s.data["tickets"])
	p = fresh({"profile.json": variant_good('"rank": "C", "position": "FWD"', '"rank": "ZZ", "position": "NOPE"')}); s = SaveGame.new(p); s.load_profile()
	check(s.data["roster"][0]["rank"] == "D" and SaveGame.POSITIONS.has(s.data["roster"][0]["position"]), "bad rank/position normalized")
	p = fresh({"profile.json": variant_good('"reward_ledger": ["m1"]', '"reward_ledger": ["m1", "m1", ""]')}); s = SaveGame.new(p); s.load_profile()
	check(s.data["reward_ledger"] == ["m1"], "ledger deduped, empty dropped")
	p = fresh({"profile.json": variant_good('"reward_ledger": ["m1"]', '"reward_ledger": {}')}); s = SaveGame.new(p); s.load_profile()
	check(s.data["reward_ledger"] == [], "ledger wrong type -> []")
	p = fresh({"profile.json": variant_good('"FWD": "kenji"}', '"FWD": "ghost"}')}); s = SaveGame.new(p); s.load_profile()
	check(s.data["lineup"]["FWD"] == "", "lineup orphan cleared")
	p = fresh({"profile.json": variant_good('"lineup": {"GK": "", "DEF": "", "MID": "", "FWD": "kenji"}', '"lineup": {"GK": "kenji", "DEF": "kenji", "MID": "kenji", "FWD": "kenji"}')}); s = SaveGame.new(p); s.load_profile()
	var used := 0
	for slot in ["GK", "DEF", "MID", "FWD"]:
		if s.data["lineup"][slot] == "kenji": used += 1
	check(used == 1, "lineup duplicate player kept in one slot only")
	p = fresh({"profile.json": variant_good('"match": {"id": "m2", "time_left": 42, "score": [1, 0]}', '"match": {"id": ""}')}); s = SaveGame.new(p); s.load_profile()
	check(s.data["match"] == null, "match with empty id dropped")
	p = fresh({"profile.json": variant_good('"match": {"id": "m2", "time_left": 42, "score": [1, 0]}', '"match": {"id": "m3", "time_left": {}, "score": "bad", "players": 5}')}); s = SaveGame.new(p); s.load_profile()
	check(s.data["match"] is Dictionary and s.data["match"]["score"] == [0, 0] and not s.data["match"].has("players"), "match wrong types sanitized")
	p = fresh({"profile.json": variant_good('"roster": [{"uid": "kenji", "name": "Kenji", "rank": "C", "position": "FWD", "source": "starter"}]', '"roster": {}')}); s = SaveGame.new(p); s.load_profile()
	check(s.data["roster"].size() == 1 and s.data["roster"][0]["uid"] == "kenji", "roster wrong type -> starter")

	# --- Codex findings 4 (A): same-second archive collision, bytes preserved
	p = fresh({"profile.json": "{corruption A"})
	SaveGame.new(p).load_profile()
	write(p, "{corruption B")
	SaveGame.new(p).load_profile()
	var pa := false
	var pb := false
	for f in archives(p):
		var bytes := read(p.get_base_dir() + "/" + f)
		pa = pa or bytes == "{corruption A"
		pb = pb or bytes == "{corruption B"
	check(pa and pb and archives(p).size() == 2, "two same-second corrupt archives both preserved (%s)" % str(archives(p)))

	# --- Codex findings 5 (B): failed temp write must not touch backup
	p = fresh({"profile.json": '{"version":1,"tutorial_done":{}}', "profile.json.bak": GOOD})
	DirAccess.make_dir_absolute(p + ".tmp")
	s = SaveGame.new(p)
	check(not s.save_profile(), "blocked temp destination reports failure")
	check(read(p + ".bak") == GOOD and read(p) == '{"version":1,"tutorial_done":{}}', "failed save leaves primary and backup bytes untouched")

	# --- malformed (structurally invalid) primary must not be promoted over good backup on a successful save
	p = fresh({"profile.json": '{"version":1,"tutorial_done":{}}', "profile.json.bak": GOOD})
	s = SaveGame.new(p)
	s.load_profile()
	check(s.data["tickets"] == 0 and s.status == "loaded", "malformed-field primary loads sanitized (tickets 0)")
	check(s.save_profile(), "save succeeds")
	check(read(p + ".bak") == GOOD, "structurally invalid primary not promoted over good backup")
	var arch_ok := false
	for f in archives(p):
		arch_ok = arch_ok or read(p.get_base_dir() + "/" + f) == '{"version":1,"tutorial_done":{}}'
	check(arch_ok or read(p + ".bak") == GOOD, "malformed primary archived or backup kept")

	# --- valid primary rotates to backup on save
	p = fresh({"profile.json": GOOD})
	s = SaveGame.new(p); s.load_profile()
	s.data["tickets"] = 13
	check(s.save_profile() and read(p + ".bak") == GOOD and read(p).contains('"tickets": 13'), "valid primary rotated to backup after verified temp write")
	print("RESULT failures=%d" % fails)
	quit()
