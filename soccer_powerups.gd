extends Node3D
## Position-specific soccer effects adapted from original Ashen Survival Godot shaders.
## Visual only: the match controller owns power cooldowns, duration and ball effects.
const BURST_SHADER = preload("res://soccer_powerups/burst.gdshader")
const MAX_BURSTS := 8
const STYLES := {
 "striker": {"color": Color("ffad45"), "duration": 0.75, "radius": 1.4},
 "midfielder": {"color": Color("6deac2"), "duration": 1.0, "radius": 1.75},
 "defender": {"color": Color("79b8ff"), "duration": 1.15, "radius": 1.55},
 "goalkeeper": {"color": Color("d9b8ff"), "duration": 0.9, "radius": 1.9},
}
var bursts: Array[Dictionary] = []
var charge_actor: Node3D
var charge_role := ""
var charge_amount := 0.0
var charge_root: Node3D
var charge_clock := 0.0

func play(role: String, target: Variant, strength: float = 1.0) -> bool:
 role = role.to_lower()
 if not STYLES.has(role) or not is_inside_tree() or not is_finite(strength):
  return false
 var at: Vector3
 if target is Node3D and is_instance_valid(target):
  if not target.is_inside_tree() or not target.global_position.is_finite():
   return false
  at = target.global_position
 elif target is Vector3 and target.is_finite():
  at = target
 else:
  return false
 # Count queued roots too, so a same-frame call flood cannot exceed the cap.
 if get_child_count() - (1 if is_instance_valid(charge_root) else 0) >= MAX_BURSTS:
  return false
 var style: Dictionary = STYLES[role]
 var group := Node3D.new()
 add_child(group)
 group.global_position = at
 strength = clampf(strength, 0.25, 1.5)
 var parts: Array[Dictionary] = []
 # A ground pulse communicates the player's position without covering the ball.
 var ring := make_quad(group, style.color, 5 if role == "midfielder" else 1)
 ring.rotation.x = -PI * 0.5
 ring.position.y = 0.045
 parts.append({"mesh": ring, "type": "ring"})
 # Short streaks are meshes, not particle emitters; bounded cost on mobile.
 for i in range(5):
  var streak := make_quad(group, style.color, 0)
  var angle := TAU * float(i) / 5.0
  streak.position = Vector3(cos(angle) * 0.22, 0.48, sin(angle) * 0.22)
  streak.rotation.y = -angle
  parts.append({"mesh": streak, "type": "streak", "angle": angle})
 if role == "striker":
  var flame := make_quad(group, style.color, 2)
  flame.position.y = 0.7
  (flame.material_override as ShaderMaterial).set_shader_parameter("opacity", 0.75)
  parts.append({"mesh": flame, "type": "flame"})
 elif role == "defender" or role == "goalkeeper":
  var guard := make_quad(group, style.color, 3 if role == "defender" else 4)
  guard.position = Vector3(0, 0.92, 0.45)
  if target is Node3D:
   group.global_rotation.y = target.global_rotation.y
  parts.append({"mesh": guard, "type": "guard"})
 bursts.append({"node": group, "parts": parts, "age": 0.0,
  "duration": style.duration, "radius": style.radius * strength, "role": role})
 return true

func set_charge(role: String, actor: Node3D, amount: float) -> void:
 role = role.to_lower()
 if not STYLES.has(role) or not is_instance_valid(actor) or not is_finite(amount) or amount <= 0:
  clear_charge()
  return
 if not is_inside_tree() or not actor.is_inside_tree() or not actor.global_position.is_finite():
  clear_charge()
  return
 if not is_instance_valid(charge_root):
  charge_root = Node3D.new()
  add_child(charge_root)
  var ring := make_quad(charge_root, STYLES[role].color, 1)
  ring.rotation.x = -PI * 0.5
  ring.position.y = 0.05
 charge_root.show()
 charge_role = role
 var ring_material := (charge_root.get_child(0) as MeshInstance3D).material_override as ShaderMaterial
 ring_material.set_shader_parameter("tint", STYLES[role].color)
 charge_actor = actor
 charge_amount = clampf(amount, 0.0, 1.0)
 charge_root.global_position = actor.global_position

func clear_charge() -> void:
 if is_instance_valid(charge_root):
  charge_root.hide()
 charge_actor = null
 charge_role = ""
 charge_amount = 0.0

func make_quad(parent: Node3D, tint: Color, kind: int) -> MeshInstance3D:
 var item := MeshInstance3D.new()
 var mesh := QuadMesh.new()
 mesh.size = Vector2.ONE
 item.mesh = mesh
 var material := ShaderMaterial.new()
 material.shader = BURST_SHADER
 material.set_shader_parameter("tint", tint)
 material.set_shader_parameter("kind", kind)
 item.material_override = material
 item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 parent.add_child(item)
 return item

func _process(delta: float) -> void:
 charge_clock += delta
 if is_instance_valid(charge_root) and charge_root.visible:
  if not is_instance_valid(charge_actor) or not charge_actor.is_inside_tree() or not charge_actor.global_position.is_finite():
   clear_charge()
  else:
   charge_root.global_position = charge_actor.global_position
   var ring := charge_root.get_child(0) as MeshInstance3D
   ring.scale = Vector3.ONE * (0.8 + charge_amount * 1.1 + sin(charge_clock * 10.0) * 0.035)
   (ring.material_override as ShaderMaterial).set_shader_parameter("opacity", 0.3 + charge_amount * 0.45)
 for i in range(bursts.size() - 1, -1, -1):
  var burst: Dictionary = bursts[i]
  burst.age += delta
  var t: float = clampf(burst.age / burst.duration, 0.0, 1.0)
  if t >= 1.0:
   burst.node.queue_free()
   bursts.remove_at(i)
   continue
  var opacity := sin(PI * pow(t, 0.5)) * 0.8
  for part: Dictionary in burst.parts:
   var mesh: MeshInstance3D = part.mesh
   var material := mesh.material_override as ShaderMaterial
   material.set_shader_parameter("age", t)
   material.set_shader_parameter("opacity", opacity)
   match part.type:
    "ring":
     mesh.scale = Vector3.ONE * burst.radius * (0.7 + t * 1.8)
    "streak":
     var r: float = 0.2 + t * burst.radius * 0.7
     mesh.position = Vector3(cos(part.angle) * r, 0.4 + t * 0.9, sin(part.angle) * r)
     mesh.scale = Vector3(0.16 * (1.0 - t) + 0.03, 0.5 + t * 0.7, 1)
    "flame":
     mesh.scale = Vector3(0.85 + t * 0.45, 1.2 + t * 0.4, 1)
     var camera := get_viewport().get_camera_3d()
     if camera:
      mesh.rotation.y = atan2(camera.global_position.x - mesh.global_position.x, camera.global_position.z - mesh.global_position.z)
    "guard":
     mesh.scale = Vector3.ONE * (1.4 + sin(t * PI) * 0.65)
