extends Node3D

const Textures = preload("res://textures.gd")
const FINGERS := ["Thumb","Index","Middle","Ring","Little"]
# Each line runs from the knuckle to the tip, in the mesh's normalized front plane.
const KENJI_HAND := [[.215,.532,.264,.523],[.233,.499,.271,.478],[.222,.488,.257,.458],[.211,.484,.235,.452],[.201,.488,.208,.457]]
const CHRIS_HAND := [[.249,.541,.303,.532],[.273,.503,.315,.483],[.263,.493,.301,.460],[.249,.487,.276,.452],[.239,.486,.247,.455]]

static var cloth_detail: Texture2D
var skeleton: Skeleton3D
var animation_time := 0.0
var rest := PackedVector3Array()
var digits := [[],[]]
var idle_phase := 0.0
var locomotion: Dictionary = {}
var strike_poses: Dictionary = {}
var power_poses: Dictionary = {}
var gait_phase := 0.0
var toe_offsets: Array[Vector3] = [Vector3(0,-.045,.095),Vector3(0,-.045,.095)]
var recovery_time := 0.0
var recovery_point := Vector3.ZERO
var recovery_direction := Vector3.ZERO
var recovery_foot := 0
var recovery_is_shot := false

func setup(asset: String, height: float, bastard_kit := false, black_gloves := false) -> void:
	var rig_path := "res://"+asset.get_basename()+"-Rig.scn"
	if ResourceLoader.exists(rig_path,"PackedScene"):
		var packed := load(rig_path) as PackedScene
		skeleton = packed.instantiate() as Skeleton3D
		add_child(skeleton)
		toe_offsets.assign(skeleton.get_meta("boot_toes"))
		digits = skeleton.get_meta("finger_chains")
		for joint in range(skeleton.get_bone_count()):
			rest.append(skeleton.get_bone_global_rest(joint).origin)
	else:
		build_rig(asset,height,bastard_kit,black_gloves)
	if skeleton == null:
		return
	# Cached rigs can lose their relative skeleton path when packed. Restore
	# the skin binding so animated bones deform the mesh instead of sliding
	# an unposed character around the pitch.
	for visual: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", true, false):
		if visual.skin != null:
			visual.skeleton = visual.get_path_to(skeleton)
	var strike_data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/GameplayFootball-Strikes.json"))
	if strike_data is Dictionary:
		strike_poses = strike_data
	var clip_data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/Quaternius-Locomotion.json"))
	if clip_data is Dictionary:
		locomotion = clip_data
	# Owned motion is bundled in licensed builds; source-only checkouts may omit it.
	if FileAccess.file_exists("res://assets/Motifect-PowerPoses.json"):
		var power_data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/Motifect-PowerPoses.json"))
		if power_data is Dictionary and power_data.get("clips") is Dictionary:
			power_poses = power_data.clips
	motion(0,0)

# Locker-room colors are isolated per actor; shared rig mesh resources stay intact.
# Accepted choices: kit_primary and kit_secondary as Color or HTML hex strings.
func set_appearance(choices: Dictionary) -> void:
	if skeleton == null:
		return
	var palette := {}
	for key in ["kit_primary", "kit_secondary"]:
		var value: Variant = choices.get(key)
		if value is Color:
			palette[key] = Color(value.r, value.g, value.b, 1.0)
		elif value is String and Color.html_is_valid(value):
			var color := Color.html(value)
			color.a = 1.0
			palette[key] = color
	if palette.is_empty():
		return
	for visual: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", true, false):
		for surface in range(visual.mesh.get_surface_count()):
			var material := visual.get_surface_override_material(surface) as ShaderMaterial
			if material == null:
				var original := visual.mesh.surface_get_material(surface) as ShaderMaterial
				if original == null or original.shader != preload("res://bastard_kit.gdshader"):
					continue
				material = original.duplicate() as ShaderMaterial
				visual.set_surface_override_material(surface, material)
			for key in palette:
				material.set_shader_parameter(key, palette[key])
			material.set_shader_parameter("kit_customized", true)

func build_rig(asset: String,height: float,bastard_kit: bool,black_gloves: bool) -> void:
	var path := ProjectSettings.globalize_path("res://"+asset)
	var document := GLTFDocument.new()
	var data := GLTFState.new()
	if document.append_from_file(path,data) != OK:
		push_error("Missing character asset: "+asset)
		return
	var model := document.generate_scene(data)
	var source := find_mesh(model)
	if source == null:
		push_error("Character has no mesh: "+asset)
		model.free()
		return
	var bounds := source.mesh.get_aabb()
	var ratio := height/bounds.size.y
	var origin := Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
	var width_ratio := bounds.size.x/bounds.size.y
	var source_vertices: PackedVector3Array = source.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	skeleton = Skeleton3D.new()
	skeleton.name = "Humanoid"
	add_child(skeleton)
	add_joint("Pelvis",-1,Vector3(0,.50,-.012)*height)
	add_joint("Chest",0,Vector3(0,.66,-.006)*height)
	add_joint("Head",1,Vector3(0,.79,-.005)*height)
	for side in [-1.0,1.0]:
		var prefix := "L_" if side>0 else "R_"
		var start := skeleton.get_bone_count()
		add_joint(prefix+"Thigh",0,Vector3(side*.082,.484,-.010)*height)
		add_joint(prefix+"Shin",start,Vector3(side*.099,.258,-.007)*height)
		add_joint(prefix+"Foot",start+1,Vector3(side*.103,.057,.013)*height)
		add_joint(prefix+"UpperArm",1,Vector3(side*width_ratio*.22,.755,-.004)*height)
		var elbow := Vector2(side*(.155 if bastard_kit else .183),.623)
		var wrist := Vector2(side*(.185 if bastard_kit else .218),.554)
		add_joint(prefix+"Forearm",start+3,fit_landmark(source_vertices,origin,bounds.size.y,elbow,.019)*height)
		add_joint(prefix+"Hand",start+4,fit_landmark(source_vertices,origin,bounds.size.y,wrist,.018)*height)
	build_fingers(source_vertices,origin,bounds.size.y,height,bastard_kit)
	var mesh := ArrayMesh.new()
	for surface in range(source.mesh.get_surface_count()):
		var arrays: Array = source.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones := PackedInt32Array()
		var weights := PackedFloat32Array()
		bones.resize(vertices.size()*4)
		weights.resize(vertices.size()*4)
		for index in range(vertices.size()):
			var point := (vertices[index]-origin)*ratio
			vertices[index] = point
			if point.y > .016 and point.y < height*.035:
				var foot := 0 if point.x < 0 else 1
				var offset := point-rest[5+foot*6]
				if offset.z > toe_offsets[foot].z:
					toe_offsets[foot] = offset
			var influences := assign_weights(point/height,width_ratio)
			for slot in range(influences.size()):
				bones[index*4+slot] = influences[slot].x
				weights[index*4+slot] = influences[slot].y
		arrays[Mesh.ARRAY_VERTEX] = vertices
		if bastard_kit or black_gloves:
			var coordinates := PackedColorArray()
			coordinates.resize(vertices.size())
			for index in range(vertices.size()):
				var point := vertices[index] / height
				coordinates[index] = Color(.5 + point.x*.5, point.y, .5 + point.z*.5, 1)
			arrays[Mesh.ARRAY_COLOR] = coordinates
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		var skin_material := source.mesh.surface_get_material(surface).duplicate() as StandardMaterial3D
		if skin_material:
			skin_material.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
			skin_material.albedo_color = Color(.78,.78,.78,1)
			skin_material.roughness = .91
			if bastard_kit or black_gloves:
				var kit := ShaderMaterial.new()
				kit.shader = preload("res://bastard_kit.gdshader")
				kit.set_shader_parameter("original_kit",skin_material.albedo_texture)
				if cloth_detail == null:
					cloth_detail = Textures.load_asset("Kit-Weave.jpg")
				kit.set_shader_parameter("cloth_height",cloth_detail)
				kit.set_shader_parameter("coach_gloves",black_gloves)
				mesh.surface_set_material(surface,kit)
			else:
				mesh.surface_set_material(surface,skin_material)
		else:
			mesh.surface_set_material(surface,source.mesh.surface_get_material(surface))
	var visual := MeshInstance3D.new()
	visual.name = "TexturedCharacter"
	visual.mesh = mesh
	visual.skin = skeleton.create_skin_from_rest_transforms()
	skeleton.add_child(visual)
	visual.skeleton = NodePath("..")
	visual.extra_cull_margin = 1.0
	model.free()

func find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node
	for child in node.get_children():
		var found := find_mesh(child)
		if found:
			return found
	return null

func add_joint(bone_name: String,parent: int,point: Vector3) -> void:
	var index := skeleton.get_bone_count()
	skeleton.add_bone(bone_name)
	skeleton.set_bone_parent(index,parent)
	skeleton.set_bone_rest(index,Transform3D(Basis.IDENTITY,point-(rest[parent] if parent>=0 else Vector3.ZERO)))
	skeleton.set_bone_pose_position(index,point-(rest[parent] if parent>=0 else Vector3.ZERO))
	rest.append(point)

func fit_landmark(vertices: PackedVector3Array,origin: Vector3,extent: float,xy: Vector2,radius: float) -> Vector3:
	var low := INF
	var high := -INF
	var nearest := INF
	var nearest_z := 0.0
	for position in vertices:
		var p := (position-origin)/extent
		var distance := xy.distance_squared_to(Vector2(p.x,p.y))
		if distance < nearest:
			nearest = distance
			nearest_z = p.z
		if distance < radius*radius:
			low = minf(low,p.z)
			high = maxf(high,p.z)
	return Vector3(xy.x,xy.y,(low+high)*.5 if low < INF else nearest_z)

func build_fingers(vertices: PackedVector3Array,origin: Vector3,extent: float,height: float,kenji: bool) -> void:
	var layout := KENJI_HAND if kenji else CHRIS_HAND
	for hand in range(2):
		var side := -1.0 if hand == 0 else 1.0
		var prefix := "R_" if hand == 0 else "L_"
		for index in range(FINGERS.size()):
			var line: Array = layout[index]
			var nominal_start := Vector2(line[0]*side,line[1])
			var nominal_tip := Vector2(line[2]*side,line[3])
			var start := fit_landmark(vertices,origin,extent,nominal_start,.007)
			var tip := fit_landmark(vertices,origin,extent,nominal_tip,.007)
			var first := skeleton.get_bone_count()
			for joint in range(3):
				var fraction: float = [0.0,.43,.72][joint]
				var parent := 8+hand*6 if joint == 0 else first+joint-1
				add_joint(prefix+FINGERS[index]+str(joint+1),parent,start.lerp(tip,fraction)*height)
			digits[hand].append({"bone":first,"start":nominal_start,"tip":nominal_tip,"axis":(tip-start).normalized()})

func finger_weights(p: Vector3,hand: int) -> Array[Vector2]:
	var q := Vector2(p.x,p.y)
	var nearest := .011*.011
	var selected := -1
	var distance_along := 0.0
	for digit: Dictionary in digits[hand]:
		var start: Vector2 = digit.start
		var ray: Vector2 = digit.tip-start
		var along := (q-start).dot(ray)/ray.length_squared()
		if along < -.08:
			continue
		var distance := q.distance_squared_to(start+ray*clampf(along,0,1))
		if distance < nearest:
			selected = digit.bone
			nearest = distance
			distance_along = along
	if selected < 0:
		return []
	var base := smoothstep(-.075,.22,distance_along)
	var middle := smoothstep(.32,.53,distance_along)
	var tip := smoothstep(.61,.82,distance_along)
	return [Vector2(8+hand*6,1-base),Vector2(selected,base*(1-middle)),Vector2(selected+1,base*middle*(1-tip)),Vector2(selected+2,base*middle*tip)]

func assign_weights(p: Vector3, width: float) -> Array[Vector2]:
	var base := 3 if p.x<0 else 9
	var x := absf(p.x)
	if p.y < .551 and p.y > .41 and x > width*.33:
		var hand := finger_weights(p,0 if p.x < 0 else 1)
		if not hand.is_empty():
			return hand
	if p.y<.81 and x>width*.205 and (p.y>.50 or (p.y>.411 and x>width*.34)):
		var shoulder := smoothstep(width*.205,width*.292,x)
		var forearm := smoothstep(.66,.577,p.y)
		var hand := smoothstep(.569,.532,p.y)
		return [Vector2(1,1-shoulder),Vector2(base+3,shoulder*(1-forearm)),Vector2(base+4,shoulder*forearm*(1-hand)),Vector2(base+5,shoulder*forearm*hand)]
	if p.y < .545:
		var thigh := 1-smoothstep(.46,.545,p.y)
		var shin := 1-smoothstep(.221,.31,p.y)
		var foot := 1-smoothstep(.035,.088,p.y)
		return [Vector2(0,1-thigh),Vector2(base,thigh*(1-shin)),Vector2(base+1,thigh*shin*(1-foot)),Vector2(base+2,thigh*shin*foot)]
	var neck := smoothstep(.765,.835,p.y)
	var chest := smoothstep(.535,.69,p.y)
	return [Vector2(0,(1-chest)*(1-neck)),Vector2(1,chest*(1-neck)),Vector2(2,neck)]

func frame_direction(frames: Array,index: int,sample: float) -> Vector3:
	var frame := floori(sample)
	var a: Array = frames[frame%frames.size()]
	var b: Array = frames[(frame+1)%frames.size()]
	var offset := index*3
	return Vector3(a[offset],a[offset+1],a[offset+2]).lerp(Vector3(b[offset],b[offset+1],b[offset+2]),fposmod(sample,1.0)).normalized()

func aim_joint(bone: int, from_direction: Vector3, toward: Vector3, weight: float) -> void:
	var parent := skeleton.get_bone_parent(bone)
	var parent_basis := skeleton.get_bone_global_pose(parent).basis
	var local_direction := (parent_basis.inverse()*toward).normalized()
	var rotation := Quaternion(from_direction.normalized(),local_direction)
	skeleton.set_bone_pose_rotation(bone,skeleton.get_bone_pose_rotation(bone).slerp(rotation,weight))

func apply_locomotion(speed: float, sprint: float, delta: float) -> void:
	var idle: Dictionary = locomotion.Idle_Loop
	var walk: Dictionary = locomotion.Walk_Loop
	var jog: Dictionary = locomotion.Jog_Fwd_Loop
	var run: Dictionary = locomotion.Sprint_Loop
	var jogging := smoothstep(2.15,4.65,speed)
	var stride_length := lerpf(lerpf(1.45,2.55,jogging),3.65,sprint)
	gait_phase = fposmod(gait_phase+delta*speed/stride_length,1.0)
	idle_phase = fposmod(idle_phase+delta/float(idle.duration),1.0)
	var moving := smoothstep(.18,1.6,speed)
	var idle_frames: Array = idle.frames
	var walk_frames: Array = walk.frames
	var jog_frames: Array = jog.frames
	var run_frames: Array = run.frames
	var joints := [1,3,4,5,6,7,9,10,11,12,13]
	var rise := (.5-.5*cos(gait_phase*TAU*2.0))*moving*.035
	skeleton.set_bone_pose_position(0,rest[0]+Vector3.UP*rise)
	skeleton.set_bone_pose_rotation(2,Quaternion(Vector3.RIGHT,-.045*moving-.07*sprint))
	for index in range(joints.size()):
		var bone: int = joints[index]
		var walk_direction := frame_direction(walk_frames,index,fposmod(gait_phase+.0875,1.0)*walk_frames.size())
		var jog_direction := frame_direction(jog_frames,index,gait_phase*jog_frames.size())
		var sprint_direction := frame_direction(run_frames,index,fposmod(gait_phase+.0125,1.0)*run_frames.size())
		var direction := walk_direction.lerp(jog_direction,jogging).lerp(sprint_direction,sprint).normalized()
		var rest_direction := rest[bone+1]-rest[bone]
		skeleton.set_bone_pose_rotation(bone,Quaternion.IDENTITY)
		if bone in [5,11]:
			rest_direction = Vector3(0,-.088,.225)
		if bone in [6,7,12,13]:
			var side := -1.0 if bone < 9 else 1.0
			var is_upper := bone in [6,12]
			var relaxed := Vector3(side*.055,-1,-.075) if is_upper else Vector3(-side*.036,-1,.155)
			var source_idle := frame_direction(idle_frames,index,idle_phase*idle_frames.size())
			direction.x = lerpf(side*.055,direction.x,.28 if is_upper else .40)
			direction = relaxed.lerp(source_idle,.09).lerp(direction,moving).normalized()
		elif bone == 1:
			var breathe := frame_direction(idle_frames,index,idle_phase*idle_frames.size())
			var lean := (direction+Vector3.BACK*.12*sprint).normalized()
			direction = Vector3.UP.slerp(breathe,.18).lerp(lean,moving).normalized()
		else:
			direction = rest_direction.normalized().lerp(direction,moving).normalized()
		aim_joint(bone,rest_direction,direction,1.0)
	var soles := INF
	for foot_bone in [5,11]:
		var pose := skeleton.get_bone_global_pose(foot_bone)
		var sole_y := minf((pose*Vector3(0,-.087,-.06)).y,(pose*Vector3(0,-.060,.105)).y)
		soles = minf(soles,sole_y)
	var pelvis := skeleton.get_bone_pose_position(0)
	# Allow brief running flight while keeping the support boot near the turf.
	var flight := clampf(soles,0,.045+.04*sprint)*jogging
	var floor_offset := clampf(flight-soles,-.17,.17)
	pelvis.y += floor_offset*moving
	skeleton.set_bone_pose_position(0,pelvis)

func relax_hands(effort: float) -> void:
	for hand in range(2):
		var side := -1.0 if hand == 0 else 1.0
		var wrist := 8+hand*6
		var forearm_basis := skeleton.get_bone_global_pose(wrist-1).basis
		var wrist_axis := (rest[wrist]-rest[wrist-1]).normalized()
		var axis_world := forearm_basis*wrist_axis
		var palm := (forearm_basis*Vector3.BACK).slide(axis_world).normalized()
		var inward := Vector3(-side,.04,.22).slide(axis_world).normalized()
		var roll := clampf(palm.signed_angle_to(inward,axis_world),-1.45,1.45)
		skeleton.set_bone_pose_rotation(wrist,Quaternion(wrist_axis,roll))
		for index in range(FINGERS.size()):
			var digit: Dictionary = digits[hand][index]
			var bone: int = digit.bone
			var direction: Vector3 = digit.axis
			var bend := direction.cross(Vector3.BACK).normalized()
			var toward_palm := Vector3(side*.58,-.81,0)
			var converge := clampf(direction.signed_angle_to(toward_palm,Vector3.BACK)*.44,-.34,.34)
			var is_thumb := index == 0
			var curl := lerpf(.43,.64,effort)+float(index)*.025
			skeleton.set_bone_pose_rotation(bone,Quaternion(Vector3.BACK,converge)*Quaternion(bend,.33 if is_thumb else curl))
			skeleton.set_bone_pose_rotation(bone+1,Quaternion(bend,.23 if is_thumb else curl*.86))
			skeleton.set_bone_pose_rotation(bone+2,Quaternion(bend,.13 if is_thumb else curl*.48))

func boot_tip(foot: int) -> Vector3:
	return to_global(skeleton.get_bone_global_pose(5+foot*6)*toe_offsets[foot])

func reach_ball(point: Vector3, direction: Vector3, foot: int, weight: float) -> void:
	var bone := 3+foot*6
	var local_direction := (global_basis.inverse()*direction).normalized()
	var shoe_basis := Basis.looking_at(-local_direction)
	var target := to_local(point)-shoe_basis*toe_offsets[foot]
	var upper := rest[bone+1]-rest[bone]
	var lower := rest[bone+2]-rest[bone+1]
	var hip := skeleton.get_bone_global_pose(bone).origin
	var max_reach := upper.length()+lower.length()-.006
	var offset := target-hip
	var available_drop := sqrt(maxf(0,max_reach*max_reach-offset.x*offset.x-offset.z*offset.z))
	var dip := clampf(-offset.y-available_drop,0,.095)*weight
	if dip > 0:
		var pelvis := skeleton.get_bone_pose_position(0)
		pelvis.y -= dip
		skeleton.set_bone_pose_position(0,pelvis)
		hip = skeleton.get_bone_global_pose(bone).origin
	var reach := (target-hip).normalized()
	var distance := clampf(hip.distance_to(target),.10,max_reach)
	var along := (upper.length_squared()-lower.length_squared()+distance*distance)/(2.0*distance)
	var knee_out := Vector3(0,.04,1).slide(reach).normalized()
	var knee := hip+reach*along+knee_out*sqrt(maxf(0,upper.length_squared()-along*along))
	aim_joint(bone,upper,knee-hip,weight)
	aim_joint(bone+1,lower,hip+reach*distance-knee,weight)
	var parent := skeleton.get_bone_global_pose(bone+1).basis
	var ankle := (parent.inverse()*shoe_basis).orthonormalized().get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(bone+2,skeleton.get_bone_pose_rotation(bone+2).slerp(ankle,weight))

func strike_pose(is_shot: bool,foot: int,phase: float,weight: float) -> void:
	if strike_poses.is_empty():
		return
	var frames: Array = strike_poses.shot_idle_020 if is_shot else strike_poses.pass_idle_000
	var sample := phase*(frames.size()-1)
	var mirrored := foot != (1 if is_shot else 0)
	var joints := [1,6,7,12,13]
	for index in range(joints.size()):
		var source_index := index
		if mirrored and index != 0:
			source_index += 2 if index < 3 else -2
		var direction := frame_direction(frames,source_index,sample)
		if mirrored:
			direction.x = -direction.x
		var bone: int = joints[index]
		aim_joint(bone,rest[bone+1]-rest[bone],direction,weight)
	relax_hands(.32*weight)

func finish_kick(point: Vector3,direction: Vector3,foot: int,is_shot: bool) -> void:
	recovery_time = .15
	recovery_point = point
	recovery_direction = direction
	recovery_foot = foot
	recovery_is_shot = is_shot

func procedural_stride(speed: float,sprint: float,delta: float) -> void:
	var amount := minf(speed/5.2,1.0)
	animation_time += delta*(5.0+speed*.99+sprint*1.35)
	var stride := sin(animation_time)
	skeleton.set_bone_pose_rotation(1,Quaternion(Vector3.RIGHT,.12*amount+.11*sprint))
	skeleton.set_bone_pose_rotation(2,Quaternion(Vector3.RIGHT,-.08*amount-.07*sprint))
	for side in [-1,1]:
		var base := 3 if side<0 else 9
		var swing: float = side * stride
		skeleton.set_bone_pose_rotation(base,Quaternion(Vector3.RIGHT,swing*(.66*amount+.19*sprint)))
		skeleton.set_bone_pose_rotation(base+1,Quaternion(Vector3.RIGHT,maxf(0,-swing)*(.65*amount+.30*sprint)))
		skeleton.set_bone_pose_rotation(base+2,Quaternion(Vector3.RIGHT,-maxf(0,swing)*.22*amount))
		var arm_drop: float = -.32*side
		skeleton.set_bone_pose_rotation(base+3,Quaternion(Vector3.RIGHT,-swing*(.43*amount+.24*sprint))*Quaternion(Vector3.BACK,arm_drop))
		skeleton.set_bone_pose_rotation(base+4,Quaternion(Vector3.RIGHT,-.13-.41*amount-.26*sprint))
	skeleton.set_bone_pose_position(0,rest[0]+Vector3.UP*(absf(stride)*amount*.055+sin(animation_time*.45)*.007))

func motion(speed: float,delta: float) -> void:
	if not skeleton:
		return
	var sprint := smoothstep(5.1,8.3,speed)
	if locomotion.is_empty():
		procedural_stride(speed,sprint,delta)
	else:
		apply_locomotion(speed,sprint,delta)
	relax_hands(smoothstep(0,8.3,speed))
	if recovery_time > 0:
		recovery_time = maxf(0,recovery_time-delta)
		var progress := 1.0-recovery_time/.15
		var follow := recovery_point+recovery_direction*progress*.13+Vector3.UP*sin(progress*PI)*.075
		var weight := 1.0-smoothstep(0,1,progress)
		strike_pose(recovery_is_shot,recovery_foot,lerpf(.47,1.0,progress),weight)
		reach_ball(follow,recovery_direction,recovery_foot,weight)

# Apply after motion() each frame while an ability charges. Progress is 0..1.
# Only torso/arms are layered; locomotion and ball-contact IK remain authoritative.
# GK/DEF/MID/FWD aliases match academy lineup positions. This never releases a ball.
func power_pose(role: String, progress: float, weight: float = 1.0) -> void:
	var key := role.to_lower()
	key = {"fwd": "striker", "mid": "midfielder", "def": "defender", "gk": "goalkeeper",
		"fwd_power_shot": "striker", "mid_vision_pass": "midfielder",
		"def_tackle_boost": "defender", "gk_wall": "goalkeeper"}.get(key, key)
	if skeleton == null or not power_poses.has(key):
		return
	var phase := clampf(progress, 0.0, 1.0)
	var blend := clampf(weight, 0.0, 1.0) * smoothstep(0.0, 0.12, phase) * (1.0 - smoothstep(0.84, 1.0, phase))
	if blend <= 0.0:
		return
	var frames: Array = power_poses[key].frames
	var joints := [1, 6, 7, 12, 13]
	for index in range(joints.size()):
		var bone: int = joints[index]
		var direction := frame_direction(frames, index, phase * (frames.size() - 1))
		aim_joint(bone, rest[bone + 1] - rest[bone], direction, blend)
	relax_hands(0.65 * blend)
