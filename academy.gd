extends Node3D

const Arena = preload("res://arena.gd")
const Character = preload("res://character.gd")
const Textures = preload("res://textures.gd")
const GnomoFeedback = preload("res://gnomo_feedback.gd")
const TouchControls = preload("res://touch_controls.gd")
const GOLD := Color("#ffc960")
const CREAM := Color("#fff1d7")
const INK := Color("#18172b")
const BALL_RADIUS := .145
const KICK_WINDUP := .18
const START := Vector3(23,0,2)
const RECEIVE := Vector3(32,0,4)
const COACH_HOME := Vector3(30,0,-5)
const GATES := [Vector3(26,0,3),Vector3(28,0,6),Vector3(30,0,4)]
const LESSONS := ["Footwork","First touch","Thread Pass","Finish","Session complete"]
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


func _ready() -> void:
	touch_enabled = DisplayServer.is_touchscreen_available()
	if OS.has_feature("web"):
		touch_enabled = bool(JavaScriptBridge.eval("navigator.maxTouchPoints > 0 || matchMedia('(any-pointer: coarse)').matches"))
	var field := Arena.new()
	add_child(field)
	field.build(touch_enabled)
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
	var start_training := "--start-training" in arguments
	if start_training:
		get_window().mode = Window.MODE_EXCLUSIVE_FULLSCREEN
	reset(start_training)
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
	var lesson := PanelContainer.new()
	ui.add_child(lesson)
	var camera_panel := PanelContainer.new()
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
	var dialog := PanelContainer.new()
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
	menu.offset_top = -153
	menu.offset_bottom = 120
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
	gnomo = GnomoFeedback.new()
	gnomo.touch_layout = touch_enabled
	ui.add_child(gnomo)

func reset(play: bool) -> void:
	playing = play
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

func next_lesson(number: int) -> void:
	phase = number
	headline.text = LESSONS[phase]
	progress.text = "GRAU ACADEMY   /   %02d–04" % mini(phase+1,4)
	instruction.text = TOUCH_INSTRUCTIONS[phase] if touch_enabled else INSTRUCTIONS[phase]
	if phase == 4:
		playing = false
		set_mouse_capture(false)
		set_camera_view(first_person)
		menu_title.text = "SESSION COMPLETE"
		menu_button.text = "TRAIN AGAIN"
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
	if restart:
		reset(true)
	if not playing:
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
	var acceleration := 34.0 if movement.dot(velocity) <= 0.0 else 27.0
	velocity = velocity.move_toward(movement*run_speed,acceleration*delta)
	move_actor(kenji,velocity if kicker != kenji else Vector3.ZERO,delta)
	follow_running_direction(movement,delta)
	coach.motion(0,delta)
	timer = maxf(0,timer-delta)
	if timer == 0:
		feedback.text = ""
	if phase == 0 and kenji.position.distance_to(GATES[gate_index]) < 1.27:
		gate_index += 1
		message("GATE %d / 3" % gate_index)
		if gate_index >= GATES.size():
			next_lesson(1)
	if phase == 1 and not receive_sent and kenji.position.distance_to(RECEIVE) < 1.35:
		send_ball(coach,RECEIVE,13.0)
		receive_sent = true
	if phase == 2 and thread and ball_owner == 0 and kicker == null:
		send_ball(kenji,coach.position,19)
		thread_sent = true
		message("THREAD PASS!")
	if phase == 3 and pass_delay >= 0:
		pass_delay -= delta
		if pass_delay <= 0:
			send_ball(coach,kenji.position,14)
			pass_delay = -1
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
			return
		# Let the plant step close the remaining gap before the strike.
		kick_step += kicker.position.direction_to(Vector3(kick_contact.x,kicker.position.y,kick_contact.z))*.04
		return
	kicker.finish_kick(kick_contact,kick_direction,kick_foot,kick_power >= 24)
	ball_owner = -1
	ball_velocity = kick_direction*kick_power
	kicker = null

func collect(index: int) -> void:
	ball_owner = index
	ball_velocity = Vector3.ZERO
	touch_clock = 0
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
	elif absf(p.x) > Arena.HALF+2.1 or absf(p.z) > 16 or ball_velocity.length() < .8:
		if phase == 1:
			receive_sent = false
			ball_owner = 1
			message("BACK TO THE CIRCLE")
		elif phase == 2:
			thread_sent = false
			collect(0)
		elif phase == 3:
			shot_sent = false
			collect(0)

func update_dribble(delta: float) -> void:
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
	marker.visible = phase in [0,1]
	gate.visible = phase in [0,2]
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
