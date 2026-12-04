extends SceneTree
var a: Node3D
var frames := 0
var stage := 0
var fails := 0
func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1
func controls():
	a.touch_enabled = true
	if a.touch_controls == null:
		a.touch_controls = load("res://touch_controls.gd").new()
		a.add_child(a.touch_controls)
	return a.touch_controls
func _initialize() -> void:
	a = load("res://academy.tscn").instantiate()
	root.add_child(a)
func _physics_process(_d: float) -> bool:
	frames += 1
	var c = controls()
	c.pass_requested = false
	c.shot_requested = false
	c.power_requested = false
	if frames == 5:
		a.profile = load("res://save_game.gd").new("user://hnc_match_test.json")
		for s in ["", ".bak"]:
			DirAccess.remove_absolute("user://hnc_match_test.json" + s)
		a.profile_data = a.profile.load_profile()
		a.start_match({})
		check(a.phase == a.PHASE_MATCH, "match starts")
		check(a.squad.size() == 6, "3v3 squad of 6 (got %d)" % a.squad.size())
	if frames < 6:
		return false
	var t := (frames - 6) / 60.0
	if stage == 0:
		# kid plays: steer toward the ball, shoot when owning, power once.
		var to_ball: Vector3 = a.ball.position - a.kenji.position
		var yaw: float = a.movement_yaw
		var fwd := Vector3(sin(yaw), 0, cos(yaw))
		var right := fwd.cross(Vector3.UP)
		var dir := Vector3(to_ball.x, 0, to_ball.z).normalized()
		c.movement = Vector2(dir.dot(right), -dir.dot(fwd)) if a.match_owner != 0 else Vector2(0, -1)
		c.sprinting = false
		if a.match_owner == 0 and a.kenji.position.x > 25 and frames % 20 == 0:
			c.shot_requested = true
		if frames == 400:
			c.power_requested = true
		if frames % 600 == 0:
			print("t=%.0f clock=%s score=%d-%d state=%s owner=%d kenji=(%.1f,%.1f) ball=(%.1f,%.1f)" % [t, a.format_clock(a.match_time_left), a.match_score[0], a.match_score[1], a.match_state, a.match_owner, a.kenji.position.x, a.kenji.position.z, a.ball.position.x, a.ball.position.z])
		if a.match_state == "over":
			stage = 1
			check(true, "match reached full time at t=%.0f score %d-%d" % [t, a.match_score[0], a.match_score[1]])
			check(a.hub_panel.visible, "end screen visible")
			var tickets_after: int = a.profile_data["tickets"]
			var granted: int = a.profile.award_match(a.match_id, a.match_score[0] > a.match_score[1])
			check(granted == 0, "end_match reward is exactly-once (repeat award grants 0)")
			check(a.profile_data["tickets"] == tickets_after, "tickets unchanged on repeat")
			print("tickets=%d won=%s reward_shown=%d" % [tickets_after, str(a.match_score[0] > a.match_score[1]), a.last_reward])
			a.profile_data["tickets"] = 12
			var got: Array = a.recruit_pull(10)
			check(got.size() == 10 and a.profile_data["tickets"] == 2, "10 tickets = 10 pulls")
			var got1: Array = a.recruit_pull(1)
			check(got1.size() == 1 and a.profile_data["tickets"] == 1, "1 ticket = 1 pull")
			var got0: Array = a.recruit_pull(10)
			check(got0.is_empty() and a.profile_data["tickets"] == 1, "pull larger than tickets rejected atomically (no change)")
			# snapshot mid-match then reload
			a.start_match({})
			stage = 2
	elif stage == 2 and t > 0:
		if frames % 30 == 0 and a.match_state == "play":
			a.autosave()
			var saved: Dictionary = a.profile_data["match"]
			var reload = load("res://save_game.gd").new("user://hnc_match_test.json")
			var d: Dictionary = reload.load_profile()
			check(d["match"] is Dictionary and d["match"]["id"] == a.match_id, "autosaved in-progress match snapshot on disk")
			a.start_match(d["match"])
			check(a.match_id == saved["id"] and absf(a.match_time_left - float(saved["time_left"])) < 0.1, "continue restores match id and clock")
			print("RESULT failures=%d" % fails)
			return true
	if t > 200:
		print("TIMEOUT stage=%d RESULT failures=%d" % [stage, fails + 1])
		return true
	return false
