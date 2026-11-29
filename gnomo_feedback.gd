extends Control

const Textures = preload("res://textures.gd")
const ROUTE := "https://minas-world-rust.vercel.app/api/feedback"
const GAME_LABEL := "[Grau Academy] "
const CATEGORIES := ["idea","bug","favorite","idea"]
const PROMPTS := [
	"What would you add to Grau Academy?",
	"What did you expect to happen? What happened instead?",
	"Which part would you play again?",
	"Ask me about the tutorial, camera, controls, or ball."]
const GOLD := Color("#ffc960")
const CREAM := Color("#fff1d7")

var inbox_url := ROUTE
var touch_layout := false
var panel: PanelContainer
var launcher: Button
var options: OptionButton
var prompt: Label
var note: TextEdit
var family_code: LineEdit
var send_button: Button
var forward: Button
var status: Label
var request: HTTPRequest
var prior_mouse_mode := Input.MOUSE_MODE_VISIBLE
var note_id := ""
var note_signature := ""

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var portrait := Textures.load_asset("Gnomo.png")
	launcher = Button.new()
	launcher.text = "Gnomo" if touch_layout else "Gnomo  ·  F8"
	launcher.icon = portrait
	launcher.add_theme_constant_override("icon_max_width",31)
	launcher.tooltip_text = "Chat with Gnomo"
	launcher.add_theme_stylebox_override("normal",box_style(Color("#22192fe9")))
	add_child(launcher)
	launcher.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	launcher.offset_left = -162
	launcher.offset_right = -24
	launcher.offset_top = -160
	launcher.offset_bottom = -117
	if touch_layout:
		launcher.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		launcher.offset_left = -162
		launcher.offset_right = -24
		launcher.offset_top = 112
		launcher.offset_bottom = 178
	launcher.pressed.connect(toggle)
	panel = PanelContainer.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	panel.offset_left = -434
	panel.offset_right = -26
	panel.offset_top = -244
	panel.offset_bottom = 238
	panel.add_theme_stylebox_override("panel",box_style(Color("#201a31fa")))
	panel.hide()
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 372
	column.add_theme_constant_override("separation",10)
	panel.add_child(column)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation",10)
	column.add_child(title_row)
	if portrait:
		var avatar := TextureRect.new()
		avatar.texture = portrait
		avatar.custom_minimum_size = Vector2(44,44)
		avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		title_row.add_child(avatar)
	var title := create_label("Chat with Gnomo",22,GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title)
	var close := Button.new()
	close.text = "Close"
	title_row.add_child(close)
	close.pressed.connect(toggle)
	if OS.has_feature("web"):
		add_web_tips(column)
		return
	options = OptionButton.new()
	for topic in ["Share an idea","Report a problem","A favorite moment","Ask about the game"]:
		options.add_item(topic)
	column.add_child(options)
	options.item_selected.connect(show_topic)
	prompt = create_label("",17,CREAM)
	column.add_child(prompt)
	note = TextEdit.new()
	note.custom_minimum_size.y = 93
	note.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	note.placeholder_text = "Keep it about the game."
	note.text_changed.connect(limit_note)
	column.add_child(note)
	family_code = LineEdit.new()
	family_code.placeholder_text = "Family code from your grown-up"
	family_code.secret = true
	family_code.max_length = 180
	column.add_child(family_code)
	send_button = Button.new()
	send_button.pressed.connect(submit)
	column.add_child(send_button)
	forward = Button.new()
	forward.text = "Send question to the game team"
	forward.pressed.connect(forward_question)
	forward.hide()
	column.add_child(forward)
	status = create_label("",15,GOLD)
	status.custom_minimum_size.y = 51
	column.add_child(status)
	request = HTTPRequest.new()
	request.timeout = 12.0
	request.max_redirects = 0
	add_child(request)
	request.request_completed.connect(on_response)
	show_topic(0)

func add_web_tips(column: VBoxContainer) -> void:
	var feedback_button := Button.new()
	feedback_button.text = "Send feedback"
	feedback_button.custom_minimum_size.y = 64
	feedback_button.pressed.connect(open_web_feedback)
	column.add_child(feedback_button)
	status = create_label("Pick a question about training.",22,CREAM)
	status.custom_minimum_size.y = 100
	for topic in ["How do I sprint?", "How do I pass?", "How do I shoot?", "What are the drills?"]:
		var tip := Button.new()
		tip.text = topic
		tip.custom_minimum_size.y = 59
		tip.pressed.connect(func(): status.text = answer(topic))
		column.add_child(tip)
	column.add_child(status)

func open_web_feedback() -> void:
	JavaScriptBridge.get_interface("window").openGnomoFeedback()

func box_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = GOLD
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 13
	style.content_margin_right = 13
	style.content_margin_top = 9
	style.content_margin_bottom = 9
	return style

func create_label(words: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = words
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",tint)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func is_open() -> bool:
	return panel.visible

func toggle() -> void:
	if is_open():
		panel.hide()
		launcher.show()
		if note:
			note.release_focus()
			family_code.release_focus()
		Input.mouse_mode = prior_mouse_mode
	else:
		prior_mouse_mode = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		launcher.hide()
		panel.show()
		if note and not touch_layout:
			note.grab_focus()

func show_topic(index: int) -> void:
	var question := index == 3
	prompt.text = PROMPTS[index]
	family_code.visible = not question
	send_button.text = "Ask Gnomo" if question else "Send to the game team"
	status.text = ""
	forward.hide()

func limit_note() -> void:
	var limit: int = 600-GAME_LABEL.length()
	if note.text.length() > limit:
		note.text = note.text.left(limit)
		note.set_caret_line(maxi(0,note.get_line_count()-1))
		note.set_caret_column(note.get_line(note.get_caret_line()).length())

func forward_question() -> void:
	options.select(0)
	show_topic(0)
	prompt.text = "I’ll pass your question to the game team when you send it."

func answer(question: String) -> String:
	var q := question.to_lower()
	if "fullscreen" in q or "full screen" in q or "window" in q:
		return "Press F11 to switch between full-screen and windowed."
	if "camera" in q or "view" in q or "mouse" in q:
		return "Press V to switch views. The third-person camera turns with Kenji. Press Esc to free the mouse."
	if "sprint" in q or "walk" in q or "run" in q or "move" in q:
		if touch_layout:
			return "Drag the stick to move. Hold Sprint with your other thumb to run faster."
		return "Use WASD or the arrow keys. Hold Ctrl to walk or Shift to sprint."
	if "kick" in q or "shoot" in q or "goal" in q:
		if touch_layout:
			return "After Coach Chris returns the pass in Finish, tap Shoot."
		return "After Coach Chris returns the pass in Finish, press Space to shoot toward the goal downfield."
	if "pass" in q:
		if touch_layout:
			return "Once you receive the ball, tap Pass during Thread Pass to send it back."
		return "Once you receive the ball, press Q during Thread Pass to send it back through the gate."
	if "gate" in q or "tutorial" in q or "receive" in q or "touch" in q or "dribble" in q or "drills" in q:
		return "Run through the three gold gates, wait in the receive circle, pass back to Coach Chris, then shoot."
	if "restart" in q or "reset" in q:
		return "Press R to restart the tutorial."
	return ""

func new_id() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	bytes[6] = (bytes[6] & 15) | 64
	bytes[8] = (bytes[8] & 63) | 128
	var hex := bytes.hex_encode()
	return "%s-%s-%s-%s-%s" % [hex.substr(0,8),hex.substr(8,4),hex.substr(12,4),hex.substr(16,4),hex.substr(20,12)]

func submit() -> void:
	var message := note.text.strip_edges()
	if message.is_empty():
		status.text = "Write a short note or question first."
		return
	if options.selected == 3:
		var response := answer(message)
		forward.visible = response.is_empty()
		status.text = "I don’t have an answer for that yet. You can send it as a note." if response.is_empty() else response
		return
	var code := family_code.text.strip_edges()
	if code.is_empty():
		status.text = "Enter your family code to send this note."
		return
	var category: String = CATEGORIES[options.selected]
	var tagged := GAME_LABEL+message
	var signature := category+"\n"+tagged
	if signature != note_signature:
		note_id = new_id()
		note_signature = signature
	var payload := JSON.stringify({"id":note_id,"category":category,"message":tagged})
	var headers := PackedStringArray(["Content-Type: application/json","Authorization: Bearer "+code])
	if request.request(inbox_url,headers,HTTPClient.METHOD_POST,payload) != OK:
		status.text = "Couldn’t connect. Your note is still here."
		return
	set_sending(true)
	status.text = "Sending your note…"

func set_sending(sending: bool) -> void:
	send_button.disabled = sending
	options.disabled = sending
	note.editable = not sending
	family_code.editable = not sending

func on_response(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	set_sending(false)
	if result == HTTPRequest.RESULT_SUCCESS and code == 201:
		note.clear()
		note_id = ""
		note_signature = ""
		status.text = "Thanks! Your Grau Academy note is in the private inbox."
	elif code == 401:
		status.text = "That family code didn’t work. Your note is still here."
	else:
		status.text = "Couldn’t deliver the note. Your note is still here. Try again."
