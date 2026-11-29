extends Node3D

const HALF := 52.5
const WIDTH := 34.0
const GOAL := 3.66
const LINE := Color("#f0eddf")
const GOLD := Color("#ffbe48")

static func material(tint: Color, unlit := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 1
	if unlit:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat

static func cube(parent: Node3D, p: Vector3, size: Vector3, tint: Color, unlit := false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material(tint,unlit)
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	parent.add_child(piece)
	piece.position = p
	return piece

func ground_line(a: Vector3,b: Vector3,wide := .115) -> void:
	var piece := cube(self,(a+b)*.5,Vector3(a.distance_to(b),.018,wide),LINE)
	piece.rotation.y = -atan2(b.z-a.z,b.x-a.x)
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func rectangle(x1: float,x2: float,z1: float,z2: float) -> void:
	var p := Vector3(x1,.013,z1)
	var q := Vector3(x2,.013,z1)
	var r := Vector3(x2,.013,z2)
	var s := Vector3(x1,.013,z2)
	ground_line(p,q)
	ground_line(q,r)
	ground_line(r,s)
	ground_line(s,p)

func arc(center: Vector3, radius: float, from: float, to: float) -> void:
	for i in range(48):
		var a := lerpf(from,to,i/48.0)
		var b := lerpf(from,to,(i+1)/48.0)
		ground_line(center + Vector3(cos(a),0,sin(a))*radius,center + Vector3(cos(b),0,sin(b))*radius)

func build() -> void:
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("#526181")
	var sky_map := load_surface("Dusk-Sky.hdr")
	if sky_map:
		var panorama := PanoramaSkyMaterial.new()
		panorama.panorama = sky_map
		var sky := Sky.new()
		sky.sky_material = panorama
		world.environment.sky = sky
		world.environment.sky_rotation = Vector3(0,-.65,0)
		world.environment.background_mode = Environment.BG_SKY
		world.environment.background_energy_multiplier = .72
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("#d3ddff")
	world.environment.ambient_light_energy = .48
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-31,-62,0)
	sun.light_color = Color("#ffe6cd")
	sun.light_energy = .84
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 100
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-35,117,0)
	fill.light_color = Color("#a2baff")
	fill.light_energy = .27
	add_child(fill)
	cube(self,Vector3(0,-.27,0),Vector3(137,.48,96),Color("#373658"))
	build_runoff()
	build_pitch_surface()
	build_end_terraces()
	rectangle(-HALF,HALF,-WIDTH,WIDTH)
	ground_line(Vector3(0,.013,-WIDTH),Vector3(0,.013,WIDTH))
	arc(Vector3(0,.013,0),9.15,0,TAU)
	cube(self,Vector3(0,.022,0),Vector3(.22,.019,.22),LINE)
	for side in [-1.0,1.0]:
		var x: float = side*HALF
		rectangle(minf(x,x-side*16.5),maxf(x,x-side*16.5),-20.16,20.16)
		rectangle(minf(x,x-side*5.5),maxf(x,x-side*5.5),-9.16,9.16)
		var spot := Vector3(x-side*11,.022,0)
		cube(self,spot,Vector3(.22,.019,.22),LINE)
		arc(spot,9.15,PI-.925,PI+.925) if side>0 else arc(spot,9.15,-.925,.925)
		make_goal(x,side)
	for row in range(8):
		var z := 39.9 + row*1.05
		var height := .42 + row*.66
		for side in [-1.0,1.0]:
			cube(self,Vector3(0,height*.5,side*z),Vector3(125,height,1.06),Color("#3a3759") if row%2 else Color("#514465"))
	build_seats()
	for i in range(20):
		var x := -57.0+i*6.0
		var color := Color("#221f40") if i%2 else Color("#4c305d")
		for side in [-1.0,1.0]:
			cube(self,Vector3(x,.67,side*37.0),Vector3(5.91,1.12,.22),color)
			cube(self,Vector3(x,1.24,side*37.0),Vector3(5.91,.056,.24),GOLD,true)
	for x in [-56.0,56.0]:
		for z in [-40.0,40.0]:
			cube(self,Vector3(x,7,z),Vector3(.42,14,.42),Color("#656587"))
			cube(self,Vector3(x,13.7,z),Vector3(5.1,1.65,.48),Color("#26233d"))
			for lamp in range(7):
				cube(self,Vector3(x+(lamp-3)*.69,13.7,z+.26),Vector3(.52,.91,.08),Color("#fff2c7"),true)
	var sign := Label3D.new()
	add_child(sign)
	sign.text = "G R A U   A C A D E M Y"
	sign.position = Vector3(28,5,-40)
	sign.font_size = 118
	sign.pixel_size = .021
	sign.modulate = Color("#fff0c8")
	sign.outline_size = 7

func load_surface(filename: String) -> ImageTexture:
	var image := Image.load_from_file(ProjectSettings.globalize_path("res://assets/"+filename))
	if image == null or image.is_empty():
		return null
	if not image.has_mipmaps():
		image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

func build_pitch_surface() -> void:
	var turf := ShaderMaterial.new()
	turf.shader = preload("res://turf.gdshader")
	turf.set_shader_parameter("turf_color",load_surface("Turf-Albedo.jpg"))
	turf.set_shader_parameter("turf_normal",load_surface("Turf-Normal.jpg"))
	turf.set_shader_parameter("turf_roughness",load_surface("Turf-Roughness.jpg"))
	var plane := PlaneMesh.new()
	plane.size = Vector2(2*HALF,2*WIDTH)
	plane.material = turf
	var pitch := MeshInstance3D.new()
	pitch.mesh = plane
	pitch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pitch)

func build_end_terraces() -> void:
	var concrete := material(Color("#8a8999"))
	concrete.albedo_texture = load_surface("Stadium-Concrete.jpg")
	concrete.normal_enabled = true
	concrete.normal_texture = load_surface("Stadium-Concrete-Normal.jpg")
	concrete.normal_scale = .65
	concrete.uv1_triplanar = true
	concrete.uv1_world_triplanar = true
	concrete.uv1_scale = Vector3.ONE*.45
	for side in [-1.0,1.0]:
		for row in range(5):
			var h := .55+row*.47
			var step_mesh := cube(self,Vector3(side*(57.8+row*1.15),h*.5,0),Vector3(1.16,h,68),Color.WHITE)
			step_mesh.material_override = concrete
			cube(self,Vector3(side*(57.8+row*1.15),h+.08,0),Vector3(.44,.12,68),Color("#383d51"))
		cube(self,Vector3(side*56.8,.69,0),Vector3(.20,.06,68),Color("#dbb478"),true)

func build_seats() -> void:
	var palette := [Color("#776694"),Color("#916789"),Color("#665f93"),Color("#a87c8d")]
	var placements := [[],[],[],[]]
	for row in range(8):
		var z := 39.9 + row*1.05
		var y := .58 + row*.66
		for i in range(38):
			if i%8 == 0:
				continue
			var seats: Array = placements[(i*7+row*11)%palette.size()]
			seats.append(Vector3(-61+i*3.25,y,z))
			seats.append(Vector3(-61+i*3.25,y,-z))
	for index in range(palette.size()):
		var seat := BoxMesh.new()
		seat.size = Vector3(2.91,.27,.58)
		seat.material = material(palette[index])
		var batch := MultiMesh.new()
		batch.mesh = seat
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.instance_count = placements[index].size()
		for i in range(batch.instance_count):
			batch.set_instance_transform(i,Transform3D(Basis.IDENTITY,placements[index][i]))
		var stand := MultiMeshInstance3D.new()
		stand.multimesh = batch
		stand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(stand)

func build_runoff() -> void:
	var dirt := load_surface("Stadium-Runoff.jpg")
	if dirt == null:
		return
	for side in [-1.0,1.0]:
		dirt_strip(Vector3(0,-.013,side*(WIDTH+1.55)),Vector2(111.2,3.10),dirt)
		dirt_strip(Vector3(side*(HALF+1.55),-.013,0),Vector2(3.10,68),dirt)

func dirt_strip(at: Vector3, size: Vector2, dirt: Texture2D) -> void:
	var surface := PlaneMesh.new()
	surface.size = size
	var ground := material(Color("#a39eaa"))
	ground.albedo_texture = dirt
	ground.uv1_scale = Vector3(size.x/3.0,size.y/3.0,1)
	surface.material = ground
	var strip := MeshInstance3D.new()
	strip.mesh = surface
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(strip)
	strip.position = at

func make_goal(x: float,side: float) -> void:
	for z in [-GOAL,GOAL]:
		cube(self,Vector3(x,1.22,z),Vector3(.12,2.44,.12),LINE)
		for row in range(9):
			cube(self,Vector3(x+side*1.16,row*.285+.06,z),Vector3(2.31,.022,.022),Color("#a7adc4"))
	cube(self,Vector3(x,2.44,0),Vector3(.12,.12,GOAL*2+.12),LINE)
	cube(self,Vector3(x+side*2.3,2.44,0),Vector3(.07,.07,GOAL*2),LINE)
	for i in range(27):
		var z := -GOAL+i*GOAL*2/26.0
		cube(self,Vector3(x+side*2.3,1.22,z),Vector3(.024,2.44,.022),Color("#a7adc4"))
		cube(self,Vector3(x+side*1.15,2.44,z),Vector3(2.3,.022,.022),Color("#a7adc4"))
	for row in range(9):
		cube(self,Vector3(x+side*2.3,row*.285+.06,0),Vector3(.022,.022,GOAL*2),Color("#a7adc4"))
