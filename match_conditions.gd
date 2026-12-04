extends Node3D
## Optional Compatibility/web weather. No source assets, shader files or global settings change.
## configure() returns GAMEPLAY MULTIPLIERS; this module never mutates ball/player physics.
const RAIN_COUNT := 64
const PRESETS := ["default", "sunny", "overcast", "rain"]
const SURFACES := ["auto", "dry", "wet"]
var active_preset := "default"
var active_surface := "dry"
var _arena: Node3D
var _world: WorldEnvironment
var _environment_original: Environment
var _environment_work: Environment
var _light_originals: Array[Dictionary] = []
var _pitch_originals: Array[Dictionary] = []
var _rain: MultiMeshInstance3D
var _drops := PackedVector3Array()

func configure(arena: Node3D, preset: String, surface := "auto") -> Dictionary:
 preset = preset.to_lower()
 surface = surface.to_lower()
 if not is_instance_valid(arena) or not arena.is_inside_tree() or not is_inside_tree():
  return {}
 if preset not in PRESETS or surface not in SURFACES:
  return {}
 if preset == "default" and surface != "wet":
  restore()
  return {"preset":"default", "surface":"dry", "ball_drag":1.0, "player_grip":1.0}
 if arena != _arena:
  var capture := capture_arena(arena)
  if capture.is_empty():
   return {}
  restore()
  _arena = capture.arena
  _world = capture.world
  _environment_original = capture.original
  _environment_work = capture.working
  _pitch_originals = capture.pitch
  _light_originals = capture.lights
 active_preset = preset
 active_surface = ("wet" if preset == "rain" else "dry") if surface == "auto" else surface
 var wetness := 1.0 if active_surface == "wet" else 0.0
 for item in _pitch_originals:
  if is_instance_valid(item.node):
   item.node.material_override = item.material
   item.material.set_shader_parameter("conditions_wetness", wetness)
 # Weather and surface are independent: clear/default weather can retain a wet pitch.
 if preset == "default":
  _world.environment = _environment_original
  for item in _light_originals:
   if is_instance_valid(item.node):
    item.node.light_color = item.color
    item.node.light_energy = item.energy
  if is_instance_valid(_rain):
   _rain.hide()
  set_process(false)
  return {"preset":"default", "surface":"wet", "ball_drag":0.72, "player_grip":0.86}
 var top: Color
 var horizon: Color
 var sun_energy: float
 var fill_energy: float
 var sun_color: Color
 if preset == "sunny":
  top = Color("5f8fb9")
  horizon = Color("cbdde1")
  sun_energy = 0.95
  fill_energy = 0.20
  sun_color = Color("fff2dc")
 elif preset == "overcast":
  top = Color("747f8d")
  horizon = Color("b0bbc4")
  sun_energy = 0.38
  fill_energy = 0.24
  sun_color = Color("dce6ef")
 else:
  top = Color("3c4d61")
  horizon = Color("788c9f")
  sun_energy = 0.29
  fill_energy = 0.20
  sun_color = Color("c3d7e8")
 var sky_material := ProceduralSkyMaterial.new()
 sky_material.sky_top_color = top
 sky_material.sky_horizon_color = horizon
 sky_material.ground_horizon_color = horizon
 sky_material.ground_bottom_color = Color("27382c")
 sky_material.sky_curve = 0.28
 sky_material.sun_angle_max = 5.0 if preset == "sunny" else 1.0
 var sky := Sky.new()
 sky.sky_material = sky_material
 _environment_work.sky = sky
 _environment_work.background_mode = Environment.BG_SKY
 _environment_work.background_energy_multiplier = 0.8
 _environment_work.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
 _environment_work.ambient_light_color = Color("dae4e9") if preset == "sunny" else Color("bdccda")
 _environment_work.ambient_light_energy = 0.50 if preset == "sunny" else 0.58
 _world.environment = _environment_work
 for i in range(_light_originals.size()):
  var light: DirectionalLight3D = _light_originals[i].node
  if is_instance_valid(light):
   light.light_energy = sun_energy if i == 0 else fill_energy
   light.light_color = sun_color if i == 0 else Color("b7cce4")
 if preset == "rain":
  ensure_rain()
  _rain.show()
 elif is_instance_valid(_rain):
  _rain.hide()
 set_process(preset == "rain")
 return {"preset":preset, "surface":active_surface,
  "ball_drag":0.72 if active_surface == "wet" else 1.0,
  "player_grip":0.86 if active_surface == "wet" else 1.0}

func capture_arena(arena: Node3D) -> Dictionary:
 var worlds := arena.find_children("*", "WorldEnvironment", true, false)
 if worlds.is_empty() or worlds[0].environment == null:
  return {}
 # Discover the known turf by its declared texture interface, not by node names.
 var candidates: Array[Dictionary] = []
 for node in arena.find_children("*", "MeshInstance3D", true, false):
  if node.mesh == null or node.mesh.get_surface_count() == 0:
   continue
  var source = node.get_active_material(0)
  if not source is ShaderMaterial or source.shader == null:
   continue
  var code: String = source.shader.code
  if not code.contains("uniform sampler2D turf_color") or not code.contains("void fragment()"):
   continue
  var end := code.rfind("}")
  if end < 0 or not code.substr(end + 1).strip_edges().is_empty():
   continue
  # Clone and append wet tuning to this arena's material only. Frozen turf source stays intact.
  var copy := source.duplicate() as ShaderMaterial
  var shader_copy := Shader.new()
  var insert := "\nuniform float conditions_wetness : hint_range(0.0, 1.0) = 0.0;\n"
  code = code.insert(code.find("void fragment()"), insert)
  end = code.rfind("}")
  code = code.insert(end, "\n ALBEDO *= mix(1.0, 0.79, conditions_wetness);\n ROUGHNESS = mix(ROUGHNESS, 0.34, conditions_wetness);\n SPECULAR = mix(SPECULAR, 0.46, conditions_wetness);\n")
  shader_copy.code = code
  copy.shader = shader_copy
  candidates.append({"node":node, "override":node.material_override, "material":copy})
 if candidates.is_empty():
  return {}
 var world: WorldEnvironment = worlds[0]
 var light_snapshots: Array[Dictionary] = []
 for light in arena.find_children("*", "DirectionalLight3D", true, false):
  light_snapshots.append({"node":light, "color":light.light_color, "energy":light.light_energy})
 return {"arena":arena, "world":world, "original":world.environment,
  "working":world.environment.duplicate() as Environment,
  "pitch":candidates, "lights":light_snapshots}

func restore() -> void:
 if is_instance_valid(_world):
  _world.environment = _environment_original
 for item in _light_originals:
  if is_instance_valid(item.node):
   item.node.light_color = item.color
   item.node.light_energy = item.energy
 for item in _pitch_originals:
  if is_instance_valid(item.node):
   item.node.material_override = item.override
 _light_originals.clear()
 _pitch_originals.clear()
 _arena = null
 _world = null
 _environment_original = null
 _environment_work = null
 active_preset = "default"
 active_surface = "dry"
 if is_instance_valid(_rain):
  _rain.hide()
 set_process(false)

func ensure_rain() -> void:
 if is_instance_valid(_rain):
  return
 _rain = MultiMeshInstance3D.new()
 _rain.name = "LocalRain"
 _rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 var streak := QuadMesh.new()
 streak.size = Vector2(0.014, 0.30)
 var material := StandardMaterial3D.new()
 material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
 material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
 material.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
 material.albedo_color = Color(0.75,0.85,0.94,0.34)
 material.cull_mode = BaseMaterial3D.CULL_DISABLED
 streak.material = material
 var batch := MultiMesh.new()
 batch.transform_format = MultiMesh.TRANSFORM_3D
 batch.mesh = streak
 batch.instance_count = RAIN_COUNT
 _rain.multimesh = batch
 add_child(_rain)
 var rng := RandomNumberGenerator.new()
 rng.seed = 641327
 for i in range(RAIN_COUNT):
  var position := Vector3(rng.randf_range(-7,7),rng.randf_range(-3,5),rng.randf_range(-5,7))
  _drops.append(position)
  batch.set_instance_transform(i,Transform3D(Basis.IDENTITY,position))

func _process(delta: float) -> void:
 if not is_instance_valid(_arena):
  restore()
  return
 if active_preset != "rain" or not is_instance_valid(_rain):
  return
 var camera := get_viewport().get_camera_3d()
 if camera == null:
  _rain.hide()
  return
 _rain.show()
 _rain.global_position = camera.global_position - camera.global_basis.z * 4.0 + Vector3.UP
 var step := clampf(delta,0.0,0.05) if is_finite(delta) else 0.0
 for i in range(_drops.size()):
  var p := _drops[i]
  p.y = wrapf(p.y - step * 8.0,-3.0,5.0)
  p.x = wrapf(p.x + step * 0.8,-7.0,7.0)
  _drops[i] = p
  _rain.multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY,p))

func _exit_tree() -> void:
 restore()
