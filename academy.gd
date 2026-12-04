extends Node3D

const Arena = preload("res://arena.gd")
const Character = preload("res://character.gd")
const Textures = preload("res://textures.gd")
const GnomoFeedback = preload("res://gnomo_feedback.gd")
const TouchControls = preload("res://touch_controls.gd")
const SaveGame = preload("res://save_game.gd")
const GOLD := Color("#ffc960")
const CREAM := Color("#fff1d7")
const INK := Color("#18172b")
const BALL_RADIUS := .145
const KICK_WINDUP := .18
const START := Vector3(23,0,2)
const RECEIVE := Vector3(32,0,4)
const COACH_HOME := Vector3(30,0,-5)
const GATES := [Vector3(26,0,3),Vector3(28,0,6),Vector3(30,0,4)]
const LESSONS := ["Footwork","First touch","Thread Pass","Finish","Session complete","Free Play","Match"]
# Tutorial forgiveness: a gate counts once Kenji is this far downfield past it, even off to the side.
const GATE_PASS_MARGIN := 1.2
const RECEIVE_RADIUS := 1.6
const RECEIVE_PASS_MARGIN := 1.0
const PHASE_FREE := 5
const PHASE_MATCH := 6
const MATCH_SECONDS := 90.0
const KICKOFF_SECONDS := 1.2
const POWER_COOLDOWN := 12.0
const POWER_DURATION := 3.0
const PITCH_HALF := 52.5
const PITCH_SIDE := 34.0
const GOAL_HALF := 3.66
const CONTROL_RADIUS := 1.0
const TEAMS := {
	"grau": {"name": "Grau Academy", "primary": "#420309", "secondary": "#b05e10"},
	"blue": {"name": "Sky Blues", "primary": "#123a8c", "secondary": "#dfe9ff"},
	"green": {"name": "Forest FC", "primary": "#0f5a2a", "secondary": "#f2f2e6"},
	"red": {"name": "Crimson United", "primary": "#9c1020", "secondary": "#1b1b1b"},
	"gold": {"name": "Golden Stars", "primary": "#c9971a", "secondary": "#20203a"},
}
const POWER_ROLES := {"GK": "goalkeeper", "DEF": "defender", "MID": "midfielder", "FWD": "striker"}
const POWER_NAMES := {"GK": "WALL SAVE", "DEF": "TACKLE BOOST", "MID": "VISION PASS", "FWD": "POWER SHOT"}
const RANKS := ["D","D+","C-","C","C+","B-","B","B+","A-","A","A+","S-","S","S+"]
# Recruit odds per rank (sum 100). S+ is the rarest.
const RANK_ODDS := [22.0,17.0,14.0,12.0,9.0,7.0,5.5,4.5,3.5,2.5,1.7,0.9,0.35,0.05]
const RECRUIT_NAMES := ["Mina","Leo","Sofia","Mateo","Ava","Noah","Luna","Eli","Zoe","Kai","Iris","Theo","Nora","Jude","Ruby","Omar"]
const INSTRUCTIONS := [
	"Kenji, run through the three gold gates. Hold Shift to sprint.",
	"Get inside the gold circle. I'll send the ball into your feet.",
	"Look up. Press Q to thread the ball back to me through the gate.",
	"Take my return, then press Space to shoot at the goal downfield.",
	"That's it, Kenji. You moved, received, passed, and finished. Good work."]
const CONTROLS := "WASD / ARROWS  MOVE    CTRL  WALK    SHIFT  SPRINT    Q  PASS    SPACE  SHOOT    MOUSE  LOOK    V  VIEW    F11  FULL SCREEN    ESC  CURSOR    R  RESTART"
const TOUCH_INSTRUCTIONS := [
	"Run through the three gold gates. Hold Sprint to go faster.",
	"Get inside the gold circle. I'll send the ball into your feet.",
	"Tap Pass to send the ball back to me through the gate.",
	"Take my return, then tap Shoot to aim at the goal downfield.",
	"That's it, Kenji. You moved, received, passed, and finished. Good work."]

var kenji: Node3D
var coach: Node3D
var camera: Camera3D
var first_person := false
var view_yaw := PI*.5
var movement_yaw := PI*.5
var movement_active := false
var manual_look_time := 0.0
var look_offset := 0.0
var camera_anchor := Vector3.ZERO
var camera_yaw := PI*.5
var camera_pitch := -.29
var sprint_frame := 0.0
var ball_pan := 0.0
var windowed_size: Vector2i
var windowed_position: Vector2i
var camera_status: Label
var target_status: Label
var ball_status: Label
var ball: Node3D
var marker: Node3D
var gate: Node3D
var tracer: Node3D
var velocity := Vector3.ZERO
var ball_velocity := Vector3.ZERO
var ball_owner := 1
var kicker: Node3D
var kick_elapsed := 0.0
var kick_power := 0.0
var kick_direction := Vector3.ZERO
var kick_contact := Vector3.ZERO
var kick_start := Vector3.ZERO
var kick_step := Vector3.ZERO
var kick_foot := 0
var touch_clock := 0.0
var dribble_foot := 0
var phase := 0
var skip_button: Button
var pause_button: Button
var lesson_panel: PanelContainer
var camera_panel_ui: PanelContainer
var coach_panel: PanelContainer
var menu_free_button: Button
var free_goals := 0
var gate_index := 0
var timer := 0.0
var pass_delay := -1.0
var receive_sent := false
var shot_sent := false
var thread_sent := false
var playing := false
var edge := {}
var headline: Label
var instruction: Label
var feedback: Label
var progress: Label
var menu: PanelContainer
var menu_title: Label
var menu_button: Button
var gnomo: Control
var touch_enabled := false
var touch_controls: TouchControls

# --- Academy profile, match and power-ups (HNC) ---
var profile # SaveGame
var profile_data: Dictionary = {}
var squad: Array[Dictionary] = [] # match players; [0] is Kenji, [3] is Coach Chris
var match_owner := -1 # index into squad, -1 = loose ball
var match_last_touch := 0
var match_time_left := MATCH_SECONDS
var match_score := [0,0]
var match_id := ""
var match_state := "" # kickoff | play | goal | over
var match_state_timer := 0.0
var match_kickoff_team := 0
var match_restart_pending := "" # "" | goal_kick | corner
var match_restart_team := 0
var match_restart_at := Vector3.ZERO
var ball_curve := 0.0 # lateral acceleration (m/s^2), signed
var ball_wobble := 0.0 # gyro knuckle amplitude
var ball_age := 0.0
var power_cooldown := 0.0
var power_active := 0.0
var power_role := "striker"
var power_fx: Node3D
var autosave_clock := 0.0
var hub_panel: PanelContainer
var hub_stack: VBoxContainer
var hub_view := "home"
var scoreboard: Label
var power_key_down := false
var release_guard_index := -1 # last kicker: cannot recollect until the ball clears him or the grace timer ends
var release_guard_time := 0.0
const RELEASE_GRACE := 0.6
const RELEASE_CLEAR := 1.35
var gk_hold := 0.0
var kick_settle := false
var kick_settle_from := Vector3.ZERO
var kick_settle_to := Vector3.ZERO
const GK_HOLD_LIMIT := 2.5


func _ready() -> void:
	touch_enabled = DisplayServer.is_touchscreen_available()
	if OS.has_feature("web"):
		touch_enabled = bool(JavaScriptBridge.eval("navigator.maxTouchPoints > 0 || matchMedia('(any-pointer: coarse)').matches"))
	var field := Arena.new()
	add_child(field)
	field.build(touch_enabled)
	conditions_field = field
	build_conditions()
	kenji = Character.new()
	add_child(kenji)
	kenji.setup("assets/Kenji-Grau-10.glb",1.63,true)
	coach = Character.new()
	add_child(coach)
	coach.setup("assets/Chris-Grau-09.glb",1.81,false,true)
	camera = Camera3D.new()
	add_child(camera)
	camera.near = .06
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	windowed_size = get_window().size
	windowed_position = get_window().position
	get_window().size_changed.connect(update_render_scale)
	update_render_scale()
	var body := kenji.get_node("Humanoid/TexturedCharacter") as MeshInstance3D
	body.layers = 2
	build_equipment()
	build_ui()
	var arguments := OS.get_cmdline_user_args()
	var save_path := SaveGame.DEFAULT_PATH
	for arg in arguments:
		if arg.begins_with("--save-path="):
			save_path = arg.substr(12)
	profile = SaveGame.new(save_path)
	profile_data = profile.load_profile()
	build_squad()
	build_power_fx()
	build_technique_buttons()
	build_trail()
	build_hub()
	var start_training := "--start-training" in arguments
	if start_training:
		get_window().mode = Window.MODE_EXCLUSIVE_FULLSCREEN
	reset(start_training)
	if not start_training and "--keep-tutorial-menu" not in arguments:
		# Launch straight into the Match Day hub (tutorial is optional, from the hub).
		open_hub("home")
	if "--smoke-test" in arguments:
		smoke_test()

func ball_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://match_ball.gdshader")
	return material

func build_equipment() -> void:
	ball = Node3D.new()
	add_child(ball)
	var visual := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = BALL_RADIUS
	sphere.height = BALL_RADIUS*2
	sphere.material = ball_material()
	visual.mesh = sphere
	ball.add_child(visual)
	marker = Node3D.new()
	add_child(marker)
	var circle := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.32
	torus.outer_radius = 1.43
	torus.material = Arena.material(GOLD,true)
	circle.mesh = torus
	circle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.add_child(circle)
	gate = Node3D.new()
	add_child(gate)
	for side in [-1,1]:
		Arena.cube(gate,Vector3(0,.37,side*1.12),Vector3(.16,.74,.16),GOLD,true)
	tracer = Arena.cube(self,Vector3.ZERO,Vector3(.11,.055,1.0),GOLD,true)
	tracer.hide()

func label(words: String,size: int,tint: Color) -> Label:
	var item := Label.new()
	item.text = words
	item.add_theme_font_size_override("font_size",size)
	item.add_theme_color_override("font_color",tint)
	return item

func panel_style(tint: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = tint
	style.border_color = GOLD
	style.border_width_left = 4
	style.set_corner_radius_all(9)
	style.content_margin_left = 20
	style.content_margin_right = 20
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	return style

func build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var ui := Control.new()
	layer.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lesson_panel = PanelContainer.new()
	var lesson := lesson_panel
	ui.add_child(lesson)
	camera_panel_ui = PanelContainer.new()
	var camera_panel := camera_panel_ui
	ui.add_child(camera_panel)
	camera_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	camera_panel.offset_left = -282
	camera_panel.offset_right = -24
	camera_panel.offset_top = 25
	camera_panel.offset_bottom = 94
	camera_panel.add_theme_stylebox_override("panel",panel_style(Color("#1c1833ed")))
	var view_labels := VBoxContainer.new()
	camera_panel.add_child(view_labels)
	camera_status = label("",15,GOLD)
	target_status = label("",18,CREAM)
	ball_status = label("",15,GOLD)
	ball_status.hide()
	view_labels.add_child(camera_status)
	view_labels.add_child(target_status)
	view_labels.add_child(ball_status)
	lesson.position = Vector2(24,25)
	lesson.add_theme_stylebox_override("panel",panel_style(Color("#1c1833ed")))
	var summary := VBoxContainer.new()
	lesson.add_child(summary)
	progress = label("",15,GOLD)
	headline = label("",30,CREAM)
	summary.add_child(progress)
	summary.add_child(headline)
	feedback = label("",22,GOLD)
	feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	feedback.add_theme_color_override("font_outline_color",INK)
	feedback.add_theme_constant_override("outline_size",8)
	ui.add_child(feedback)
	feedback.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	feedback.offset_top = 124
	coach_panel = PanelContainer.new()
	var dialog := coach_panel
	ui.add_child(dialog)
	dialog.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	dialog.offset_left = 24
	dialog.offset_right = -24
	dialog.offset_top = -108
	dialog.offset_bottom = -17
	dialog.add_theme_stylebox_override("panel",panel_style(Color("#1c1833ef")))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",15)
	dialog.add_child(row)
	var portrait := TextureRect.new()
	portrait.custom_minimum_size = Vector2(67,65)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture = Textures.load_asset("Coach-Portrait.png")
	row.add_child(portrait)
	var sidebar := VBoxContainer.new()
	row.add_child(sidebar)
	sidebar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sidebar.add_child(label("CHRIS GRAU  /  COACH",15,GOLD))
	instruction = label("",27 if touch_enabled else 22,CREAM)
	if touch_enabled:
		instruction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sidebar.add_child(instruction)
	if not touch_enabled:
		sidebar.add_child(label(CONTROLS,13,Color("#cec2d9")))
	else:
		touch_controls = TouchControls.new()
		ui.add_child(touch_controls)
	menu = PanelContainer.new()
	ui.add_child(menu)
	menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	menu.offset_left = -290
	menu.offset_right = 290
	menu.offset_top = -193
	menu.offset_bottom = 160
	menu.add_theme_stylebox_override("panel",panel_style(Color("#1c1833fa")))
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation",14)
	menu.add_child(stack)
	stack.add_child(label("GRAU ACADEMY  /  SESSION 01",19,GOLD))
	menu_title = label("FIRST TOUCH",52,CREAM)
	stack.add_child(menu_title)
	stack.add_child(label("Coach Chris takes Kenji through his first session.",20,CREAM))
	menu_button = Button.new()
	menu_button.text = "START TRAINING"
	menu_button.custom_minimum_size.y = 90 if touch_enabled else 48
	if touch_enabled:
		menu_button.add_theme_font_size_override("font_size",25)
	menu_button.pressed.connect(func(): reset(true))
	stack.add_child(menu_button)
	menu_free_button = Button.new()
	menu_free_button.text = "SKIP TO MATCH DAY  ▸"
	menu_free_button.custom_minimum_size.y = 60
	menu_free_button.add_theme_font_size_override("font_size",24)
	menu_free_button.pressed.connect(skip_to_hub)
	stack.add_child(menu_free_button)
	var credit := HBoxContainer.new()
	credit.alignment = BoxContainer.ALIGNMENT_CENTER
	credit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	credit.add_theme_constant_override("separation",12)
	stack.add_child(credit)
	credit.add_child(label("Powered by ChibiTek",16,GOLD))
	var brand_image := Textures.load_asset("ChibiTek.jpg")
	if brand_image:
		var logo := TextureRect.new()
		logo.texture = brand_image
		logo.custom_minimum_size = Vector2(126,43)
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		credit.add_child(logo)
	var skip_layer := CanvasLayer.new()
	skip_layer.layer = 5
	add_child(skip_layer)
	skip_button = Button.new()
	skip_button.text = "SKIP TO MATCH DAY ▸"
	skip_button.focus_mode = Control.FOCUS_NONE
	skip_button.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	skip_button.offset_left = -120
	skip_button.offset_right = 120
	skip_button.offset_top = 14
	skip_button.offset_bottom = 78
	skip_button.add_theme_font_size_override("font_size",22)
	var skip_style := StyleBoxFlat.new()
	skip_style.bg_color = GOLD
	skip_style.set_corner_radius_all(14)
	skip_style.border_color = INK
	skip_style.set_border_width_all(2)
	skip_button.add_theme_stylebox_override("normal",skip_style)
	var skip_hover := skip_style.duplicate() as StyleBoxFlat
	skip_hover.bg_color = Color("#ffe0a0")
	skip_button.add_theme_stylebox_override("hover",skip_hover)
	skip_button.add_theme_stylebox_override("pressed",skip_hover)
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		skip_button.add_theme_color_override(state,INK)
	skip_button.pressed.connect(skip_to_hub)
	skip_layer.add_child(skip_button)
	pause_button = Button.new()
	pause_button.text = "II  PAUSE"
	pause_button.focus_mode = Control.FOCUS_NONE
	pause_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	pause_button.offset_left = 24
	pause_button.offset_right = 164
	pause_button.offset_top = 150
	pause_button.offset_bottom = 214
	pause_button.add_theme_font_size_override("font_size", 22)
	var pause_style := skip_style.duplicate() as StyleBoxFlat
	pause_style.bg_color = Color("#1c1833ee")
	pause_style.border_color = GOLD
	pause_button.add_theme_stylebox_override("normal", pause_style)
	pause_button.add_theme_stylebox_override("hover", skip_hover)
	pause_button.add_theme_stylebox_override("pressed", skip_hover)
	for state in ["font_color", "font_focus_color"]:
		pause_button.add_theme_color_override(state, CREAM)
	for state in ["font_hover_color", "font_pressed_color"]:
		pause_button.add_theme_color_override(state, INK)
	pause_button.pressed.connect(open_pause)
	skip_layer.add_child(pause_button)
	pause_button.hide()
	gnomo = GnomoFeedback.new()
	gnomo.touch_layout = touch_enabled
	ui.add_child(gnomo)

func reset(play: bool) -> void:
	clear_ball_transitions()
	playing = play
	if not squad.is_empty():
		set_squad_visible(false)
	if scoreboard:
		scoreboard.hide()
	if hub_panel:
		hub_panel.hide()
	if touch_controls:
		touch_controls.power_visible = false
	if power_fx:
		power_fx.clear_charge()
	if menu_free_button:
		menu_free_button.text = "SKIP TO MATCH DAY  ▸"
	if touch_controls:
		touch_controls.clear_touches()
	phase = 0
	gate_index = 0
	timer = 0
	receive_sent = false
	shot_sent = false
	thread_sent = false
	pass_delay = -1
	ball_owner = 1
	kicker = null
	touch_clock = 0
	dribble_foot = 0
	kenji.recovery_time = 0
	coach.recovery_time = 0
	ball_velocity = Vector3.ZERO
	velocity = Vector3.ZERO
	kenji.position = START
	kenji.rotation.y = PI*.5
	coach.position = COACH_HOME
	coach.rotation.y = 0
	kenji.reset_physics_interpolation()
	coach.reset_physics_interpolation()
	menu.visible = not play
	view_yaw = PI*.5
	movement_active = false
	manual_look_time = 0
	look_offset = 0
	set_mouse_capture(play)
	set_camera_view(first_person)
	feedback.text = ""
	next_lesson(0)
	update_ball(0)
	ball.reset_physics_interpolation()
	update_targets()

func start_free_play() -> void:
	reset(true)
	next_lesson(PHASE_FREE)
	gate_index = GATES.size()
	ball_owner = 0
	thread_sent = false
	shot_sent = false
	update_ball(0)
	message("FREE PLAY!")
	update_targets()

func passed_gate(gate_at: Vector3) -> bool:
	# Count the gate when Kenji reaches it, or when he runs past its line downfield.
	var here := Vector2(kenji.position.x,kenji.position.z)
	if here.distance_to(Vector2(gate_at.x,gate_at.z)) < 2.2:
		return true
	return kenji.position.x >= gate_at.x+GATE_PASS_MARGIN

func next_lesson(number: int) -> void:
	phase = number
	headline.text = LESSONS[phase]
	if phase == PHASE_FREE:
		progress.text = "GRAU ACADEMY   /   FREE PLAY"
		instruction.text = "Free play! Dribble anywhere. Tap Pass to play with Coach Chris, tap Shoot to score." if touch_enabled else "Free play! Dribble anywhere. Press Q to pass with Coach Chris, Space to shoot at the goal."
	else:
		progress.text = "GRAU ACADEMY   /   %02d–04" % mini(phase+1,4)
		instruction.text = TOUCH_INSTRUCTIONS[phase] if touch_enabled else INSTRUCTIONS[phase]
	if phase == 4:
		playing = false
		set_mouse_capture(false)
		set_camera_view(first_person)
		menu_title.text = "SESSION COMPLETE"
		menu_button.text = "TRAIN AGAIN"
		menu_free_button.text = "MATCH DAY  ▸"
		menu.show()

func set_mouse_capture(captured: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured and not touch_enabled else Input.MOUSE_MODE_VISIBLE

func update_render_scale() -> void:
	var pixels := get_window().size
	var scale_factor := minf(2560.0/maxi(1,pixels.x),1440.0/maxi(1,pixels.y))
	if touch_enabled:
		scale_factor = minf(1440.0/maxi(1,pixels.x),720.0/maxi(1,pixels.y))
	get_viewport().scaling_3d_scale = clampf(scale_factor,.5,1.0)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_F8 or (event.physical_keycode == KEY_ESCAPE and gnomo.is_open())):
		gnomo.toggle()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F11:
		var window := get_window()
		if window.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]:
			window.mode = Window.MODE_WINDOWED
			window.size = windowed_size
			window.position = windowed_position
		else:
			window.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not playing:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		set_mouse_capture(false)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		set_mouse_capture(true)
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var turn: float = -event.screen_relative.x*.0026
		if not is_zero_approx(turn):
			view_yaw = wrapf(view_yaw+turn,-PI,PI)
			movement_yaw = wrapf(movement_yaw+turn,-PI,PI)
			manual_look_time = .85
		look_offset = clampf(look_offset - event.screen_relative.y*.0026,-.53,.88)

func view_forward() -> Vector3:
	return Vector3(sin(view_yaw),0,cos(view_yaw))

func set_camera_view(use_first_person: bool) -> void:
	if use_first_person != first_person:
		if not first_person:
			view_yaw = camera_yaw
		movement_active = false
		manual_look_time = 0
	first_person = use_first_person
	camera.set_cull_mask_value(2,not (playing and first_person))
	camera_status.text = "FIRST PERSON   /   V TO SWITCH" if first_person else "THIRD PERSON   /   V TO SWITCH"
	if touch_enabled:
		camera_status.text = "FIRST PERSON" if first_person else "THIRD PERSON"
	camera_anchor = kenji.position
	camera_yaw = view_yaw
	camera_pitch = look_offset+(-.47 if playing and first_person else -.29)
	sprint_frame = 0
	ball_pan = 0
	update_camera(0)

func _process(delta: float) -> void:
	update_technique_buttons()
	if skip_button:
		var blocked: bool = gnomo.is_open()
		skip_button.visible = playing and phase < 4 and not blocked
	update_tutorial_hud_visibility()
	if pause_button:
		var in_match := phase == PHASE_MATCH and match_state != "over"
		var in_free := phase == PHASE_FREE and playing
		pause_button.text = "II  PAUSE" if in_match else "MENU"
		pause_button.visible = playing and (in_match or in_free) and not gnomo.is_open() and not hub_panel.visible
	var window := get_window()
	if touch_controls:
		touch_controls.visible = playing and not gnomo.is_open()
	if not OS.has_feature("web") and window.mode == Window.MODE_MAXIMIZED:
		window.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
	elif window.mode == Window.MODE_WINDOWED:
		windowed_size = window.size
		windowed_position = window.position
	if playing:
		update_camera(delta)

func update_camera(delta: float) -> void:
	var player_at := kenji.get_global_transform_interpolated().origin if delta > 0 else kenji.position
	var close_view := playing and first_person
	if close_view:
		camera.fov = 80
		camera.position = player_at+Vector3.UP*1.51
		point_camera(view_yaw,clampf(look_offset-.47,-1.22,.82))
		ball_status.hide()
		return
	var follow := 1.0-exp(-delta*10.0)
	var steering := 1.0-exp(-delta*13.0)
	camera_yaw = lerp_angle(camera_yaw,view_yaw,steering)
	sprint_frame = lerpf(sprint_frame,smoothstep(4.8,8.3,velocity.length()),follow)
	var tracking_pass := playing and phase > 0 and ball_owner != 0
	var ball_at := ball.get_global_transform_interpolated().origin if delta > 0 else ball.position
	var ball_separation := player_at.distance_to(ball_at)
	var pass_frame := smoothstep(2.0,10.0,ball_separation) if tracking_pass else 0.0
	var forward := Vector3(sin(camera_yaw),0,cos(camera_yaw))
	var right := forward.cross(Vector3.UP)
	camera_anchor = camera_anchor.lerp(player_at+velocity*.055,follow)
	camera.fov = lerpf(camera.fov,64.0+4.0*sprint_frame+5.0*pass_frame,follow if delta > 0 else 1.0)
	if phase == PHASE_MATCH:
		# Wider, higher match camera so teammates ~14 m away and passing options stay visible.
		camera.fov = lerpf(camera.fov, 70.0 + 3.0*sprint_frame, follow if delta > 0 else 1.0)
		camera.position = camera_anchor + Vector3.UP*(6.2+.3*sprint_frame) + right*.4
		camera.position -= forward*(12.5+.8*sprint_frame)
	else:
		camera.position = camera_anchor + Vector3.UP*(2.74+.22*sprint_frame) + right*.63
		camera.position -= forward*(4.75+.75*sprint_frame+.65*pass_frame)
	var to_ball := ball_at-camera.position
	var pitch := clampf(look_offset-.29,-1.22,.82)
	var pan := 0.0
	var track_ball := playing and (tracking_pass or ball_owner == 0)
	if track_ball:
		var viewport_size := get_viewport().get_visible_rect().size
		var half_horizontal := atan(tan(deg_to_rad(camera.fov*.5))*viewport_size.aspect())
		var bearing := angle_difference(camera_yaw,atan2(to_ball.x,to_ball.z))
		var player_direction := player_at-camera.position
		var player_bearing := angle_difference(camera_yaw,atan2(player_direction.x,player_direction.z))
		var safe_angle := half_horizontal-.14
		var bearing_limit := maxf(.12,safe_angle-.12)
		pan = clampf(bearing-clampf(bearing,-bearing_limit,bearing_limit)+bearing*.07,-.87,.87)
		pan = clampf(pan,player_bearing-safe_angle,player_bearing+safe_angle)
		var ball_pitch := atan2(to_ball.y,Vector2(to_ball.x,to_ball.z).length())
		pitch = minf(pitch,ball_pitch+deg_to_rad(camera.fov*.28))
	ball_pan = lerpf(ball_pan,pan,steering)
	camera_pitch = lerpf(camera_pitch,pitch,steering)
	point_camera(camera_yaw+ball_pan,camera_pitch)
	update_ball_indicator(track_ball,ball_at)

func point_camera(yaw: float,pitch: float) -> void:
	var aim := Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))
	camera.look_at(camera.position+aim)

func update_ball_indicator(tracking: bool, ball_at: Vector3) -> void:
	var bounds := get_viewport().get_visible_rect()
	var safe_frame := Rect2(bounds.size*Vector2(.04,.05),bounds.size*Vector2(.92,.80))
	ball_status.visible = tracking and (camera.is_position_behind(ball_at) or not safe_frame.has_point(camera.unproject_position(ball_at)))
	if ball_status.visible:
		var direction := ball_at-camera.position
		var angle := angle_difference(camera_yaw+ball_pan,atan2(direction.x,direction.z))
		var arrow := "←" if angle > .3 else ("→" if angle < -.3 else "↓")
		ball_status.text = "%s  BALL  ·  %d m" % [arrow,roundi(kenji.position.distance_to(ball_at))]

func update_objective() -> void:
	if not playing:
		target_status.text = "FIRST TOUCH"
		return
	var destination: Vector3
	var objective: String
	if phase == PHASE_MATCH:
		destination = goal_target(0)
		objective = "Opponent goal"
		var off := destination - kenji.position
		off.y = 0
		var fwd := view_forward()
		var brg := atan2(off.dot(fwd.cross(Vector3.UP)), off.dot(fwd))
		var arr := ["↑","↗","→","↘","↓","↙","←","↖"]
		target_status.text = "%s  %s  ·  %d m" % [arr[posmod(roundi(brg/(PI*.25)),arr.size())], objective, roundi(off.length())]
		return
	match phase:
		0:
			destination = GATES[gate_index]
			objective = "Gate %d / %d" % [gate_index+1,GATES.size()]
		1:
			destination = RECEIVE
			objective = "Receive here"
		2:
			destination = coach.position
			objective = "Coach Chris"
		PHASE_FREE:
			destination = Vector3(Arena.HALF,0,0)
			objective = "Goal"
		_:
			destination = Vector3(Arena.HALF,0,0) if ball_owner == 0 or shot_sent else ball.position
			objective = "Goal" if ball_owner == 0 or shot_sent else "Return pass"
	var offset := destination - kenji.position
	offset.y = 0
	var forward := view_forward()
	var bearing := atan2(offset.dot(forward.cross(Vector3.UP)),offset.dot(forward))
	var arrows := ["↑","↗","→","↘","↓","↙","←","↖"]
	var direction: String = arrows[posmod(roundi(bearing/(PI*.25)),arrows.size())]
	target_status.text = "%s  %s  ·  %d m" % [direction,objective,roundi(offset.length())]

func key_pressed(code: int) -> bool:
	var held := Input.is_physical_key_pressed(code)
	var previous: bool = edge.get(code,false)
	edge[code] = held
	return held and not previous

func message(words: String) -> void:
	feedback.text = words
	timer = 1.5

func move_actor(actor: Node3D, direction: Vector3, delta: float) -> void:
	var origin := actor.position
	actor.position += direction*delta
	actor.position.x = clampf(actor.position.x,19,Arena.HALF-.15)
	actor.position.z = clampf(actor.position.z,-15,15)
	var travel: Vector3 = actor.position-origin
	if first_person:
		actor.rotation.y = view_yaw
	elif travel.length() > .2*delta:
		actor.rotation.y = rotate_toward(actor.rotation.y,atan2(travel.x,travel.z),delta*16)
	actor.motion(travel.length()/maxf(delta,.0001),delta)

func movement_direction(side: float, ahead: float) -> Vector3:
	if is_zero_approx(side) and is_zero_approx(ahead):
		movement_active = false
		return Vector3.ZERO
	# Hold the starting heading for a continuous input so that camera follow
	# cannot steer a held side input into a circle.
	if not movement_active:
		movement_yaw = camera_yaw if not first_person else view_yaw
		movement_active = true
	var forward := view_forward() if first_person else Vector3(sin(movement_yaw),0,cos(movement_yaw))
	return (forward*ahead+forward.cross(Vector3.UP)*side).limit_length()

func follow_running_direction(movement: Vector3,delta: float) -> void:
	manual_look_time = maxf(0,manual_look_time-delta)
	if not first_person and manual_look_time == 0 and not movement.is_zero_approx() and velocity.length_squared() > 1.0:
		view_yaw = kenji.rotation.y

func _physics_process(delta: float) -> void:
	if gnomo.is_open():
		return
	var restart := key_pressed(KEY_R)
	var switch_view := key_pressed(KEY_V)
	var thread := key_pressed(KEY_Q)
	var shoot := key_pressed(KEY_SPACE)
	if phase == PHASE_MATCH:
		match_physics_entry(delta, restart, switch_view, thread, shoot)
		return
	if restart:
		reset(true)
	if not playing:
		update_tutorial_hud_visibility()
		return
	if switch_view:
		set_camera_view(not first_person)
	var x := int(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) - int(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT))
	var z := int(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)) - int(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN))
	var stick := Vector2(x,-z)
	var sprint := Input.is_physical_key_pressed(KEY_SHIFT)
	if touch_controls:
		if not touch_controls.movement.is_zero_approx():
			stick = touch_controls.movement
		sprint = sprint or touch_controls.sprinting
		thread = thread or touch_controls.pass_requested
		shoot = shoot or touch_controls.shot_requested
		touch_controls.pass_requested = false
		touch_controls.shot_requested = false
	var movement := movement_direction(stick.x,-stick.y)
	var run_speed := 8.3 if sprint else (2.05 if Input.is_physical_key_pressed(KEY_CTRL) else 5.1)
	var acceleration := (BASE_PLAYER_TURN_ACCEL if movement.dot(velocity) <= 0.0 else BASE_PLAYER_ACCEL) * cond_player_grip
	velocity = velocity.move_toward(movement*run_speed,acceleration*delta)
	move_actor(kenji,velocity if kicker != kenji else Vector3.ZERO,delta)
	follow_running_direction(movement,delta)
	coach.motion(0,delta)
	timer = maxf(0,timer-delta)
	if timer == 0:
		feedback.text = ""
	if phase == 0 and passed_gate(GATES[gate_index]):
		gate_index += 1
		message("GATE %d / 3" % gate_index)
		if gate_index >= GATES.size():
			next_lesson(1)
	if phase == 1 and not receive_sent and kicker == null and ball_owner == 1 and (kenji.position.distance_to(RECEIVE) < RECEIVE_RADIUS or kenji.position.x >= RECEIVE.x+RECEIVE_PASS_MARGIN):
		# Pass to where Kenji actually is, so overshooting the circle still gets him the ball.
		send_ball(coach,kenji.position,13.0)
		receive_sent = true
	if phase == 2 and thread and ball_owner == 0 and kicker == null:
		send_ball(kenji,coach.position,19)
		thread_sent = true
		message("THREAD PASS!")
	if phase in [3,PHASE_FREE] and pass_delay >= 0:
		pass_delay -= delta
		if pass_delay <= 0:
			send_ball(coach,kenji.position,14)
			pass_delay = -1
	if phase == PHASE_FREE and kicker == null:
		if thread and ball_owner == 0:
			send_ball(kenji,coach.position,17)
			thread_sent = true
		elif thread and ball_owner == 1:
			send_ball(coach,kenji.position,14)
		if shoot and ball_owner == 0:
			var free_aim := clampf(kenji.position.z*.20,-3.1,3.1)
			send_ball(kenji,Vector3(Arena.HALF+2,0,free_aim),26)
			shot_sent = true
			message("STRIKE!")
	if phase == 3 and shoot and ball_owner == 0 and kicker == null:
		var z_aim := clampf(kenji.position.z*.20,-3.1,3.1)
		send_ball(kenji,Vector3(Arena.HALF+2,0,z_aim),26)
		shot_sent = true
		message("STRIKE!")
	update_ball(delta)
	update_targets()

func send_ball(actor: Node3D, target: Vector3, speed: float) -> void:
	if kicker != null:
		return
	kicker = actor
	kick_elapsed = 0
	kick_power = speed
	var direction := target-ball.position
	direction.y = 0
	if direction.length_squared() < .0001:
		direction = Vector3(sin(actor.rotation.y),0,cos(actor.rotation.y))
	kick_direction = direction.normalized()
	kick_contact = ball.position-kick_direction*BALL_RADIUS
	kick_start = actor.position
	var approach := kick_contact-kick_start
	approach.y = 0
	kick_step = approach-approach.limit_length(.35)
	var local_ball := actor.to_local(ball.position)
	kick_foot = 0 if local_ball.x < -.04 else 1
	ball_velocity = Vector3.ZERO

func update_kick(delta: float) -> void:
	kick_elapsed += delta
	var progress := clampf(kick_elapsed/KICK_WINDUP,0,1)
	if kick_settle and phase == PHASE_MATCH:
		ball.position = kick_settle_from.lerp(kick_settle_to, smoothstep(0.0, 1.0, progress))
		kick_contact = ball.position - kick_direction * BALL_RADIUS
		if progress >= 1.0:
			kick_settle = false
	var to_ball := ball.position-kicker.position
	kicker.rotation.y = rotate_toward(kicker.rotation.y,atan2(to_ball.x,to_ball.z),21.0*delta)
	kicker.position = kick_start+kick_step*smoothstep(0,.88,progress)
	var windup := kick_contact-kick_direction*(1.0-progress)*.22
	kicker.strike_pose(kick_power >= 24,kick_foot,progress*.47,smoothstep(0,.85,progress))
	kicker.reach_ball(windup,kick_direction,kick_foot,smoothstep(0,1,progress))
	if progress < 1:
		return
	if kicker.boot_tip(kick_foot).distance_to(kick_contact) > .025:
		if kick_elapsed > .50:
			if kicker == coach:
				receive_sent = false
				pass_delay = .25 if phase == 3 else -1.0
			else:
				thread_sent = false
				shot_sent = false
				message("SETTLE THE BALL AND TRY AGAIN")
			kicker = null
			chip_pending = false
			kick_settle = false
			return
		# Let the plant step close the remaining gap before the strike.
		kick_step += kicker.position.direction_to(Vector3(kick_contact.x,kicker.position.y,kick_contact.z))*.04
		return
	kicker.finish_kick(kick_contact,kick_direction,kick_foot,kick_power >= 24)
	ball_owner = -1
	ball_velocity = kick_direction*kick_power
	if chip_pending and phase == PHASE_MATCH:
		launch_chip(6.2)
	chip_pending = false
	kicker = null

func collect(index: int) -> void:
	ball_owner = index
	ball_velocity = Vector3.ZERO
	touch_clock = 0
	if phase == PHASE_FREE:
		if index == 1 and thread_sent:
			thread_sent = false
			pass_delay = .6
		return
	if phase == 1:
		next_lesson(2)
		message("FIRST TOUCH!")
	elif phase == 2 and index == 1:
		thread_sent = false
		next_lesson(3)
		pass_delay = .7
		message("PASS COMPLETE")
	elif phase == 3 and index == 0:
		message("SHOOT WITH SPACE")

func update_ball(delta: float) -> void:
	if kicker != null:
		update_kick(delta)
		return
	if ball_owner == 0:
		update_dribble(delta)
		return
	if ball_owner >= 0:
		var front := Vector3(sin(coach.rotation.y),0,cos(coach.rotation.y))
		ball.position = coach.position+front*.44+Vector3.UP*BALL_RADIUS
		return
	roll_ball(delta)
	ball_velocity = ball_velocity.move_toward(Vector3.ZERO,delta*3.2)
	var p := ball.position-Vector3.UP*BALL_RADIUS
	if phase == 2 and thread_sent and p.distance_to(coach.position) < .8:
		collect(1)
	elif not thread_sent and not shot_sent and p.distance_to(kenji.position) < .83:
		collect(0)
	elif phase == 3 and shot_sent and p.x >= Arena.HALF and absf(p.z)<Arena.GOAL-.15:
		message("GOAL!")
		next_lesson(4)
	elif phase == PHASE_FREE and shot_sent and p.x >= Arena.HALF and absf(p.z)<Arena.GOAL-.15:
		free_goals += 1
		message("GOAL!  ×%d" % free_goals)
		shot_sent = false
		collect(0)
	elif absf(p.x) > Arena.HALF+2.1 or absf(p.z) > 16 or ball_velocity.length() < .8:
		if phase == 1:
			receive_sent = false
			# Put the loose ball back at Coach Chris's feet before he passes again.
			coach.position = COACH_HOME
			ball.position = coach.position+Vector3(sin(coach.rotation.y),0,cos(coach.rotation.y))*.44+Vector3.UP*BALL_RADIUS
			ball_velocity = Vector3.ZERO
			ball_owner = 1
			message("BACK TO THE CIRCLE")
		elif phase == 2:
			thread_sent = false
			collect(0)
		elif phase == 3:
			shot_sent = false
			collect(0)
		elif phase == PHASE_FREE:
			thread_sent = false
			shot_sent = false
			collect(0)

func update_dribble(delta: float) -> void:
	if dribble_lock > 0.0:
		return
	var speed := velocity.length()
	var forward := velocity.normalized() if speed > .45 else Vector3(sin(kenji.rotation.y),0,cos(kenji.rotation.y))
	var desired := kenji.position+forward*.44
	var offset := desired-(ball.position-Vector3.UP*BALL_RADIUS)
	var steering := (offset*7.0).limit_length(6.0) if speed > .45 or offset.length() > .80 else Vector3.ZERO
	ball_velocity = ball_velocity.move_toward(velocity+steering,30.0*delta)
	roll_ball(delta)
	if speed < .65:
		touch_clock = 0
		return
	var cadence := lerpf(.43,.31,smoothstep(2.0,8.3,speed))
	touch_clock = minf(touch_clock+delta,cadence)
	var contact := ball.position-forward*BALL_RADIUS
	var blend := smoothstep(cadence-.13,cadence,touch_clock)
	if blend > 0 and kenji.position.distance_to(contact) < .74:
		kenji.reach_ball(contact,forward,dribble_foot,blend)
		if touch_clock >= cadence and kenji.boot_tip(dribble_foot).distance_to(contact) <= .035:
			ball_velocity = velocity+forward*.32
			dribble_foot = 1-dribble_foot
			touch_clock = 0

func roll_ball(delta: float) -> void:
	ball.position += ball_velocity*delta
	ball.rotation.x += ball_velocity.z*delta/BALL_RADIUS
	ball.rotation.z -= ball_velocity.x*delta/BALL_RADIUS

func update_targets() -> void:
	update_objective()
	var tutorial_view := phase in [0, 1, 2, 3] and not (hub_panel != null and hub_panel.visible)
	marker.visible = tutorial_view and phase in [0, 1]
	gate.visible = tutorial_view and phase in [0, 2]
	if phase == 0:
		marker.position = GATES[gate_index] + Vector3.UP*.025
		gate.position = GATES[gate_index]
	elif phase == 1:
		marker.position = RECEIVE + Vector3.UP*.025
	elif phase == 2:
		gate.position = kenji.position.lerp(coach.position,.55)
		gate.rotation.y = atan2(coach.position.x-kenji.position.x,coach.position.z-kenji.position.z)+PI*.5
	tracer.visible = thread_sent and ball_owner < 0
	if tracer.visible:
		tracer.position = ball.position-ball_velocity.normalized()*.55
		tracer.rotation.y = atan2(ball_velocity.x,ball_velocity.z)
	update_tutorial_hud_visibility()

func smoke_test() -> void:
	assert(kenji.skeleton.get_bone_count() == 45 and coach.skeleton.get_bone_count() == 45)
	reset(true)
	assert(not first_person and camera.get_cull_mask_value(2) and camera.projection == Camera3D.PROJECTION_PERSPECTIVE)
	assert(camera.position.distance_to(kenji.position) < 6)
	set_camera_view(true)
	assert(not camera.get_cull_mask_value(2) and camera.position.distance_to(kenji.position) < 2)
	for checkpoint in GATES:
		kenji.position = checkpoint
		_physics_process(.016)
	assert(phase == 1)
	kenji.position = RECEIVE
	for step in range(85):
		_physics_process(1.0/60)
	assert(phase == 2 and ball_owner == 0)
	thread_sent = true
	send_ball(kenji,coach.position,19)
	for step in range(80):
		_physics_process(1.0/60)
	assert(phase == 3)
	set_camera_view(false)
	assert(camera.get_cull_mask_value(2))
	for step in range(100):
		_physics_process(1.0/60)
	assert(ball_owner == 0)
	shot_sent = true
	send_ball(kenji,Vector3(54.5,0,.65),26)
	for step in range(110):
		_physics_process(1.0/60)
	assert(phase == 4 and menu.visible)
	print("PASS: close third-person, first-person, footwork, receive, pass, return, goal and completion")
	get_tree().quit()

# =====================================================================
# Academy hub, match, power-ups, recruits (HNC owned gameplay)
# =====================================================================

func team_info(id: String) -> Dictionary:
	return TEAMS.get(id, TEAMS["grau"])

func kenji_position_slot() -> String:
	var lineup: Dictionary = profile_data.get("lineup", {})
	for slot in ["GK", "DEF", "MID", "FWD"]:
		if lineup.get(slot, "") == "kenji":
			return slot
	return "FWD"

func apply_team_colors() -> void:
	var home := team_info(str(profile_data.get("team", "grau")))
	var appearance: Dictionary = profile_data.get("appearance", {})
	var primary: String = str(appearance.get("kit_primary", home["primary"]))
	var secondary: String = str(appearance.get("kit_secondary", home["secondary"]))
	var away := team_info(str(profile_data.get("opponent_team", "blue")))
	if away["primary"] == primary:
		away = TEAMS["green"] if primary != TEAMS["green"]["primary"] else TEAMS["red"]
	for p in squad:
		var node: Node3D = p["node"]
		if int(p["team"]) == 0:
			node.set_appearance({"kit_primary": primary, "kit_secondary": secondary})
		else:
			node.set_appearance({"kit_primary": away["primary"], "kit_secondary": away["secondary"]})

func build_squad() -> void:
	squad.clear()
	squad.append({"node": kenji, "team": 0, "gk": false, "home": Vector3(-4, 0, 0), "vel": Vector3.ZERO, "think": 0.0, "decide": 0.0})
	squad.append({"node": coach, "team": 1, "gk": false, "home": Vector3(12, 0, -6), "vel": Vector3.ZERO, "think": 0.0, "decide": 0.0})
	var specs := [
		{"asset": "assets/Kenji-Grau-10.glb", "h": 1.63, "kit": true, "gloves": false, "team": 0, "gk": false, "home": Vector3(-14, 0, 7)},
		{"asset": "assets/Kenji-Grau-10.glb", "h": 1.63, "kit": true, "gloves": true, "team": 0, "gk": true, "home": Vector3(-50, 0, 0)},
		{"asset": "assets/Chris-Grau-09.glb", "h": 1.81, "kit": false, "gloves": false, "team": 1, "gk": false, "home": Vector3(12, 0, 6)},
		{"asset": "assets/Chris-Grau-09.glb", "h": 1.81, "kit": false, "gloves": true, "team": 1, "gk": true, "home": Vector3(50, 0, 0)},
	]
	# Insert order: [0]=Kenji, [1]=home mate, [2]=home GK, [3]=Coach, [4]=away mate, [5]=away GK.
	var created: Array[Dictionary] = []
	for spec in specs:
		var c := Character.new()
		add_child(c)
		c.setup(spec["asset"], spec["h"], spec["kit"], spec["gloves"])
		c.hide()
		created.append({"node": c, "team": spec["team"], "gk": spec["gk"], "home": spec["home"], "vel": Vector3.ZERO, "think": 0.0, "decide": 0.0})
	var coach_entry: Dictionary = squad[1]
	squad = [squad[0], created[0], created[1], coach_entry, created[2], created[3]]
	apply_team_colors()

func build_power_fx() -> void:
	if ResourceLoader.exists("res://soccer_powerups.gd"):
		var script: Variant = load("res://soccer_powerups.gd")
		if script is GDScript and (script as GDScript).can_instantiate():
			power_fx = (script as GDScript).new()
			add_child(power_fx)

func set_squad_visible(shown: bool) -> void:
	for i in range(squad.size()):
		var node: Node3D = squad[i]["node"]
		if node == kenji:
			continue
		if node == coach:
			node.show()
			continue
		node.visible = shown

func hub_button(text: String, action: Callable, height := 58.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = height
	b.add_theme_font_size_override("font_size", 22)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	hub_stack.add_child(b)
	return b

func build_hub() -> void:
	hub_panel = PanelContainer.new()
	menu.get_parent().add_child(hub_panel)
	hub_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	hub_panel.offset_left = -330
	hub_panel.offset_right = 330
	hub_panel.offset_top = -330
	hub_panel.offset_bottom = 330
	hub_panel.add_theme_stylebox_override("panel", panel_style(Color("#1c1833fa")))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hub_panel.add_child(scroll)
	hub_stack = VBoxContainer.new()
	hub_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hub_stack.add_theme_constant_override("separation", 10)
	scroll.add_child(hub_stack)
	# The original tutorial menu gains an Academy button.
	var academy_button := Button.new()
	academy_button.text = "GRAU ACADEMY  ▸  MATCH · RECRUIT · TEAM"
	academy_button.custom_minimum_size.y = 60
	academy_button.add_theme_font_size_override("font_size", 22)
	academy_button.pressed.connect(func(): open_hub("home"))
	var menu_stack := menu.get_child(0)
	menu_stack.add_child(academy_button)
	menu_stack.move_child(academy_button, menu_free_button.get_index() + 1)
	menu.offset_bottom = 250
	scoreboard = label("", 26, CREAM)
	scoreboard.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	scoreboard.add_theme_color_override("font_outline_color", INK)
	scoreboard.add_theme_constant_override("outline_size", 8)
	menu.get_parent().add_child(scoreboard)
	scoreboard.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	scoreboard.offset_left = -300
	scoreboard.offset_right = 300
	scoreboard.offset_top = 84
	scoreboard.hide()
	hub_panel.hide()

func clear_hub() -> void:
	for child in hub_stack.get_children():
		hub_stack.remove_child(child)
		child.queue_free()

func open_hub(view: String) -> void:
	hub_view = view
	playing = false
	if view != "paused":
		restore_conditions()
	menu.hide()
	hub_panel.show()
	update_tutorial_hud_visibility()
	set_mouse_capture(false)
	if power_fx:
		power_fx.clear_charge()
	clear_hub()
	match view:
		"team":
			build_team_view()
		"lineup":
			build_lineup_view()
		"recruit":
			build_recruit_view()
		"end":
			build_end_view()
		"paused":
			build_pause_view()
		_:
			build_home_view()

func tickets_line() -> String:
	return "TICKETS  %d      MATCHES  %d      WINS  %d" % [int(profile_data.get("tickets", 0)), int(profile_data.get("matches_played", 0)), int(profile_data.get("matches_won", 0))]

func build_home_view() -> void:
	hub_stack.add_child(label("GRAU ACADEMY", 20, GOLD))
	hub_stack.add_child(label("MATCH DAY", 46, CREAM))
	hub_stack.add_child(label(tickets_line(), 20, GOLD))
	var saved: Variant = profile_data.get("match")
	if saved is Dictionary and not str(saved.get("id", "")).is_empty():
		hub_button("CONTINUE MATCH  (%d - %d)" % [int(saved.get("score", [0, 0])[0]), int(saved.get("score", [0, 0])[1])], func(): start_match(saved), 72)
	hub_button("PLAY MATCH  ▸", func(): start_match({}), 80)
	hub_button("TUTORIAL", func(): hub_panel.hide(); reset(true))
	add_conditions_buttons()
	hub_button("FREE PLAY", func(): hub_panel.hide(); start_free_play())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	hub_stack.add_child(row)
	for entry in [["TEAM & KIT", "team"], ["LINEUP", "lineup"], ["RECRUIT", "recruit"]]:
		var b := Button.new()
		b.text = entry[0]
		b.custom_minimum_size = Vector2(0, 58)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 20)
		b.pressed.connect(open_hub.bind(entry[1]))
		row.add_child(b)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 10)
	hub_stack.add_child(row2)
	for entry in [["SAVE GAME", save_now], ["LOAD GAME", load_now]]:
		var b := Button.new()
		b.text = entry[0]
		b.custom_minimum_size = Vector2(0, 52)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 20)
		b.pressed.connect(entry[1])
		row2.add_child(b)
	if profile and profile.status in ["corrupt_archived", "backup_loaded", "newer_version"]:
		var note := {"corrupt_archived": "Save file was damaged; started a fresh profile (damaged file kept).",
			"backup_loaded": "Save file was damaged; restored the backup.",
			"newer_version": "Save is from a newer version; not overwriting it."}
		hub_stack.add_child(label(note[profile.status], 16, GOLD))

func save_now() -> void:
	if phase == PHASE_MATCH and match_state != "over":
		profile_data["match"] = match_snapshot()
	var ok: bool = profile.save_profile()
	message("SAVED" if ok else "SAVE NOT WRITTEN")

func load_now() -> void:
	profile_data = profile.load_profile()
	apply_team_colors()
	var saved: Variant = profile_data.get("match")
	if saved is Dictionary and not str(saved.get("id", "")).is_empty():
		start_match(saved)
	else:
		open_hub("home")
		message("LOADED")

func autosave() -> void:
	if profile == null:
		return
	if phase == PHASE_MATCH and match_state != "over":
		profile_data["match"] = match_snapshot()
	profile.save_profile()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		if profile != null and not profile.locked:
			autosave()

# ---------------- Team / kit ----------------
func build_team_view() -> void:
	hub_stack.add_child(label("TEAM & KIT", 40, CREAM))
	hub_stack.add_child(label("YOUR TEAM", 18, GOLD))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	hub_stack.add_child(grid)
	for id in TEAMS.keys():
		var b := Button.new()
		var selected: bool = str(profile_data.get("team", "grau")) == id
		b.text = ("✓ " if selected else "") + TEAMS[id]["name"]
		b.custom_minimum_size = Vector2(300, 58)
		b.add_theme_font_size_override("font_size", 20)
		b.pressed.connect(func():
			profile_data["team"] = id
			profile_data["appearance"] = {"kit_primary": TEAMS[id]["primary"], "kit_secondary": TEAMS[id]["secondary"]}
			apply_team_colors(); autosave(); open_hub("team"))
		grid.add_child(b)
	hub_stack.add_child(label("OPPONENT", 18, GOLD))
	var opp := HBoxContainer.new()
	opp.add_theme_constant_override("separation", 10)
	hub_stack.add_child(opp)
	for id in TEAMS.keys():
		var b := Button.new()
		b.text = ("✓ " if str(profile_data.get("opponent_team", "blue")) == id else "") + TEAMS[id]["name"]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 52
		b.add_theme_font_size_override("font_size", 16)
		b.pressed.connect(func():
			profile_data["opponent_team"] = id
			apply_team_colors(); autosave(); open_hub("team"))
		opp.add_child(b)
	hub_stack.add_child(label("KIT COLORS", 18, GOLD))
	var swatches := [["#420309", "#b05e10"], ["#123a8c", "#dfe9ff"], ["#0f5a2a", "#f2f2e6"], ["#9c1020", "#1b1b1b"], ["#c9971a", "#20203a"], ["#5b2a86", "#f0c8ff"], ["#f4f4f4", "#202020"]]
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 8)
	hub_stack.add_child(srow)
	for pair in swatches:
		var b := Button.new()
		b.custom_minimum_size = Vector2(80, 64)
		var style := StyleBoxFlat.new()
		style.bg_color = Color.html(pair[0])
		style.border_color = Color.html(pair[1])
		style.set_border_width_all(6)
		style.set_corner_radius_all(12)
		b.add_theme_stylebox_override("normal", style)
		b.add_theme_stylebox_override("hover", style)
		b.add_theme_stylebox_override("pressed", style)
		b.pressed.connect(func():
			profile_data["appearance"] = {"kit_primary": pair[0], "kit_secondary": pair[1]}
			apply_team_colors(); autosave(); open_hub("team"))
		srow.add_child(b)
	hub_button("◂ BACK", func(): open_hub("home"))

# ---------------- Lineup ----------------
const STARTING_SLOTS := ["GK", "DEF", "MID"]
const SLOT_LABELS := {"GK": "GOALKEEPER", "DEF": "OUTFIELD 1", "MID": "OUTFIELD 2"}

func build_lineup_view() -> void:
	hub_stack.add_child(label("LINEUP  ·  STARTING 3", 40, CREAM))
	hub_stack.add_child(label("3v3: one goalkeeper + two outfield players. Tap a player to move them to the next slot.", 18, GOLD))
	var roster: Array = profile_data.get("roster", [])
	var st := starting_three()
	var starters: Array = [st["gk"]] + st["out"]
	for k in range(3):
		var slot: String = STARTING_SLOTS[k]
		var who := "— empty —"
		for r in roster:
			if r["uid"] == starters[k]:
				who = "%s  [%s]" % [r["name"], r["rank"]]
		hub_stack.add_child(label("%s:  %s" % [SLOT_LABELS[slot], who], 22, CREAM))
	hub_stack.add_child(label("YOUR SQUAD (%d)" % roster.size(), 18, GOLD))
	var lineup: Dictionary = profile_data.get("lineup", {})
	for r in roster:
		var current := "bench"
		for slot in STARTING_SLOTS:
			if str(lineup.get(slot, "")) == r["uid"] and r["uid"] in starters:
				current = SLOT_LABELS[slot]
		if current == "bench" and r["uid"] in starters:
			current = "STARTING (auto)"
		var b := Button.new()
		b.text = "%s   %s   ·  %s" % [r["name"], r["rank"], current]
		b.custom_minimum_size.y = 54
		b.add_theme_font_size_override("font_size", 20)
		var uid: String = r["uid"]
		b.pressed.connect(func(): cycle_lineup(uid))
		hub_stack.add_child(b)
	hub_button("◂ BACK", func(): open_hub("home"))

func cycle_lineup(uid: String) -> void:
	var order := ["", "GK", "DEF", "MID"]
	var lineup: Dictionary = profile_data["lineup"]
	var current := ""
	for slot in ["GK", "DEF", "MID", "FWD"]:
		if str(lineup.get(slot, "")) == uid:
			current = slot if slot in STARTING_SLOTS else ""
	var next: String = order[(order.find(current) + 1) % order.size()]
	for slot in ["GK", "DEF", "MID", "FWD"]:
		if str(lineup.get(slot, "")) == uid:
			lineup[slot] = ""
	if next != "":
		lineup[next] = uid
	autosave()
	open_hub("lineup")

# ---------------- Recruit ----------------
func roll_rank() -> String:
	var roll := randf() * 100.0
	var acc := 0.0
	for i in range(RANKS.size()):
		acc += RANK_ODDS[i]
		if roll < acc:
			return RANKS[i]
	return RANKS[0]

var recruit_error := ""

func recruit_pull(count: int) -> Array:
	var got: Array = []
	var tickets := int(profile_data.get("tickets", 0))
	if count <= 0 or count > tickets:
		recruit_error = "NOT ENOUGH TICKETS" if count > tickets else "INVALID PULL"
		return got
	recruit_error = ""
	for i in range(count):
		var rank := roll_rank()
		var positions := ["GK", "DEF", "MID", "FWD"]
		var entry := {"uid": "r%d_%d" % [int(Time.get_unix_time_from_system()), randi() % 100000],
			"name": RECRUIT_NAMES[randi() % RECRUIT_NAMES.size()], "rank": rank,
			"position": positions[randi() % 4], "source": "recruit"}
		profile_data["roster"].append(entry)
		got.append(entry)
	profile_data["tickets"] = tickets - count
	if count > 0:
		autosave()
	return got

func build_recruit_view(results: Array = []) -> void:
	hub_stack.add_child(label("RECRUIT", 40, CREAM))
	hub_stack.add_child(label(tickets_line(), 20, GOLD))
	hub_stack.add_child(label("Win a match to earn 1 ticket. 1 ticket = 1 recruit.", 18, CREAM))
	var tickets := int(profile_data.get("tickets", 0))
	var one := hub_button("RECRUIT  ×1   (1 ticket)", func(): build_recruit_results(recruit_pull(1)), 70)
	one.disabled = tickets < 1
	var ten := hub_button("RECRUIT  ×10   (10 tickets)", func(): build_recruit_results(recruit_pull(10)), 70)
	ten.disabled = tickets < 10
	for r in results:
		hub_stack.add_child(label("NEW!  %s   %s   %s" % [r["rank"], r["name"], r["position"]], 24, GOLD))
	hub_button("◂ BACK", func(): open_hub("home"))

func build_recruit_results(results: Array) -> void:
	clear_hub()
	if results.is_empty() and recruit_error != "":
		hub_stack.add_child(label(recruit_error + " - nothing was spent.", 22, GOLD))
	build_recruit_view(results)

# ---------------- Match ----------------
func new_match_id() -> String:
	return "m_%d_%d" % [int(Time.get_unix_time_from_system()), randi() % 1000000]

func start_match(snapshot: Dictionary) -> void:
	hub_panel.hide()
	menu.hide()
	reset(true)
	phase = PHASE_MATCH
	set_squad_visible(true)
	headline.text = "Match"
	progress.text = "GRAU ACADEMY   /   MATCH"
	instruction.text = "Dribble with the stick. PASS to a teammate, SHOOT at the goal, POWER for your position move." if touch_enabled else "WASD move, Q pass, Space shoot, E power."
	apply_team_colors()
	match_lineup_lock = []
	match_tactical_lock = []
	var saved_lineup: Variant = snapshot.get("home_lineup", [])
	if saved_lineup is Array and saved_lineup.size() == 3:
		var lock: Array = []
		for u in saved_lineup:
			lock.append(str(u) if u is String else "")
		var gk_i: Variant = snapshot.get("home_gk_index", 2)
		if typeof(gk_i) in [TYPE_INT, TYPE_FLOAT] and int(gk_i) in [0, 2] and lock.count("") < 3:
			match_lineup_lock = lock
			match_gk_lock = int(gk_i)
	apply_roster_to_squad()
	freeze_match_tactical_slots(snapshot.get("home_tactical_slots") if saved_lineup is Array and saved_lineup == match_lineup_lock else null)
	power_role = POWER_ROLES[controlled_slot_name()]
	power_cooldown = 0.0
	power_active = 0.0
	ball_curve = 0.0
	ball_wobble = 0.0
	if snapshot.is_empty():
		var pref: Variant = profile_data.get("conditions", {})
		if pref is Dictionary:
			apply_conditions(_valid_preset(pref.get("preset", "default")), _valid_surface(pref.get("surface", "auto")))
		else:
			apply_conditions("default", "auto")
		match_id = new_match_id()
		match_time_left = MATCH_SECONDS
		match_score = [0, 0]
		match_kickoff_team = 0
		place_kickoff(0)
	else:
		restore_match(snapshot)
	playing = true
	if touch_controls:
		touch_controls.power_visible = true
	autosave()

func place_kickoff(kicking_team: int) -> void:
	clear_ball_transitions()
	ball_air = false
	ball_vy = 0.0
	chip_pending = false
	kicker = null
	ball_velocity = Vector3.ZERO
	ball_curve = 0.0
	ball_wobble = 0.0
	for i in range(squad.size()):
		var p: Dictionary = squad[i]
		var node: Node3D = p["node"]
		node.position = p["home"]
		node.rotation.y = PI * .5 if int(p["team"]) == 0 else -PI * .5
		node.recovery_time = 0
		p["vel"] = Vector3.ZERO
		p["decide"] = 0.6 + randf() * .6
		node.reset_physics_interpolation()
	var taker := 0 if kicking_team == 0 else 3
	if kicking_team == 0 and bool(squad[0].get("gk", false)):
		# Controlled player is the keeper: an outfield teammate takes the kickoff.
		for j in [1, 2]:
			if not bool(squad[j].get("gk", false)):
				taker = j
				break
	var taker_node: Node3D = squad[taker]["node"]
	taker_node.position = Vector3(-0.9 if kicking_team == 0 else 0.9, 0, 0)
	match_owner = taker
	ball_owner = 0 if taker == 0 else 1
	ball.position = Vector3(0, BALL_RADIUS, 0)
	ball.reset_physics_interpolation()
	velocity = Vector3.ZERO
	match_state = "kickoff"
	match_state_timer = KICKOFF_SECONDS
	view_yaw = PI * .5
	camera_anchor = kenji.position

func attack_dir(team: int) -> float:
	return 1.0 if team == 0 else -1.0

func goal_target(team: int) -> Vector3:
	return Vector3(PITCH_HALF * attack_dir(team), 0, 0)

func flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)

func ball_ground() -> Vector3:
	return ball.position - Vector3.UP * BALL_RADIUS

func match_collect(index: int) -> void:
	clear_ball_transitions()
	ball_air = false
	ball_vy = 0.0
	if index != match_owner:
		gk_hold = 0.0
	release_guard_index = -1
	release_guard_time = 0.0
	match_owner = index
	ball_owner = 0 if index == 0 else 1
	ball_velocity = Vector3.ZERO
	ball_curve = 0.0
	ball_wobble = 0.0
	match_last_touch = int(squad[index]["team"])
	squad[index]["decide"] = 0.5 + randf() * .7
	if index == 0 and (flat(ball.position - kenji.position).length() > .85 or ball.position.y > BALL_RADIUS + .2):
		begin_controlled_receive()

func move_squad_member(i: int, direction: Vector3, speed: float, delta: float) -> void:
	var p: Dictionary = squad[i]
	var node: Node3D = p["node"]
	var vel: Vector3 = p["vel"]
	vel = vel.move_toward(direction.limit_length() * speed, BASE_AI_ACCEL * cond_player_grip * delta)
	p["vel"] = vel
	if kicker == node:
		node.motion(0, delta)
		return
	var origin := node.position
	node.position += vel * delta
	node.position.x = clampf(node.position.x, -PITCH_HALF - 1.0, PITCH_HALF + 1.0)
	node.position.z = clampf(node.position.z, -PITCH_SIDE + 1.0, PITCH_SIDE - 1.0)
	# Keep players from stacking on each other.
	for j in range(squad.size()):
		if j == i:
			continue
		var other: Node3D = squad[j]["node"]
		var gap := flat(node.position - other.position)
		if gap.length() < 0.9 and gap.length() > 0.001:
			node.position += gap.normalized() * (0.9 - gap.length()) * 0.5
	var travel := flat(node.position - origin)
	if travel.length() > .2 * delta:
		node.rotation.y = rotate_toward(node.rotation.y, atan2(travel.x, travel.z), delta * 12)
	elif match_owner != i:
		var to_ball := flat(ball.position - node.position)
		if to_ball.length() > .1:
			node.rotation.y = rotate_toward(node.rotation.y, atan2(to_ball.x, to_ball.z), delta * 4)
	node.motion(travel.length() / maxf(delta, .0001), delta)

func nearest_opponent_distance(i: int) -> float:
	var team := int(squad[i]["team"])
	var best := 999.0
	for j in range(squad.size()):
		if int(squad[j]["team"]) != team:
			best = minf(best, flat(squad[j]["node"].position - squad[i]["node"].position).length())
	return best

func best_teammate(i: int) -> int:
	var team := int(squad[i]["team"])
	var from: Vector3 = squad[i]["node"].position
	var best := -1
	var best_score := -999.0
	for j in range(squad.size()):
		if j == i or int(squad[j]["team"]) != team or bool(squad[j]["gk"]):
			continue
		var to: Vector3 = squad[j]["node"].position
		var forward := (to.x - from.x) * attack_dir(team)
		var score := forward * 0.6 + nearest_opponent_distance(j) * 1.2 - flat(to - from).length() * 0.15
		if score > best_score:
			best_score = score
			best = j
	return best

func match_kick(i: int, target: Vector3, speed: float, curve := 0.0, wobble := 0.0) -> void:
	if kicker != null:
		return
	if i == 0 and match_owner == 0:
		if receive_duration <= 0.0 and (flat(ball.position - kenji.position).length() > .85 or ball.position.y > BALL_RADIUS + .2):
			begin_controlled_receive()
		if receive_duration > 0.0:
			if receive_kick.is_empty():
				receive_kick = {"target": target, "speed": speed, "curve": curve, "wobble": wobble}
			return
	var node: Node3D = squad[i]["node"]
	# Put the ball at the kicker's feet so the boot-contact release is reachable.
	var dir := flat(target - node.position).normalized()
	if dir.length_squared() < .001:
		dir = Vector3(attack_dir(int(squad[i]["team"])), 0, 0)
	send_ball(node, node.position + dir * 10.0, speed)
	# Smoothly bring the ball to the kicking spot during the windup instead of teleporting it.
	if match_owner == i and kicker == node:
		kick_settle_from = ball.position
		kick_settle_to = node.position + dir * .44 + Vector3.UP * BALL_RADIUS
		kick_settle = true
	ball_curve = curve
	ball_wobble = wobble
	match_last_touch = int(squad[i]["team"])
	match_owner = -1
	ball_owner = -1

func ai_decide(i: int) -> void:
	var p: Dictionary = squad[i]
	var team := int(p["team"])
	var node: Node3D = p["node"]
	var goal := goal_target(team)
	var dist_goal := flat(goal - node.position).length()
	if bool(p["gk"]):
		var mate := best_teammate(i)
		if mate >= 0:
			match_kick(i, squad[mate]["node"].position, 17.0 * squad_power(i))
		return
	var pressure := nearest_opponent_distance(i)
	if dist_goal < 24.0 and randf() < 0.75:
		var aim_z := randf_range(-2.6, 2.6)
		match_kick(i, Vector3(goal.x + 2.0 * attack_dir(team), 0, aim_z), 24.0 * squad_power(i))
		return
	if pressure < 3.0:
		var mate := best_teammate(i)
		if mate >= 0 and randf() < 0.7:
			match_kick(i, squad[mate]["node"].position, 16.0)
			return
	p["decide"] = 0.5 + randf() * 0.5

func update_ai(delta: float) -> void:
	var ball_at := ball_ground()
	for i in range(1, squad.size()):
		var p: Dictionary = squad[i]
		var team := int(p["team"])
		var node: Node3D = p["node"]
		var dir := Vector3.ZERO
		var speed := (4.6 if team == 0 else 4.3) * squad_speed(i)
		if match_state != "play":
			dir = Vector3.ZERO
		elif match_owner == i:
			# Owner decision first, including a GK holding the ball.
			p["decide"] = float(p["decide"]) - delta
			if bool(p["gk"]):
				gk_hold += delta
				if (gk_hold >= GK_HOLD_LIMIT or float(p["decide"]) <= 0) and kicker == null:
					gk_distribute(i)
				dir = Vector3.ZERO
			else:
				var goal := goal_target(team)
				var ahead := flat(goal - node.position).normalized()
				var side := 0.0
				for j in range(squad.size()):
					if int(squad[j]["team"]) != team:
						var rel := flat(squad[j]["node"].position - node.position)
						if rel.length() < 3.0 and rel.dot(ahead) > 0:
							side = -signf(rel.cross(ahead).y) if absf(rel.cross(ahead).y) > 0.01 else 1.0
				dir = (ahead + ahead.cross(Vector3.UP) * side * 0.8).normalized()
				speed = 4.8 * squad_speed(i)
				if float(p["decide"]) <= 0 and kicker == null:
					ai_decide(i)
		elif bool(p["gk"]):
			var gx := -PITCH_HALF + 1.4 if team == 0 else PITCH_HALF - 1.4
			var gz := clampf(ball_at.z * 0.45, -GOAL_HALF + 0.4, GOAL_HALF - 0.4)
			var target := Vector3(gx, 0, gz)
			if match_owner < 0 and flat(ball_at - node.position).length() < 7.0:
				target = ball_at
			dir = flat(target - node.position)
			if dir.length() < 0.4:
				dir = Vector3.ZERO
			speed = 5.5 * squad_speed(i)
		else:
			var owner_team := int(squad[match_owner]["team"]) if match_owner >= 0 else -1
			var closest := closest_field_player(team)
			if owner_team == team:
				# Support: ahead of the ball, spread wide.
				var support: Vector3 = p["home"]
				support.x = clampf(ball_at.x + 10.0 * attack_dir(team), -PITCH_HALF + 4, PITCH_HALF - 4)
				support.z = float(p["home"].z) * 1.3 + ball_at.z * 0.25
				dir = flat(support - node.position)
				if dir.length() < 1.0:
					dir = Vector3.ZERO
			elif closest == i or match_owner < 0 and closest == i:
				dir = flat(ball_at - node.position)
			else:
				var mark: Vector3 = ball_at.lerp(Vector3(-PITCH_HALF * attack_dir(team), 0, 0), 0.35)
				mark.z = float(p["home"].z) + ball_at.z * 0.3
				dir = flat(mark - node.position)
				if dir.length() < 1.0:
					dir = Vector3.ZERO
			if match_owner < 0 and closest == i:
				dir = flat(ball_at - node.position)
		move_squad_member(i, dir, speed, delta)

func closest_field_player(team: int) -> int:
	var best := -1
	var best_d := 9999.0
	var ball_at := ball_ground()
	for j in range(squad.size()):
		if int(squad[j]["team"]) != team or bool(squad[j]["gk"]):
			continue
		var d := flat(squad[j]["node"].position - ball_at).length()
		if d < best_d:
			best_d = d
			best = j
	return best

func kenji_pass() -> void:
	if match_owner != 0 or kicker != null or match_state != "play" or not receive_kick.is_empty():
		return
	var mate := best_teammate(0)
	var target: Vector3
	if mate >= 0:
		var mate_vel: Vector3 = squad[mate]["vel"]
		target = squad[mate]["node"].position + mate_vel * 0.35
	else:
		target = kenji.position + Vector3(sin(kenji.rotation.y), 0, cos(kenji.rotation.y)) * 12.0
	var speed := (18.0 if power_active > 0 and power_role == "midfielder" else 16.0) * squad_power(0)
	match_kick(0, target, speed)
	message("VISION PASS!" if speed > 16.0 else "PASS!")

func kenji_shoot() -> void:
	if match_owner != 0 or kicker != null or match_state != "play" or not receive_kick.is_empty():
		return
	var powered := power_active > 0 and power_role == "striker"
	var aim_z := clampf(kenji.position.z * -0.25, -2.8, 2.8)
	var curve := 0.0
	var wobble := 0.0
	var speed := 26.0 * squad_power(0)
	var kind := shot_choice if shot_choice in available_shots() else "straight"
	var inward := 1.0 if kenji.position.z >= 0 else -1.0
	var label := "STRIKE!"
	match kind:
		"curve":
			curve = 4.2 * inward
			label = "CURVE SHOT!"
		"gyro":
			wobble = 5.0
			speed *= 1.06
			label = "GYRO SHOT!"
		"chip":
			speed *= 0.8
			chip_pending = true
			label = "CHIP!"
		"power":
			speed = 34.0 * squad_power(0)
			label = "POWER SHOT!"
	if powered:
		speed = maxf(speed, 32.0)
		curve += 3.2 * inward
		label = "POWER SHOT!"
	elif kind == "straight" and absf(kenji.position.z) > 9.0:
		curve = 2.2 * signf(kenji.position.z) # wide angle: natural curve into the far corner
	match_kick(0, Vector3(PITCH_HALF + 2.0, 0, aim_z), speed, curve, wobble)
	trail_color = {"curve": Color(1.0, 0.8, 0.3), "gyro": Color(0.6, 0.85, 1.0), "chip": Color(0.7, 1.0, 0.7), "power": Color(1.0, 0.45, 0.3)}.get(kind, Color(1.0, 0.95, 0.75))
	message(label)

func activate_power() -> void:
	if phase != PHASE_MATCH or match_state == "over" or power_cooldown > 0:
		return
	power_active = POWER_DURATION
	power_cooldown = POWER_COOLDOWN
	var slot := controlled_slot_name()
	message(POWER_NAMES[slot] + "!")
	if power_fx:
		power_fx.clear_charge()
		power_fx.play(power_role, kenji, 1.0)
	if power_role == "goalkeeper" and bool(squad[0].get("gk", false)):
		# GK POWER: dive to claim a loose ball in our box, otherwise hold position with longer reach.
		var bp := ball_ground()
		if match_owner < 0 and kicker == null and flat(bp - kenji.position).length() < 7.0 and bp.x < -PITCH_HALF + 18.0 and ball.position.y <= KEEPER_CONTROL_HEIGHT:
			match_collect(0)
			message("POWER SAVE!")
		else:
			message("KEEPER WALL!")

func update_power(delta: float) -> void:
	power_cooldown = maxf(0.0, power_cooldown - delta)
	if power_active > 0:
		power_active = maxf(0.0, power_active - delta)
		kenji.power_pose(power_role, 1.0 - power_active / POWER_DURATION, 1.0)
		if power_fx:
			power_fx.set_charge(power_role, kenji, power_active / POWER_DURATION)
		if power_active == 0 and power_fx:
			power_fx.clear_charge()
	if touch_controls:
		touch_controls.power_ready = 1.0 - power_cooldown / POWER_COOLDOWN if power_cooldown > 0 else 1.0

func match_physics(delta: float, stick: Vector2, sprint: bool, pass_pressed: bool, shoot_pressed: bool, power_pressed: bool) -> void:
	timer = maxf(0, timer - delta)
	if timer == 0:
		feedback.text = ""
	if match_state == "over":
		return
	if match_state == "kickoff" or match_state == "goal":
		match_state_timer -= delta
		kenji.motion(0, delta)
		update_ai(delta)
		if match_state_timer <= 0:
			if match_state == "goal":
				place_kickoff(match_kickoff_team)
			else:
				match_state = "play"
		update_scoreboard()
		return
	# Live play.
	match_time_left = maxf(0.0, match_time_left - delta)
	if power_pressed:
		activate_power()
	var movement := movement_direction(stick.x, -stick.y)
	var run_speed := (8.3 if sprint else 5.1) * (squad_speed(0) if not squad.is_empty() else 1.0)
	var acceleration := (BASE_PLAYER_TURN_ACCEL if movement.dot(velocity) <= 0.0 else BASE_PLAYER_ACCEL) * cond_player_grip
	velocity = velocity.move_toward(movement * run_speed, acceleration * delta)
	var kenji_free := kicker != kenji
	var origin := kenji.position
	if kenji_free:
		kenji.position += velocity * delta
	kenji.position.x = clampf(kenji.position.x, -PITCH_HALF - 1.0, PITCH_HALF + 1.0)
	kenji.position.z = clampf(kenji.position.z, -PITCH_SIDE + 1.0, PITCH_SIDE - 1.0)
	var travel := flat(kenji.position - origin)
	if first_person:
		kenji.rotation.y = view_yaw
	elif travel.length() > .2 * delta:
		kenji.rotation.y = rotate_toward(kenji.rotation.y, atan2(travel.x, travel.z), delta * 16)
	kenji.motion(travel.length() / maxf(delta, .0001), delta)
	follow_running_direction(movement, delta)
	squad[0]["vel"] = velocity
	update_ai(delta)
	if pass_pressed:
		kenji_pass()
	if shoot_pressed:
		kenji_shoot()
	update_power(delta)
	update_skill_timers(delta)
	update_match_ball(delta)
	update_trail(delta)
	update_technique_buttons()
	update_tackles(delta)
	if match_time_left <= 0 and match_state == "play" and kicker == null:
		end_match()
	update_targets()
	autosave_clock += delta
	if autosave_clock >= 5.0:
		autosave_clock = 0.0
		autosave()
	update_scoreboard()

func update_tackles(_delta: float) -> void:
	if match_owner < 0 or kicker != null or match_state != "play":
		return
	var owner_team := int(squad[match_owner]["team"])
	var owner_node: Node3D = squad[match_owner]["node"]
	for j in range(squad.size()):
		if int(squad[j]["team"]) == owner_team:
			continue
		var radius := 1.05
		var chance := 0.018
		if j == 0 and power_active > 0 and power_role == "defender":
			radius = 2.2
			chance = 0.08
		if bool(squad[match_owner]["gk"]):
			chance *= 0.3
		if flat(squad[j]["node"].position - owner_node.position).length() < radius and randf() < chance * 60.0 * _delta:
			match_collect(j)
			if j == 0:
				message("TACKLE!")
			return

func update_match_ball(delta: float) -> void:
	if update_controlled_receive(delta):
		return
	if kicker != null:
		var kicking: Node3D = kicker
		update_kick(delta)
		if kicker == null and ball_velocity.length() > 0.1:
			match_owner = -1
			ball_owner = -1
			release_guard_index = squad_index_of(kicking)
			release_guard_time = RELEASE_GRACE
		return
	if match_owner >= 0:
		var node: Node3D = squad[match_owner]["node"]
		if match_owner == 0:
			update_dribble(delta)
		else:
			var front := Vector3(sin(node.rotation.y), 0, cos(node.rotation.y))
			var target := node.position + front * .5 + Vector3.UP * BALL_RADIUS
			ball.position = ball.position.lerp(target, 1.0 - exp(-delta * 14.0))
		# 3) Goal / out-of-play checks apply to owned (dribbled) balls too.
		check_match_lines(true)
		return
	if absf(ball_curve) > 0.001:
		var lateral := ball_velocity.cross(Vector3.UP).normalized()
		ball_velocity += lateral * ball_curve * delta
	if ball_wobble > 0.001:
		ball_velocity += ball_velocity.cross(Vector3.UP).normalized() * sin(ball_age * 17.0) * ball_wobble * delta
	ball_age += delta
	roll_ball(delta)
	ball_velocity = ball_velocity.move_toward(Vector3.ZERO, delta * BASE_BALL_ROLL * cond_ball_drag)
	update_ball_air(delta)
	var p := ball_ground()
	if check_match_lines(false):
		return
	if release_guard_time > 0.0:
		release_guard_time = maxf(0.0, release_guard_time - delta)
		if release_guard_index >= 0 and flat(squad[release_guard_index]["node"].position - p).length() > RELEASE_CLEAR:
			release_guard_index = -1
			release_guard_time = 0.0
		elif release_guard_time == 0.0:
			release_guard_index = -1
	# Loose ball pickups. Closest player within reach wins. The kicker who just released
	# the ball is excluded until it clears him or the grace timer expires.
	var best := -1
	var best_d := CONTROL_RADIUS
	for j in range(squad.size()):
		if j == release_guard_index:
			continue
		var control_height := KEEPER_CONTROL_HEIGHT if bool(squad[j]["gk"]) else FOOT_CONTROL_HEIGHT
		if ball.position.y > control_height:
			continue # A flying chip cannot become ordinary foot possession.
		var d := flat(squad[j]["node"].position - p).length()
		if bool(squad[j]["gk"]) and d < 1.6 and absf(p.x) > PITCH_HALF - 16.5:
			d -= 0.4
		if j == 0 and bool(squad[j]["gk"]) and power_active > 0 and power_role == "goalkeeper":
			d -= 1.3   # GK POWER: bigger reach
		if d < best_d:
			best_d = d
			best = j
	if best >= 0:
		var was_shot := ball_velocity.length() > 14.0
		if bool(squad[best]["gk"]) and was_shot:
			message("SAVED!" if int(squad[best]["team"]) == 0 else "KEEPER SAVE")
		match_collect(best)

func restart_out_of_play(p: Vector3) -> void:
	ball_velocity = Vector3.ZERO
	ball_curve = 0.0
	var conceding := match_last_touch # team that touched last gives the restart to the other
	if absf(p.z) > PITCH_SIDE + 0.5 and absf(p.x) <= PITCH_HALF + 1.5:
		# Throw-in: nearest opponent of last touch takes it.
		var taker_team := 1 - conceding
		var spot := Vector3(clampf(p.x, -PITCH_HALF + 1, PITCH_HALF - 1), 0, signf(p.z) * (PITCH_SIDE - 0.6))
		give_restart(taker_team, spot)
		return
	var defending_team := 0 if p.x < 0 else 1 # team whose goal is at this end
	if conceding == defending_team:
		# Corner for the attackers.
		var spot := Vector3(signf(p.x) * (PITCH_HALF - 0.5), 0, signf(p.z) * (PITCH_SIDE - 0.5))
		give_restart(1 - defending_team, spot)
	else:
		# Goal kick.
		var spot := Vector3(signf(p.x) * (PITCH_HALF - 6.0), 0, 0)
		give_restart(defending_team, spot)

func give_restart(team: int, spot: Vector3) -> void:
	var taker := -1
	if team == 0 and not bool(squad[0]["gk"]):
		taker = 0
	else:
		taker = closest_field_player(team)
	if taker < 0:
		taker = 2 if team == 0 else 5
	var node: Node3D = squad[taker]["node"]
	var inward := -signf(spot.z) if absf(spot.z) > PITCH_SIDE - 1.0 else 0.0
	node.position = spot + Vector3(-signf(spot.x) * 0.6 if absf(spot.x) > PITCH_HALF - 1.0 else 0.0, 0, inward * 0.6)
	node.position.z = clampf(node.position.z, -PITCH_SIDE + 0.3, PITCH_SIDE - 0.3)
	node.reset_physics_interpolation()
	ball.position = spot + Vector3.UP * BALL_RADIUS
	ball.reset_physics_interpolation()
	match_collect(taker)
	if taker != 0:
		squad[taker]["decide"] = 0.4

func match_goal(team: int) -> void:
	match_score[team] += 1
	ball_velocity = Vector3.ZERO
	ball_curve = 0.0
	match_owner = -1
	ball_owner = -1
	message("GOAL!  %s" % (team_info(str(profile_data.get("team", "grau")))["name"] if team == 0 else "OPPONENT"))
	match_state = "goal"
	match_state_timer = 2.2
	match_kickoff_team = 1 - team

func end_match() -> void:
	match_state = "over"
	playing = false
	var won: bool = match_score[0] > match_score[1]
	var granted: int = profile.award_match(match_id, won)
	profile_data["match"] = null
	profile.save_profile()
	last_reward = granted
	if touch_controls:
		touch_controls.power_visible = false
		touch_controls.clear_touches()
	if power_fx:
		power_fx.clear_charge()
	open_hub("end")

var last_reward := 0

func build_end_view() -> void:
	var result := "YOU WIN!" if match_score[0] > match_score[1] else ("DRAW" if match_score[0] == match_score[1] else "GOOD FIGHT!")
	hub_stack.add_child(label("FULL TIME", 22, GOLD))
	hub_stack.add_child(label(result, 52, CREAM))
	hub_stack.add_child(label("%s  %d  -  %d  OPPONENT" % [team_info(str(profile_data.get("team", "grau")))["name"].to_upper(), match_score[0], match_score[1]], 26, CREAM))
	hub_stack.add_child(label("+%d TICKET%s      TOTAL %d" % [last_reward, "" if last_reward == 1 else "S", int(profile_data.get("tickets", 0))], 24, GOLD))
	hub_button("REPLAY  ▸", func(): start_match({}), 76)
	hub_button("RECRUIT", func(): open_hub("recruit"))
	hub_button("ACADEMY HOME", func(): leave_match())

func build_pause_view() -> void:
	hub_stack.add_child(label("MATCH PAUSED", 42, CREAM))
	hub_stack.add_child(label("%d - %d      %s" % [match_score[0], match_score[1], format_clock(match_time_left)], 26, GOLD))
	hub_button("RESUME  ▸", func(): hub_panel.hide(); playing = true, 72)
	hub_button("SAVE GAME", save_now)
	hub_button("QUIT TO ACADEMY (match saved)", func(): autosave(); leave_match())

func leave_match() -> void:
	restore_conditions()
	set_squad_visible(false)
	scoreboard.hide()
	if touch_controls:
		touch_controls.power_visible = false
	phase = 0
	reset(false)
	open_hub("home")

func format_clock(seconds: float) -> String:
	var s := int(ceil(seconds))
	return "%d:%02d" % [s / 60, s % 60]

func update_scoreboard() -> void:
	if scoreboard == null:
		return
	scoreboard.visible = phase == PHASE_MATCH and match_state != "over"
	var home: String = team_info(str(profile_data.get("team", "grau")))["name"].to_upper()
	scoreboard.text = "%s  %d  -  %d  OPP      %s" % [home, match_score[0], match_score[1], format_clock(match_time_left)]

func match_snapshot() -> Dictionary:
	var players: Array = []
	for p in squad:
		var node: Node3D = p["node"]
		players.append([snappedf(node.position.x, .01), snappedf(node.position.z, .01), snappedf(node.rotation.y, .01)])
	return {"id": match_id, "time_left": snappedf(match_time_left, .01), "score": [match_score[0], match_score[1]],
		"owner": match_owner, "state": match_state,
		"ball": [snappedf(ball.position.x, .01), snappedf(ball.position.z, .01)], "players": players,
		"kickoff_team": match_kickoff_team, "state_timer": snappedf(match_state_timer, .01),
		"power_cooldown": snappedf(power_cooldown, .01),
		"conditions": {"preset": cond_preset, "surface": cond_surface},
		"home_lineup": match_lineup_lock.duplicate(), "home_gk_index": match_gk_lock,
		"home_tactical_slots": match_tactical_lock.duplicate()}

func restore_match(s: Dictionary) -> void:
	var saved_cond: Variant = s.get("conditions", {})
	if saved_cond is Dictionary:
		apply_conditions(_valid_preset(saved_cond.get("preset", "default")), _valid_surface(saved_cond.get("surface", "auto")))
	else:
		apply_conditions("default", "auto")
	match_id = str(s.get("id", new_match_id()))
	match_time_left = clampf(float(s.get("time_left", MATCH_SECONDS)), 0.0, MATCH_SECONDS)
	var score: Variant = s.get("score", [0, 0])
	match_score = [int(score[0]), int(score[1])] if score is Array and score.size() == 2 else [0, 0]
	var state := str(s.get("state", "play"))
	var kick_team := int(s.get("kickoff_team", 0)) if typeof(s.get("kickoff_team", 0)) in [TYPE_INT, TYPE_FLOAT] else 0
	kick_team = clampi(kick_team, 0, 1)
	if state == "goal" or state == "kickoff":
		# Celebration / kickoff: restart from clean kickoff geometry taken by the conceding team.
		# Never restore a ball that is sitting beyond the goal line.
		place_kickoff(kick_team)
		match_kickoff_team = kick_team
		if state == "goal":
			match_state = "kickoff"
		power_cooldown = clampf(float(s.get("power_cooldown", 0.0)), 0.0, POWER_COOLDOWN)
		message("MATCH LOADED")
		return
	place_kickoff(0)
	var players: Variant = s.get("players", [])
	if players is Array and players.size() == squad.size():
		for i in range(squad.size()):
			var e: Variant = players[i]
			if e is Array and e.size() == 3:
				var node: Node3D = squad[i]["node"]
				node.position = Vector3(float(e[0]), 0, float(e[1]))
				node.rotation.y = float(e[2])
				node.reset_physics_interpolation()
	var b: Variant = s.get("ball", [0, 0])
	var ball_ok := false
	if b is Array and b.size() == 2:
		var bx := float(b[0])
		var bz := float(b[1])
		# Reject out-of-play ball positions (beyond goal line inside the mouth, or outside touchlines).
		ball_ok = absf(bx) < PITCH_HALF and absf(bz) <= PITCH_SIDE
		if ball_ok:
			ball.position = Vector3(bx, BALL_RADIUS, bz)
			ball.reset_physics_interpolation()
	var owner := int(s.get("owner", 0))
	if not ball_ok:
		place_kickoff(0)
	elif owner >= 0 and owner < squad.size():
		match_collect(owner)
	else:
		match_owner = -1
		ball_owner = -1
	power_cooldown = clampf(float(s.get("power_cooldown", 0.0)), 0.0, POWER_COOLDOWN)
	match_state = "play"
	message("MATCH LOADED")

func match_physics_entry(delta: float, restart: bool, switch_view: bool, thread: bool, shoot: bool) -> void:
	if not playing or match_state == "over":
		return
	if restart:
		open_hub("paused")
		return
	if switch_view:
		set_camera_view(not first_person)
	var x := int(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) - int(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT))
	var z := int(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)) - int(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN))
	var stick := Vector2(x, -z)
	var sprint := Input.is_physical_key_pressed(KEY_SHIFT)
	var power := key_pressed(KEY_E)
	if touch_controls:
		if not touch_controls.movement.is_zero_approx():
			stick = touch_controls.movement
		sprint = sprint or touch_controls.sprinting
		thread = thread or touch_controls.pass_requested
		shoot = shoot or touch_controls.shot_requested
		power = power or touch_controls.power_requested
		touch_controls.pass_requested = false
		touch_controls.shot_requested = false
		touch_controls.power_requested = false
	if key_pressed(KEY_C):
		cycle_shot_choice()
	if key_pressed(KEY_F):
		do_skill_move()
	match_physics(delta, stick, sprint, thread, shoot, power)

func open_pause() -> void:
	if phase == PHASE_FREE and playing:
		reset(false)
		open_hub("home")
		return
	if phase != PHASE_MATCH or match_state == "over":
		return
	autosave()
	if touch_controls:
		touch_controls.clear_touches()
	open_hub("paused")

func squad_index_of(node: Node3D) -> int:
	for i in range(squad.size()):
		if squad[i]["node"] == node:
			return i
	return -1

## Goal and out-of-play checks for every ball state. Returns true if play was stopped.
func check_match_lines(owned: bool) -> bool:
	if match_state != "play" and match_state != "kickoff":
		return false
	var p := ball_ground()
	var under_bar := ball.position.y <= GOAL_CROSSBAR + BALL_RADIUS
	if p.x >= PITCH_HALF and absf(p.z) < GOAL_HALF - .1 and under_bar:
		if owned:
			match_last_touch = int(squad[match_owner]["team"])
		match_goal(0)
		return true
	if p.x <= -PITCH_HALF and absf(p.z) < GOAL_HALF - .1 and under_bar:
		if owned:
			match_last_touch = int(squad[match_owner]["team"])
		match_goal(1)
		return true
	if absf(p.x) > PITCH_HALF + 1.5 or absf(p.z) > PITCH_SIDE + 0.5:
		if owned:
			match_last_touch = int(squad[match_owner]["team"])
		restart_out_of_play(p)
		return true
	return false

func gk_distribute(i: int) -> void:
	var team := int(squad[i]["team"])
	var mate := best_teammate(i)
	gk_hold = 0.0
	if mate >= 0:
		match_kick(i, squad[mate]["node"].position, 18.0)
	else:
		match_kick(i, Vector3(0, 0, 0) + Vector3(20.0 * attack_dir(team), 0, 8.0), 22.0)

func skip_to_hub() -> void:
	profile_data["tutorial_done"] = true
	autosave()
	reset(false)
	open_hub("home")

# =====================================================================
# CP2: roster / lineup drives on-field players, stats and techniques
# =====================================================================
const RANK_SPEED := {"D": 0.86, "D+": 0.88, "C-": 0.91, "C": 0.94, "C+": 0.97, "B-": 1.00, "B": 1.03, "B+": 1.06, "A-": 1.09, "A": 1.12, "A+": 1.15, "S-": 1.18, "S": 1.21, "S+": 1.25}
const RANK_POWER := {"D": 0.88, "D+": 0.90, "C-": 0.92, "C": 0.95, "C+": 0.97, "B-": 1.00, "B": 1.02, "B+": 1.05, "A-": 1.07, "A": 1.10, "A+": 1.12, "S-": 1.15, "S": 1.18, "S+": 1.22}

func rank_index(rank: String) -> int:
	return maxi(0, RANKS.find(rank))

func techniques_for(rank: String, position: String) -> Array:
	# Unlocked by rank tier; higher ranks know more moves.
	var r := rank_index(rank)
	var shots: Array = ["straight"]
	var dribbles: Array = []
	if r >= 2:
		shots.append("curve")
	if r >= 5:
		dribbles.append("step_over")
	if r >= 6:
		shots.append("chip")
	if r >= 8:
		dribbles.append("cut")
	if r >= 9:
		shots.append("power")
	if r >= 10:
		dribbles.append("elastico")
	if r >= 12:
		shots.append("gyro")
	if r >= 13:
		dribbles.append("roulette")
	return shots + dribbles

func roster_entry(uid: String) -> Dictionary:
	for r in profile_data.get("roster", []):
		if r is Dictionary and str(r.get("uid", "")) == uid:
			return r
	return {}

func lineup_uid(slot: String) -> String:
	var lineup: Dictionary = profile_data.get("lineup", {})
	var uid: Variant = lineup.get(slot, "")
	return uid if uid is String else ""

## Decide which roster player occupies each HOME squad slot for this match.
## Slots: [0] outfield A, [1] outfield B, [2] GK. Kenji takes his lineup slot (default outfield).
const HOME_GK_POS := Vector3(-50, 0, 0)
const HOME_OUT_A := Vector3(-4, 0, 0)
const HOME_OUT_B := Vector3(-14, 0, 7)

func starting_three() -> Dictionary:
	# Explicit starting 3 for 3v3: one goalkeeper (lineup GK) and two outfield starters
	# (lineup DEF then MID, then FWD for legacy lineups). Gaps are filled from the bench,
	# best rank first, preferring a GK-position recruit for the goal. Kenji is treated like
	# any other roster player: he starts only if the lineup puts him in one of the three slots
	# (or the bench fill needs him).
	var roster: Array = profile_data.get("roster", [])
	var valid := func(uid: String) -> bool:
		return uid != "" and not roster_entry(uid).is_empty()
	var used := {}
	var gk := ""
	var g := lineup_uid("GK")
	if valid.call(g):
		gk = g
		used[g] = true
	var outfield: Array = []
	# Legacy lineups (saved before the explicit starting 3) stored Kenji in FWD while DEF/MID were
	# also filled. Honour that as "Kenji starts" once: FWD goes first if it holds Kenji.
	var order := ["DEF", "MID", "FWD"]
	if lineup_uid("FWD") == "kenji":
		order = ["FWD", "DEF", "MID"]
	for slot in order:
		var uid := lineup_uid(slot)
		if valid.call(uid) and not used.has(uid) and outfield.size() < 2:
			outfield.append(uid)
			used[uid] = true
	var bench: Array = []
	for r in roster:
		if r is Dictionary and not used.has(str(r.get("uid", ""))):
			bench.append(r)
	bench.sort_custom(func(a, b): return rank_index(str(a.get("rank", "D"))) > rank_index(str(b.get("rank", "D"))))
	if gk == "":
		for r in bench:
			if str(r.get("position", "")) == "GK":
				gk = str(r["uid"])
				break
		if gk == "" and not bench.is_empty():
			gk = str(bench[0]["uid"])
		bench = bench.filter(func(r): return str(r.get("uid", "")) != gk)
	while outfield.size() < 2 and not bench.is_empty():
		outfield.append(str(bench.pop_front().get("uid", "")))
	while outfield.size() < 2:
		outfield.append("")
	return {"gk": gk, "out": outfield}

func home_slot_assignments() -> Array:
	# Returns [uid for squad index 0 (controlled body), 1, 2] plus role flags via squad_roles.
	var st := starting_three()
	var gk: String = st["gk"]
	var out: Array = st["out"]
	# The player controls Kenji when he is a starter; otherwise the first outfield starter.
	var controlled := ""
	if gk == "kenji" or "kenji" in out:
		controlled = "kenji"
	else:
		controlled = out[0] if out[0] != "" else gk
	var result: Array
	var gk_index: int
	if controlled == gk:
		# Controlled body is the keeper; both AI home bodies are outfielders.
		result = [gk, out[0], out[1]]
		gk_index = 0
	else:
		var mate: String = out[1] if out[0] == controlled else out[0]
		result = [controlled, mate, gk]
		gk_index = 2
	squad_roles = {"gk_index": gk_index}
	return result

var squad_roles := {"gk_index": 2}

func apply_home_roles() -> void:
	# Role flags + formation homes for the three home bodies, derived from the starting 3.
	var gk_index := int(squad_roles.get("gk_index", 2))
	var out_spots := [HOME_OUT_A, HOME_OUT_B]
	var k := 0
	for i in range(3):
		var p: Dictionary = squad[i]
		if i == gk_index:
			p["gk"] = true
			p["home"] = HOME_GK_POS
		else:
			p["gk"] = false
			p["home"] = out_spots[k]
			k += 1
	# Only the keeper bodies wear gloves: bodies 2 (home extra) and 0 (controlled) can be keepers.
	set_gloves(squad[2]["node"], gk_index == 2)
	set_gloves(squad[0]["node"], gk_index == 0)

func set_gloves(node: Node3D, on: bool) -> void:
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = mi.mesh
		if mesh == null:
			continue
		for si in range(mesh.get_surface_count()):
			var mat: Material = mi.get_active_material(si)
			if mat is ShaderMaterial and (mat as ShaderMaterial).shader != null and (mat as ShaderMaterial).shader.code.contains("coach_gloves"):
				(mat as ShaderMaterial).set_shader_parameter("coach_gloves", on)

func freeze_match_tactical_slots(saved: Variant) -> void:
	# Tactical roles belong to this match, just like body identity and keeper assignment.
	# Older saves lack this field: derive once from the available lineup, then freeze it.
	if saved is Array and saved.size() == 3:
		var valid := true
		for i in range(3):
			if not saved[i] is String or not POWER_ROLES.has(saved[i]):
				valid = false
			elif (saved[i] == "GK") != (i == match_gk_lock):
				valid = false
		if valid:
			match_tactical_lock = saved.duplicate()
			return
	match_tactical_lock = []
	for i in range(3):
		var tactical := "GK" if i == match_gk_lock else "FWD"
		if i != match_gk_lock:
			var uid: String = str(squad[i].get("uid", ""))
			for slot in ["DEF", "MID", "FWD"]:
				if uid != "" and lineup_uid(slot) == uid:
					tactical = slot
					break
		match_tactical_lock.append(tactical)

func controlled_slot_name() -> String:
	if match_tactical_lock.size() == 3:
		return str(match_tactical_lock[0])
	# Compatibility before a match has initialized its frozen tactical slots.
	var uid: String = str(squad[0].get("uid", "kenji")) if not squad.is_empty() else "kenji"
	if int(squad_roles.get("gk_index", 2)) == 0:
		return "GK"
	for slot in ["DEF", "MID", "FWD"]:
		if lineup_uid(slot) == uid:
			return slot
	return "FWD"

func describe_player(uid: String) -> Dictionary:
	var r := roster_entry(uid)
	if r.is_empty():
		return {"uid": "", "name": "Academy Kid", "rank": "D", "position": "MID"}
	return r

func apply_roster_to_squad() -> void:
	if squad.size() < 6:
		return
	var assignment: Array
	if match_lineup_lock.size() == 3:
		# Continuing a saved match: keep the identities/roles it was played with.
		assignment = match_lineup_lock.duplicate()
		squad_roles = {"gk_index": match_gk_lock}
	else:
		assignment = home_slot_assignments()
	apply_home_roles()
	if match_lineup_lock.size() != 3:
		match_lineup_lock = [str(assignment[0]), str(assignment[1]), str(assignment[2])]
		match_gk_lock = int(squad_roles.get("gk_index", 2))
	for slot_i in range(3):
		var info := describe_player(str(assignment[slot_i]))
		var p: Dictionary = squad[slot_i]
		p["uid"] = str(info.get("uid", ""))
		p["name"] = str(info.get("name", ""))
		p["rank"] = str(info.get("rank", "D"))
		p["techniques"] = techniques_for(str(info.get("rank", "D")), str(info.get("position", "MID")))
		p["speed_mult"] = float(RANK_SPEED.get(p["rank"], 1.0))
		p["power_mult"] = float(RANK_POWER.get(p["rank"], 1.0))
		var node: Node3D = p["node"]
		var tag := node.get_node_or_null("RosterTag") as Label3D
		if tag == null:
			tag = Label3D.new()
			tag.name = "RosterTag"
			tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			tag.font_size = 48
			tag.pixel_size = 0.006
			tag.outline_size = 12
			tag.position = Vector3(0, 2.25, 0)
			tag.modulate = GOLD
			node.add_child(tag)
		tag.text = "%s  %s" % [p["name"], p["rank"]]
		tag.visible = true
	for i in range(3, 6):
		var p: Dictionary = squad[i]
		p["uid"] = "opp_%d" % i
		p["name"] = "Opponent"
		p["rank"] = opponent_rank()
		p["techniques"] = techniques_for(p["rank"], "MID")
		p["speed_mult"] = float(RANK_SPEED.get(p["rank"], 1.0))
		p["power_mult"] = float(RANK_POWER.get(p["rank"], 1.0))

func opponent_rank() -> String:
	var wins := int(profile_data.get("matches_won", 0))
	return RANKS[clampi(3 + wins / 2, 0, RANKS.size() - 1)]

func squad_speed(i: int) -> float:
	return float(squad[i].get("speed_mult", 1.0))

func squad_power(i: int) -> float:
	return float(squad[i].get("power_mult", 1.0))

func update_tutorial_hud_visibility() -> void:
	var hub_open := hub_panel != null and hub_panel.visible
	var tutorial := phase in [0, 1, 2, 3, 4]
	var show_hud := tutorial and not hub_open
	if lesson_panel:
		lesson_panel.visible = show_hud
	if coach_panel:
		coach_panel.visible = show_hud
	if camera_panel_ui:
		# Keep the camera/objective panel in match and free play, hide it behind the hub.
		camera_panel_ui.visible = not hub_open
	if hub_open:
		marker.visible = false
		gate.visible = false

# =====================================================================
# CP2b: match conditions (weather / surface) via optional Codex module
# =====================================================================
const CONDITIONS_PRESETS := ["default", "sunny", "overcast", "rain"]
const CONDITIONS_SURFACES := ["auto", "dry", "wet"]
const BASE_BALL_ROLL := 2.6      # m/s^2 rolling resistance (loose ball in match)
const BASE_AI_ACCEL := 22.0      # m/s^2 squad-member acceleration
const BASE_PLAYER_TURN_ACCEL := 34.0
const BASE_PLAYER_ACCEL := 27.0
const WET_BALL_DRAG := 0.72
const WET_PLAYER_GRIP := 0.86
var conditions: Node3D
var conditions_field: Node3D
var cond_preset := "default"
var cond_surface := "auto"
# Effective coefficients are ALWAYS recomputed from the base constants above, never
# multiplied into an already-scaled value, so repeated switches/restores cannot compound.
var cond_ball_drag := 1.0
var cond_player_grip := 1.0

func build_conditions() -> void:
	if not ResourceLoader.exists("res://match_conditions.gd"):
		return
	var script: Variant = load("res://match_conditions.gd")
	if script == null:
		return
	conditions = script.new()
	add_child(conditions)

func conditions_available() -> bool:
	return conditions != null and is_instance_valid(conditions)

func _valid_preset(v: Variant) -> String:
	var s := str(v).to_lower() if v is String else "default"
	return s if s in CONDITIONS_PRESETS else "default"

func _valid_surface(v: Variant) -> String:
	var s := str(v).to_lower() if v is String else "auto"
	return s if s in CONDITIONS_SURFACES else "auto"

func apply_conditions(preset: String, surface: String) -> void:
	cond_preset = _valid_preset(preset)
	cond_surface = _valid_surface(surface)
	var coeff := {}
	if conditions_available() and conditions_field != null:
		var result: Variant = conditions.configure(conditions_field, cond_preset, cond_surface)
		if result is Dictionary:
			coeff = result
	# The surface is resolved here from the user's selection, never from the module's reply:
	# the module treats preset "default" as a full restore and reports dry, which would drop an
	# explicit WET pitch under clear weather.
	var resolved: String = cond_surface
	if resolved == "auto":
		resolved = "wet" if cond_preset == "rain" else "dry"
	cond_ball_drag = WET_BALL_DRAG if resolved == "wet" else 1.0
	cond_player_grip = WET_PLAYER_GRIP if resolved == "wet" else 1.0

func restore_conditions() -> void:
	if conditions_available():
		conditions.restore()
	cond_ball_drag = 1.0
	cond_player_grip = 1.0

func cycle_conditions(which: String) -> void:
	if which == "preset":
		cond_preset = CONDITIONS_PRESETS[(CONDITIONS_PRESETS.find(cond_preset) + 1) % CONDITIONS_PRESETS.size()]
	else:
		cond_surface = CONDITIONS_SURFACES[(CONDITIONS_SURFACES.find(cond_surface) + 1) % CONDITIONS_SURFACES.size()]
	profile_data["conditions"] = {"preset": cond_preset, "surface": cond_surface}
	autosave()
	open_hub("home")

func add_conditions_buttons() -> void:
	var pref: Variant = profile_data.get("conditions", {})
	if pref is Dictionary and phase != PHASE_MATCH:
		cond_preset = _valid_preset(pref.get("preset", cond_preset))
		cond_surface = _valid_surface(pref.get("surface", cond_surface))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	hub_stack.add_child(row)
	for entry in [["preset", cond_preset], ["surface", cond_surface]]:
		var b := Button.new()
		var prefix := "WEATHER: " if entry[0] == "preset" else "PITCH: "
		b.text = prefix + ("CLEAR" if entry[1] == "default" else str(entry[1]).to_upper()) + "  ▸"
		b.custom_minimum_size = Vector2(0, 54)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 20)
		b.pressed.connect(cycle_conditions.bind(entry[0]))
		row.add_child(b)

func conditions_label() -> String:
	var weather := "CLEAR" if cond_preset == "default" else cond_preset.to_upper()
	var surface: String = cond_surface
	if surface == "auto":
		surface = "wet" if cond_preset == "rain" else "dry"
	return "WEATHER: %s  /  PITCH: %s" % [weather, surface.to_upper()]

# Frozen starting-3 of the in-progress match: hub lineup edits apply to the NEXT match only.
var match_lineup_lock: Array = []
var match_gk_lock := 2
var match_tactical_lock: Array = []

# =====================================================================
# CP2b2: shot types, dribble techniques, per-player technique gating,
# GK/DEF power gameplay effects, pass/shot feel and ball trails.
# =====================================================================
const SHOT_TYPES := ["straight", "curve", "chip", "power", "gyro"]
const SHOT_LABELS := {"straight": "STRAIGHT", "curve": "CURVE", "chip": "CHIP", "power": "POWER", "gyro": "GYRO"}
const DRIBBLE_TECHNIQUES := ["step_over", "cut", "elastico", "roulette"]
const DRIBBLE_LABELS := {"step_over": "STEP OVER", "cut": "CUT", "elastico": "ELASTICO", "roulette": "ROULETTE"}
const GOAL_CROSSBAR := 2.44
const BALL_GRAVITY := 12.0
var shot_choice := "straight"   # player's selected shot type (must be in their technique list)
var ball_air := false          # chip shots: vertical motion
var ball_vy := 0.0
var chip_pending := false
var dribble_lock := 0.0         # seconds the ball stays glued during a skill move
var skill_cooldown := 0.0
var skill_index := 0
const FOOT_CONTROL_HEIGHT := BALL_RADIUS + .35
const KEEPER_CONTROL_HEIGHT := 2.3
var receive_duration := 0.0
var receive_elapsed := 0.0
var receive_from := Vector3.ZERO
var receive_kick: Dictionary = {}
var skill_motion: Dictionary = {}
var trail: MeshInstance3D
var trail_mesh: ImmediateMesh
var trail_points: Array = []   # [Vector3, age]
var trail_color := Color(1.0, 0.95, 0.75, 0.8)
var shot_select_button: Button
var skill_button: Button

func controlled_techniques() -> Array:
	if squad.is_empty():
		return ["straight"]
	var t: Variant = squad[0].get("techniques", ["straight"])
	return t if t is Array else ["straight"]

func available_shots() -> Array:
	var out: Array = []
	for s in SHOT_TYPES:
		if s in controlled_techniques():
			out.append(s)
	if out.is_empty():
		out.append("straight")
	return out

func available_dribbles() -> Array:
	var out: Array = []
	for d in DRIBBLE_TECHNIQUES:
		if d in controlled_techniques():
			out.append(d)
	return out

func cycle_shot_choice() -> void:
	var shots := available_shots()
	var i := shots.find(shot_choice)
	shot_choice = shots[(i + 1) % shots.size()]
	update_technique_buttons()
	message("SHOT: " + SHOT_LABELS[shot_choice])

func build_technique_buttons() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	shot_select_button = Button.new()
	shot_select_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	shot_select_button.offset_left = -300
	shot_select_button.offset_right = -20
	shot_select_button.offset_top = 224
	shot_select_button.offset_bottom = 288
	shot_select_button.clip_text = true
	shot_select_button.add_theme_font_size_override("font_size", 22)
	shot_select_button.pressed.connect(cycle_shot_choice)
	layer.add_child(shot_select_button)
	skill_button = Button.new()
	skill_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	skill_button.offset_left = -300
	skill_button.offset_right = -20
	skill_button.offset_top = 298
	skill_button.offset_bottom = 362
	skill_button.clip_text = true
	skill_button.add_theme_font_size_override("font_size", 22)
	skill_button.pressed.connect(do_skill_move)
	layer.add_child(skill_button)
	shot_select_button.hide()
	skill_button.hide()

func update_technique_buttons() -> void:
	if shot_select_button == null:
		return
	var in_match := phase == PHASE_MATCH and playing and match_state != "over" and not hub_panel.visible
	var shots := available_shots()
	if not shot_choice in shots:
		shot_choice = "straight"
	shot_select_button.visible = in_match and shots.size() > 1
	shot_select_button.text = "SHOT: " + SHOT_LABELS[shot_choice] + "  ▸"
	var dribbles := available_dribbles()
	skill_button.visible = in_match and not dribbles.is_empty()
	if not dribbles.is_empty():
		skill_button.text = "SKILL: " + DRIBBLE_LABELS[dribbles[skill_index % dribbles.size()]]

func next_skill_name() -> String:
	var dribbles := available_dribbles()
	if dribbles.is_empty():
		return ""
	return dribbles[skill_index % dribbles.size()]

func do_skill_move() -> void:
	# A skill is a timed, foot-driven ball motion rather than a position jump.
	if phase != PHASE_MATCH or match_state != "play" or match_owner != 0 or kicker != null:
		return
	if skill_cooldown > 0.0 or dribble_lock > 0.0 or receive_duration > 0.0:
		return
	var tech := next_skill_name()
	if tech == "":
		return
	var fwd := Vector3(sin(kenji.rotation.y), 0, cos(kenji.rotation.y))
	var stick := touch_controls.movement if touch_controls else Vector2.ZERO
	var duration: float = {"step_over": .32, "cut": .34, "elastico": .42, "roulette": .48}[tech]
	skill_motion = {"tech": tech, "elapsed": 0.0, "duration": duration,
		"forward": fwd, "right": fwd.cross(Vector3.UP), "side": -1.0 if stick.x < -.2 else 1.0,
		"yaw": kenji.rotation.y, "ball_offset": ball.position - kenji.position}
	dribble_lock = duration
	skill_cooldown = 1.2
	skill_index += 1
	message(DRIBBLE_LABELS[tech] + "!")
	update_technique_buttons()

func update_skill_timers(delta: float) -> void:
	skill_cooldown = maxf(0.0, skill_cooldown - delta)
	if skill_motion.is_empty():
		dribble_lock = 0.0
		return
	if match_owner != 0 or kicker != null or receive_duration > 0.0:
		skill_motion.clear()
		dribble_lock = 0.0
		return
	skill_motion["elapsed"] = float(skill_motion["elapsed"]) + delta
	var progress := clampf(float(skill_motion["elapsed"]) / float(skill_motion["duration"]), 0.0, 1.0)
	var fwd: Vector3 = skill_motion["forward"]
	var right: Vector3 = skill_motion["right"]
	var side: float = skill_motion["side"]
	var offset := fwd * .52
	var drive := fwd
	var speed := 8.6
	match str(skill_motion["tech"]):
		"cut":
			drive = (right * side).lerp(fwd, smoothstep(.6, 1.0, progress)).normalized()
			offset = fwd * .28 + right * side * sin(progress * PI) * .43
			speed = 7.2
		"elastico":
			var sweep := sin(progress * TAU) * .38 * side
			offset = fwd * .45 + right * sweep
			drive = (fwd - right * sweep * 1.5).normalized()
			speed = 6.5
		"roulette":
			var turn := PI * smoothstep(0.0, 1.0, progress)
			drive = fwd.rotated(Vector3.UP, turn)
			offset = drive * .44
			kenji.rotation.y = float(skill_motion["yaw"]) + turn
			speed = 6.8
		_:
			# A short outside-foot touch while accelerating through the step-over.
			offset = fwd * (.44 + .16 * sin(progress * PI)) + right * side * .13 * sin(progress * TAU)
	var initial: Vector3 = skill_motion["ball_offset"]
	var desired := kenji.position + initial.lerp(offset + Vector3.UP * BALL_RADIUS, smoothstep(0.0, .2, progress))
	desired.y = BALL_RADIUS
	var next_ball := ball.position.move_toward(desired, (velocity.length() + 3.0) * delta)
	var push := flat(next_ball - ball.position).normalized()
	if push.is_zero_approx():
		push = drive
	var contact := next_ball - push * BALL_RADIUS
	var foot := 0 if kenji.to_local(contact).x < 0.0 else 1
	kenji.reach_ball(contact, push, foot, 1.0)
	if kenji.boot_tip(foot).distance_to(contact) <= .04:
		var travel := next_ball - ball.position
		ball.position = next_ball
		ball.rotation.x += travel.z / BALL_RADIUS
		ball.rotation.z -= travel.x / BALL_RADIUS
		ball_velocity = travel / maxf(delta, .0001)
		velocity = drive * speed * squad_speed(0) * smoothstep(0.0, .15, progress) * (1.0 - .5 * smoothstep(.7, 1.0, progress))
	else:
		# Keep the body near the ball if a planted foot cannot reach this sample.
		velocity = velocity.move_toward(Vector3.ZERO, 35.0 * delta)
	# Keep normal dribbling from moving the ball a second time on the final skill frame.
	dribble_lock = maxf(delta, float(skill_motion["duration"]) - float(skill_motion["elapsed"]))
	if progress >= 1.0:
		skill_motion.clear()

func clear_ball_transitions() -> void:
	receive_duration = 0.0
	receive_elapsed = 0.0
	receive_kick.clear()
	skill_motion.clear()
	dribble_lock = 0.0
	chip_pending = false
	kick_settle = false

func begin_controlled_receive() -> void:
	receive_from = ball.position
	receive_elapsed = 0.0
	receive_duration = clampf(ball.position.distance_to(kenji.position) / 10.0, .18, .65)
	ball_velocity = Vector3.ZERO

func update_controlled_receive(delta: float) -> bool:
	if receive_duration <= 0.0:
		return false
	if match_owner != 0 or match_state != "play":
		receive_duration = 0.0
		receive_kick.clear()
		return false
	receive_elapsed += delta
	var progress := clampf(receive_elapsed / receive_duration, 0.0, 1.0)
	var fwd := Vector3(sin(kenji.rotation.y), 0, cos(kenji.rotation.y))
	var target := kenji.position + fwd * .44 + Vector3.UP * BALL_RADIUS
	ball.position = receive_from.lerp(target, smoothstep(0.0, 1.0, progress))
	ball_velocity = Vector3.ZERO
	if progress >= 1.0:
		receive_duration = 0.0
		if not receive_kick.is_empty():
			var request := receive_kick.duplicate()
			receive_kick.clear()
			match_kick(0, request["target"], request["speed"], request["curve"], request["wobble"])
	return true

# ---- ball height (chip) ----
func update_ball_air(delta: float) -> void:
	if not ball_air:
		if ball.position.y != BALL_RADIUS:
			ball.position.y = BALL_RADIUS
		return
	ball_vy -= BALL_GRAVITY * delta
	ball.position.y += ball_vy * delta
	if ball.position.y <= BALL_RADIUS:
		ball.position.y = BALL_RADIUS
		if ball_vy < -2.0:
			ball_vy = -ball_vy * 0.45   # small bounce
		else:
			ball_air = false
			ball_vy = 0.0

func launch_chip(vy: float) -> void:
	ball_air = true
	ball_vy = vy

# ---- trails ----
func build_trail() -> void:
	trail_mesh = ImmediateMesh.new()
	trail = MeshInstance3D.new()
	trail.mesh = trail_mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	trail.material_override = mat
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trail)

func update_trail(delta: float) -> void:
	if trail == null:
		return
	for e in trail_points:
		e[1] += delta
	trail_points = trail_points.filter(func(e): return e[1] < 0.45)
	var fast := ball_owner < 0 and kicker == null and ball_velocity.length() > 9.0 and phase == PHASE_MATCH
	if fast:
		trail_points.append([ball.position, 0.0])
	trail_mesh.clear_surfaces()
	if trail_points.size() < 2:
		return
	trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for e in trail_points:
		var fade: float = 1.0 - float(e[1]) / 0.45
		var p: Vector3 = e[0]
		var c := Color(trail_color.r, trail_color.g, trail_color.b, 0.55 * fade)
		trail_mesh.surface_set_color(c)
		trail_mesh.surface_add_vertex(p + Vector3.UP * 0.09 * fade)
		trail_mesh.surface_set_color(c)
		trail_mesh.surface_add_vertex(p - Vector3.UP * 0.09 * fade)
	trail_mesh.surface_end()
