extends SceneTree
# Regression: held touch stick straight forward (a kid's natural input), no steering.
var a: Node3D
var frames := 0
var mode := "straight"
func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="):
			mode = arg.substr(7)
	a = load("res://academy.tscn").instantiate()
	root.add_child(a)
func controls():
	a.touch_enabled = true
	if a.touch_controls == null:
		a.touch_controls = load("res://touch_controls.gd").new()
		a.add_child(a.touch_controls)
	return a.touch_controls
var taps := 0.0
func _physics_process(delta: float) -> bool:
	frames += 1
	if frames == 5:
		a.reset(true)
	if frames < 6:
		return false
	var t := (frames-6)/60.0
	var c = controls()
	c.pass_requested = false
	c.shot_requested = false
	if mode == "skip" and frames == 30:
		a.start_free_play()
	if a.phase <= 1:
		c.movement = Vector2(0,-1)
	else:
		c.movement = Vector2.ZERO
		taps += delta
		if a.phase == 2 and fmod(taps,1.0) < delta:
			c.pass_requested = true
		if a.phase == 3 and a.ball_owner == 0 and fmod(taps,1.5) < delta:
			c.shot_requested = true
		if a.phase == 5:
			c.movement = Vector2(0,-1)
			if fmod(taps,2.0) < delta:
				c.shot_requested = true
	if frames % 60 == 0:
		print("t=%.1f phase=%d gate=%d owner=%d kenji=(%.1f,%.1f) goals=%d msg=%s" % [t,a.phase,a.gate_index,a.ball_owner,a.kenji.position.x,a.kenji.position.z,a.free_goals,a.feedback.text])
	if a.phase == 4 or (a.phase == 5 and t > 12) or t > 45:
		print("END mode=%s t=%.1f phase=%d gate=%d goals=%d" % [mode,t,a.phase,a.gate_index,a.free_goals])
		return true
	return false
