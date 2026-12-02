extends Node3D

const START_CASH := 8000000
const BUNDLE_VALUE := 100000
const TOOL_NAMES := ["El", "Kova", "Kürek", "Süpürge"]
const TOOL_CAPACITY := [100000, 250000, 500000, 1000000]
const TOOL_COST := [0, 80000, 300000, 900000]

var player: CharacterBody3D
var camera: Camera3D
var held_tool_root: Node3D
var hand_rig: Node3D
var reach_tween: Tween
var vacuum_pull_timer := 0.0
var wallet := 0
var carried := 0
var vault_cash := START_CASH
var tool_level := 0
var active_tool := 0
var bag_level := 1
var grinder_position := Vector3(0, 0, -10)
var grinder_lock_until := 0.0
var flight_until := 0.0
var drone_count := 0
var drone_nodes: Array[Node3D] = []
var next_drone_tick := 0.0
var hud: CanvasLayer
var wallet_label: Label
var vault_label: Label
var carried_label: Label
var tool_label: Label
var status_label: Label
var log_label: Label
var shop_panel: Panel
var shop_info: Label
var logs: Array[String] = []
var status_message := "Kasaya gir ve para toplamaya başla!"
const MOUSE_SENS := 0.002

func _ready() -> void:
    _setup_input()
    _build_world()
    _build_player()
    _build_hud()
    _spawn_initial_cash()
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    _refresh_hud()

func _setup_input() -> void:
    var actions := {
        "forward": KEY_W, "backward": KEY_S, "left": KEY_A, "right": KEY_D,
        "jump": KEY_SPACE, "interact": KEY_E, "shop": KEY_TAB,
        "sprint": KEY_SHIFT, "tool_1": KEY_1, "tool_2": KEY_2,
        "tool_3": KEY_3, "tool_4": KEY_4
    }
    for action in actions:
        if not InputMap.has_action(action):
            InputMap.add_action(action)
        var ev := InputEventKey.new()
        ev.physical_keycode = actions[action]
        InputMap.action_add_event(action, ev)

func _mat(color: Color, metallic: float = 0.0) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.metallic = metallic
    m.roughness = 0.62
    return m

func _box(parent: Node3D, node_name: String, pos: Vector3, size: Vector3, color: Color, is_static: bool = true) -> Node3D:
    var body: Node3D
    if is_static:
        body = StaticBody3D.new()
    else:
        body = Node3D.new()
    body.name = node_name
    body.position = pos
    parent.add_child(body)
    var mesh := MeshInstance3D.new()
    var shape_mesh := BoxMesh.new()
    shape_mesh.size = size
    mesh.mesh = shape_mesh
    mesh.material_override = _mat(color)
    body.add_child(mesh)
    if is_static:
        var collision := CollisionShape3D.new()
        var shape := BoxShape3D.new()
        shape.size = size
        collision.shape = shape
        body.add_child(collision)
    return body



func _visual_box(parent: Node3D, node_name: String, pos: Vector3, size: Vector3, material: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
    var mesh_instance := MeshInstance3D.new()
    mesh_instance.name = node_name
    var mesh := BoxMesh.new()
    mesh.size = size
    mesh_instance.mesh = mesh
    mesh_instance.material_override = material
    mesh_instance.position = pos
    mesh_instance.rotation = rot
    parent.add_child(mesh_instance)
    return mesh_instance

func _visual_cylinder(parent: Node3D, node_name: String, pos: Vector3, radius: float, height: float, material: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
    var mesh_instance := MeshInstance3D.new()
    mesh_instance.name = node_name
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius
    mesh.bottom_radius = radius
    mesh.height = height
    mesh.radial_segments = 24
    mesh_instance.mesh = mesh
    mesh_instance.material_override = material
    mesh_instance.position = pos
    mesh_instance.rotation = rot
    parent.add_child(mesh_instance)
    return mesh_instance

func _build_world() -> void:
    var environment_node := WorldEnvironment.new()
    var environment := Environment.new()
    environment.background_mode = Environment.BG_COLOR
    environment.background_color = Color(0.075, 0.09, 0.12)
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = Color(0.55, 0.61, 0.72)
    environment.ambient_light_energy = 0.72
    environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    environment.glow_enabled = true
    environment.glow_intensity = 0.35
    environment.ssao_enabled = true
    environment.ssao_radius = 2.0
    environment.ssao_intensity = 1.4
    environment_node.environment = environment
    add_child(environment_node)

    var concrete := _mat(Color(0.22, 0.24, 0.29))
    concrete.roughness = 0.88
    var dark_metal := _mat(Color(0.075, 0.09, 0.12), 0.78)
    dark_metal.roughness = 0.34
    var wall_panel := _mat(Color(0.31, 0.34, 0.40), 0.22)
    wall_panel.roughness = 0.72
    var red_pipe := _mat(Color(0.72, 0.095, 0.045), 0.42)
    var warm_light := _mat(Color(1.0, 0.82, 0.52), 0.05)
    warm_light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-48, -28, 0)
    sun.light_energy = 1.05
    sun.shadow_enabled = true
    sun.directional_shadow_max_distance = 180.0
    add_child(sun)

    _box(self, "VaultFloor", Vector3(0, -0.35, 0), Vector3(150, 0.7, 150), Color(0.12, 0.15, 0.20))
    for x in range(-74, 75, 2):
        _visual_box(self, "FloorSeamX", Vector3(float(x), 0.012, 0), Vector3(0.018, 0.012, 149.5), dark_metal)
    for z in range(-74, 75, 2):
        _visual_box(self, "FloorSeamZ", Vector3(0, 0.013, float(z)), Vector3(149.5, 0.012, 0.018), dark_metal)

    _box(self, "LeftWall", Vector3(-75, 20, 0), Vector3(0.8, 40, 150), Color(0.25, 0.27, 0.32))
    _box(self, "RightWall", Vector3(75, 20, 0), Vector3(0.8, 40, 150), Color(0.25, 0.27, 0.32))
    _box(self, "BackWall", Vector3(0, 20, -75), Vector3(150, 40, 0.8), Color(0.23, 0.25, 0.30))
    _box(self, "FrontWall", Vector3(0, 20, 75), Vector3(150, 40, 0.8), Color(0.23, 0.25, 0.30))

    for x in range(-73, 74, 4):
        for y in range(3, 39, 4):
            _visual_box(self, "WallPanel", Vector3(float(x), float(y), -74.48), Vector3(3.5, 3.3, 0.12), wall_panel)
            _visual_box(self, "PanelRivet", Vector3(float(x) - 1.35, float(y) - 1.25, -74.38), Vector3(0.16, 0.16, 0.04), dark_metal)
    for side in [-1.0, 1.0]:
        _visual_box(self, "RedSafetyPipe", Vector3(side * 74.45, 8.0, 0), Vector3(0.22, 0.22, 149.0), red_pipe)
        _visual_box(self, "PipeSupport", Vector3(side * 74.35, 7.0, 0), Vector3(0.3, 1.8, 0.3), dark_metal)
        for z in range(-72, 73, 8):
            _visual_box(self, "WallRib", Vector3(side * 74.55, 20.0, float(z)), Vector3(0.22, 38.0, 0.35), dark_metal)

    var neon_cyan := _mat(Color(0.02, 0.82, 0.95), 0.35)
    var neon_magenta := _mat(Color(0.95, 0.08, 0.52), 0.25)
    var neon_lime := _mat(Color(0.62, 0.95, 0.08), 0.2)
    var vivid_gold := _mat(Color(1.0, 0.62, 0.04), 0.35)
    # Full-height stone masonry: staggered blocks with visible mortar joints.
    var stone_a := _mat(Color(0.30, 0.34, 0.40))
    var stone_b := _mat(Color(0.39, 0.42, 0.47))
    var mortar := _mat(Color(0.10, 0.12, 0.16))
    for side in [-1.0, 1.0]:
        for row in range(0, 10):
            for col in range(0, 30):
                var z := -72.5 + float(col) * 4.9 + (2.45 if row % 2 == 1 else 0.0)
                if z > 73.0:
                    continue
                var block_mat: Material = stone_a if (row + col) % 3 != 0 else stone_b
                _visual_box(self, "SideStoneBlock", Vector3(side * 74.48, 2.0 + float(row) * 3.85, z), Vector3(0.20, 3.72, 4.78), block_mat)
        for z in range(-66, 67, 16):
            var panel_material: Material = neon_cyan if int((z + 66) / 16) % 3 == 0 else (neon_magenta if int((z + 66) / 16) % 3 == 1 else neon_lime)
            _visual_box(self, "ColorWallPanel", Vector3(side * 74.20, 18.0, float(z)), Vector3(0.12, 4.8, 7.0), panel_material)
            _visual_box(self, "WallChevronUpper", Vector3(side * 74.05, 20.8, float(z)), Vector3(0.12, 0.18, 5.0), vivid_gold, Vector3(0, 0, deg_to_rad(24)))
            _visual_box(self, "WallChevronLower", Vector3(side * 74.05, 15.2, float(z)), Vector3(0.12, 0.18, 5.0), vivid_gold, Vector3(0, 0, deg_to_rad(-24)))
            var sconce := OmniLight3D.new()
            sconce.position = Vector3(side * 72.9, 18.0, float(z))
            sconce.light_color = Color(0.25, 0.82, 1.0) if panel_material == neon_cyan else (Color(1.0, 0.20, 0.58) if panel_material == neon_magenta else Color(0.65, 1.0, 0.22))
            sconce.light_energy = 2.0
            sconce.omni_range = 12.0
            sconce.shadow_enabled = true
            add_child(sconce)
            _visual_box(self, "WallLampHousing", Vector3(side * 73.85, 18.0, float(z)), Vector3(0.38, 0.8, 1.1), dark_metal)
            _visual_box(self, "WallLampLens", Vector3(side * 73.62, 18.0, float(z)), Vector3(0.12, 0.48, 0.72), panel_material)
    # Back wall receives the same masonry treatment.
    for row in range(0, 10):
        for col in range(0, 30):
            var x := -72.5 + float(col) * 4.9 + (2.45 if row % 2 == 1 else 0.0)
            if x <= 73.0:
                var block_mat: Material = stone_a if (row + col) % 3 != 0 else stone_b
                _visual_box(self, "BackStoneBlock", Vector3(x, 2.0 + float(row) * 3.85, -74.48), Vector3(4.78, 3.72, 0.20), block_mat)

    _box(self, "Ceiling", Vector3(0, 40.15, 0), Vector3(150, 0.5, 150), Color(0.15, 0.17, 0.21))
    for x in range(-70, 71, 10):
        _visual_box(self, "CeilingBeam", Vector3(float(x), 39.75, 0), Vector3(0.3, 0.4, 149.0), dark_metal)
    for z in range(-70, 71, 10):
        _visual_box(self, "CeilingBeam", Vector3(0, 39.75, float(z)), Vector3(149.0, 0.4, 0.3), dark_metal)
    for x in range(-65, 66, 15):
        for z in range(-65, 66, 15):
            _visual_box(self, "CeilingLightPanel", Vector3(float(x), 39.45, float(z)), Vector3(5.5, 0.12, 3.2), warm_light)
            var lamp := OmniLight3D.new()
            lamp.position = Vector3(float(x), 38.7, float(z))
            lamp.light_color = Color(1.0, 0.78, 0.52)
            lamp.light_energy = 1.25
            lamp.omni_range = 22.0
            lamp.shadow_enabled = false
            add_child(lamp)

    var machine_blue := _mat(Color(0.055, 0.16, 0.34), 0.72)
    var machine_yellow := _mat(Color(1.0, 0.62, 0.035), 0.35)
    var glass := StandardMaterial3D.new()
    glass.albedo_color = Color(0.18, 0.55, 0.72, 0.32)
    glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    glass.metallic = 0.25
    glass.roughness = 0.12
    _visual_box(self, "CrusherMain", grinder_position + Vector3(0, 1.05, 0), Vector3(4.3, 2.1, 2.4), machine_blue)
    _visual_box(self, "CrusherYellowFrame", grinder_position + Vector3(0, 2.12, 1.23), Vector3(4.0, 1.55, 0.12), machine_yellow)
    _visual_box(self, "CrusherWindow", grinder_position + Vector3(0, 2.12, 1.31), Vector3(3.55, 1.13, 0.035), glass)
    for i in range(11):
        _visual_cylinder(self, "CrusherRoller", grinder_position + Vector3(-1.55 + float(i) * 0.31, 2.1, 1.39), 0.095, 1.0, dark_metal, Vector3(deg_to_rad(90), 0, 0))
    _visual_box(self, "CrusherMouth", grinder_position + Vector3(0, 1.0, 1.28), Vector3(3.5, 0.24, 0.16), dark_metal)
    _visual_box(self, "CrusherControlPanel", grinder_position + Vector3(0, 0.55, 1.26), Vector3(2.5, 0.24, 0.12), _mat(Color(0.08, 0.75, 0.64), 0.35))
    _visual_box(self, "HazardStripe", grinder_position + Vector3(0, 0.12, 1.24), Vector3(4.0, 0.18, 0.08), machine_yellow)
    var machine_light := OmniLight3D.new()
    machine_light.position = grinder_position + Vector3(0, 3.0, 0.2)
    machine_light.light_color = Color(0.2, 0.75, 1.0)
    machine_light.light_energy = 1.6
    machine_light.omni_range = 6.0
    add_child(machine_light)


func _build_player() -> void:
    player = CharacterBody3D.new()
    player.name = "Player"
    player.position = Vector3(8.5, 0, 10.5)
    add_child(player)
    var collision := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.35
    capsule.height = 1.8
    collision.shape = capsule
    collision.position.y = 0.9
    player.add_child(collision)

    camera = Camera3D.new()
    # First-person camera at natural eye height.
    camera.position = Vector3(0, 1.58, 0)
    camera.rotation = Vector3.ZERO
    camera.current = true
    camera.fov = 82.0
    player.add_child(camera)

    hand_rig = Node3D.new()
    hand_rig.name = "FirstPersonHand"
    hand_rig.visible = true
    hand_rig.position = Vector3(0.48, -0.43, -0.72)
    camera.add_child(hand_rig)
    var skin := _mat(Color(0.70, 0.43, 0.27), 0.0)
    skin.roughness = 0.82
    var sleeve := _mat(Color(0.025, 0.03, 0.045), 0.12)
    var cuff := _mat(Color(0.92, 0.94, 0.98), 0.08)
    var arm := MeshInstance3D.new()
    var arm_mesh := CapsuleMesh.new()
    arm_mesh.radius = 0.13
    arm_mesh.height = 0.72
    arm.mesh = arm_mesh
    arm.material_override = sleeve
    arm.rotation.z = deg_to_rad(-34)
    arm.position = Vector3(0.02, -0.12, 0.08)
    hand_rig.add_child(arm)
    # White bands are attached to the sleeve so the burglar pattern is visible in first person.
    for band_index in range(3):
        var sleeve_band := MeshInstance3D.new()
        var band_mesh := BoxMesh.new()
        band_mesh.size = Vector3(0.245, 0.045, 0.245)
        sleeve_band.mesh = band_mesh
        sleeve_band.material_override = cuff
        sleeve_band.rotation.z = deg_to_rad(-34)
        sleeve_band.position = Vector3(0.02, -0.34 + float(band_index) * 0.18, 0.08)
        hand_rig.add_child(sleeve_band)
    var torso := MeshInstance3D.new()
    var torso_mesh := BoxMesh.new()
    torso_mesh.size = Vector3(0.62, 0.58, 0.24)
    torso.mesh = torso_mesh
    torso.material_override = sleeve
    torso.position = Vector3(-0.08, -0.53, 0.30)
    hand_rig.add_child(torso)
    for stripe_index in range(4):
        var stripe := MeshInstance3D.new()
        var stripe_mesh := BoxMesh.new()
        stripe_mesh.size = Vector3(0.64, 0.045, 0.012)
        stripe.mesh = stripe_mesh
        stripe.material_override = cuff
        stripe.position = Vector3(-0.08, -0.32 - float(stripe_index) * 0.13, 0.17)
        hand_rig.add_child(stripe)
    var cuff_mesh := MeshInstance3D.new()
    var cuff_shape := CylinderMesh.new()
    cuff_shape.top_radius = 0.145
    cuff_shape.bottom_radius = 0.145
    cuff_shape.height = 0.16
    cuff_mesh.mesh = cuff_shape
    cuff_mesh.material_override = cuff
    cuff_mesh.rotation.z = deg_to_rad(-34)
    cuff_mesh.position = Vector3(0.13, -0.30, 0.04)
    hand_rig.add_child(cuff_mesh)
    var palm := MeshInstance3D.new()
    var palm_mesh := SphereMesh.new()
    palm_mesh.radius = 0.17
    palm_mesh.height = 0.24
    palm.mesh = palm_mesh
    palm.material_override = skin
    palm.position = Vector3(0.22, -0.43, -0.02)
    palm.scale = Vector3(1.0, 0.65, 1.35)
    hand_rig.add_child(palm)
    for finger in range(4):
        var finger_mesh := MeshInstance3D.new()
        var finger_shape := CapsuleMesh.new()
        finger_shape.radius = 0.045
        finger_shape.height = 0.22
        finger_mesh.mesh = finger_shape
        finger_mesh.material_override = skin
        finger_mesh.position = Vector3(0.12 + float(finger) * 0.085, -0.48, -0.17)
        finger_mesh.rotation.x = deg_to_rad(-24)
        hand_rig.add_child(finger_mesh)
    _update_held_tool()



func _build_thief_character() -> void:
    # Procedural third-person human silhouette, with a black-and-white striped burglar outfit.
    var black := _mat(Color(0.025, 0.03, 0.045), 0.05)
    var white := _mat(Color(0.92, 0.93, 0.96), 0.05)
    var skin := _mat(Color(0.68, 0.43, 0.29), 0.0)
    var mask := _mat(Color(0.012, 0.015, 0.022), 0.0)
    var boots := _mat(Color(0.018, 0.02, 0.025), 0.35)
    var body := Node3D.new()
    body.name = "ThiefCharacterModel"
    player.add_child(body)
    _visual_box(body, "StripedJacket", Vector3(0, 1.20, 0), Vector3(0.72, 0.78, 0.34), black)
    for stripe_y in range(0, 6):
        var stripe_height := 0.91 + float(stripe_y) * 0.115
        _visual_box(body, "JacketWhiteStripeFront", Vector3(0, stripe_height, -0.176), Vector3(0.73, 0.045, 0.025), white)
        _visual_box(body, "JacketWhiteStripeBack", Vector3(0, stripe_height, 0.176), Vector3(0.73, 0.045, 0.025), white)
    _visual_box(body, "Belt", Vector3(0, 0.78, -0.01), Vector3(0.70, 0.09, 0.37), boots)
    _visual_box(body, "LeftTrouser", Vector3(-0.19, 0.39, 0), Vector3(0.29, 0.70, 0.31), black)
    _visual_box(body, "RightTrouser", Vector3(0.19, 0.39, 0), Vector3(0.29, 0.70, 0.31), black)
    _visual_box(body, "LeftBoot", Vector3(-0.19, 0.07, -0.08), Vector3(0.32, 0.16, 0.48), boots)
    _visual_box(body, "RightBoot", Vector3(0.19, 0.07, -0.08), Vector3(0.32, 0.16, 0.48), boots)
    _visual_cylinder(body, "Neck", Vector3(0, 1.70, 0), 0.12, 0.18, skin)
    var head := MeshInstance3D.new()
    var head_mesh := SphereMesh.new()
    head_mesh.radius = 0.25
    head_mesh.height = 0.52
    head.mesh = head_mesh
    head.material_override = skin
    head.position = Vector3(0, 1.96, 0)
    body.add_child(head)
    _visual_box(body, "BlackBurglarMask", Vector3(0, 2.00, -0.205), Vector3(0.43, 0.16, 0.08), mask)
    _visual_box(body, "MaskEyeLeft", Vector3(-0.105, 2.02, -0.252), Vector3(0.055, 0.035, 0.018), white)
    _visual_box(body, "MaskEyeRight", Vector3(0.105, 2.02, -0.252), Vector3(0.055, 0.035, 0.018), white)
    _visual_box(body, "BlackCap", Vector3(0, 2.22, 0.015), Vector3(0.52, 0.12, 0.48), black)
    for side in [-1.0, 1.0]:
        var upper := MeshInstance3D.new()
        var upper_mesh := CapsuleMesh.new()
        upper_mesh.radius = 0.115
        upper_mesh.height = 0.62
        upper.mesh = upper_mesh
        upper.material_override = black
        upper.position = Vector3(side * 0.43, 1.29, 0)
        upper.rotation.z = deg_to_rad(-side * 12.0)
        body.add_child(upper)
        var lower := MeshInstance3D.new()
        var lower_mesh := CapsuleMesh.new()
        lower_mesh.radius = 0.085
        lower_mesh.height = 0.52
        lower.mesh = lower_mesh
        lower.material_override = black
        lower.position = Vector3(side * 0.48, 0.84, -0.01)
        lower.rotation.z = deg_to_rad(-side * 8.0)
        body.add_child(lower)
        _visual_cylinder(body, "WhiteGloveCuff", Vector3(side * 0.49, 0.59, -0.01), 0.09, 0.12, white)
        var glove := MeshInstance3D.new()
        var glove_mesh := SphereMesh.new()
        glove_mesh.radius = 0.10
        glove_mesh.height = 0.18
        glove.mesh = glove_mesh
        glove.material_override = black
        glove.position = Vector3(side * 0.49, 0.48, -0.03)
        body.add_child(glove)


func _play_reach_animation() -> void:
    if hand_rig == null:
        return
    if reach_tween and reach_tween.is_running():
        reach_tween.kill()
    hand_rig.position = Vector3(0.48, -0.43, -0.72)
    hand_rig.rotation = Vector3.ZERO
    reach_tween = create_tween()
    reach_tween.tween_property(hand_rig, "position", Vector3(0.30, -0.72, -1.02), 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
    reach_tween.parallel().tween_property(hand_rig, "rotation_degrees", Vector3(-24, -8, -14), 0.18)
    reach_tween.tween_interval(0.06)
    reach_tween.tween_property(hand_rig, "position", Vector3(0.48, -0.43, -0.72), 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
    reach_tween.parallel().tween_property(hand_rig, "rotation", Vector3.ZERO, 0.24)


func _held_cylinder(parent: Node3D, node_name: String, pos: Vector3, radius: float, height: float, material: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
    var item := MeshInstance3D.new()
    item.name = node_name
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius
    mesh.bottom_radius = radius
    mesh.height = height
    mesh.radial_segments = 32
    item.mesh = mesh
    item.material_override = material
    item.position = pos
    item.rotation = rot
    parent.add_child(item)
    return item

func _held_box(parent: Node3D, node_name: String, pos: Vector3, size: Vector3, material: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
    var item := MeshInstance3D.new()
    item.name = node_name
    var mesh := BoxMesh.new()
    mesh.size = size
    item.mesh = mesh
    item.material_override = material
    item.position = pos
    item.rotation = rot
    parent.add_child(item)
    return item

func _update_held_tool() -> void:
    if camera == null:
        return
    if held_tool_root != null:
        held_tool_root.queue_free()
    held_tool_root = Node3D.new()
    held_tool_root.name = "HeldEquipment"
    held_tool_root.position = Vector3(0.52, -0.43, -0.88)
    held_tool_root.rotation_degrees = Vector3(-8, -12, -8)
    camera.add_child(held_tool_root)

    var metal := _mat(Color(0.42, 0.48, 0.54), 0.82)
    metal.roughness = 0.28
    var wood := _mat(Color(0.30, 0.16, 0.075), 0.05)
    var plastic := _mat(Color(0.08, 0.11, 0.14), 0.12)
    var yellow := _mat(Color(0.95, 0.58, 0.08), 0.35)
    var bristle := _mat(Color(0.78, 0.67, 0.43), 0.0)

    match active_tool:
        0:
            var glove := MeshInstance3D.new()
            var glove_mesh := SphereMesh.new()
            glove_mesh.radius = 0.16
            glove_mesh.height = 0.24
            glove.mesh = glove_mesh
            glove.material_override = _mat(Color(0.72, 0.43, 0.27))
            glove.position = Vector3(0.0, -0.03, 0.0)
            held_tool_root.add_child(glove)
        1:
            _held_cylinder(held_tool_root, "BucketBody", Vector3(0, -0.05, 0), 0.19, 0.34, yellow, Vector3(deg_to_rad(90), 0, 0))
            _held_cylinder(held_tool_root, "BucketRim", Vector3(0, 0.12, 0), 0.205, 0.035, metal, Vector3(deg_to_rad(90), 0, 0))
            _held_cylinder(held_tool_root, "BucketHandle", Vector3(0, 0.23, 0.02), 0.018, 0.34, metal, Vector3(deg_to_rad(90), 0, 0))
        2:
            _held_cylinder(held_tool_root, "ShovelHandle", Vector3(0, -0.05, 0), 0.035, 0.78, wood, Vector3(deg_to_rad(18), 0, deg_to_rad(-12)))
            _held_cylinder(held_tool_root, "ShovelGrip", Vector3(0.02, 0.32, 0.08), 0.055, 0.20, plastic, Vector3(deg_to_rad(18), 0, deg_to_rad(-12)))
            _held_box(held_tool_root, "ShovelBlade", Vector3(-0.02, -0.43, -0.04), Vector3(0.34, 0.26, 0.045), metal, Vector3(deg_to_rad(-12), 0, deg_to_rad(-8)))
        3:
            _held_box(held_tool_root, "VacuumMotor", Vector3(0.0, -0.10, 0.02), Vector3(0.34, 0.42, 0.28), yellow)
            _held_cylinder(held_tool_root, "VacuumMotorCap", Vector3(0.0, 0.13, 0.02), 0.16, 0.08, metal)
            _held_cylinder(held_tool_root, "VacuumHandle", Vector3(0.0, 0.30, 0.02), 0.035, 0.30, plastic)
            _held_cylinder(held_tool_root, "VacuumTube", Vector3(-0.05, -0.38, -0.10), 0.025, 0.72, metal, Vector3(deg_to_rad(20), 0, deg_to_rad(-10)))
            _held_box(held_tool_root, "VacuumNozzle", Vector3(-0.12, -0.68, -0.28), Vector3(0.48, 0.10, 0.22), plastic)
            _held_box(held_tool_root, "VacuumLight", Vector3(-0.12, -0.62, -0.17), Vector3(0.28, 0.025, 0.025), _mat(Color(0.12, 0.85, 1.0), 0.1))

func _physics_process(delta: float) -> void:
    if player == null:
        return
    var input_dir := Vector2(
        Input.get_action_strength("right") - Input.get_action_strength("left"),
        Input.get_action_strength("backward") - Input.get_action_strength("forward")
    )
    var direction := (player.transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
    var speed := 6.0 if not Input.is_action_pressed("sprint") else 9.0
    player.velocity.x = direction.x * speed
    player.velocity.z = direction.z * speed
    if not player.is_on_floor():
        player.velocity.y -= 22.0 * delta
    elif Input.is_action_just_pressed("jump"):
        player.velocity.y = 7.0
    if Time.get_ticks_msec() / 1000.0 < flight_until:
        player.velocity.y = maxf(player.velocity.y, 2.5)
    player.move_and_slide()

func _process(_delta: float) -> void:
    if Input.is_action_just_pressed("interact"):
        _deposit_money()
    if Input.is_action_just_pressed("shop"):
        _toggle_shop()
    for i in range(4):
        if Input.is_action_just_pressed("tool_" + str(i + 1)):
            _select_tool(i)
    var now := Time.get_ticks_msec() / 1000.0
    if drone_count > 0 and now >= next_drone_tick:
        var earned := mini(drone_count * 25000, vault_cash)
        wallet += earned
        vault_cash -= earned
        next_drone_tick = now + 4.0
        if earned > 0:
            _log("Drone kazancı: $" + _money(earned))
    _animate_drones(now)
    if active_tool == 3 and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
        _vacuum_pull(_delta)
    _refresh_hud()

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        player.rotate_y(-event.relative.x * MOUSE_SENS)
        camera.rotate_x(-event.relative.y * MOUSE_SENS)
        camera.rotation.x = clampf(camera.rotation.x, deg_to_rad(-85), deg_to_rad(85))
    elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
        if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
            _play_reach_animation()
            _try_collect()
    elif event is InputEventKey and event.pressed and not event.echo:
        if event.keycode == KEY_ESCAPE:
            Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        elif event.keycode == KEY_F2:
            Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED


func _spawn_initial_cash() -> void:
    randomize()
    # Place bundles in a low compact pile; rigid-body physics settles them naturally.
    for i in range(190):
        var column := i % 16
        var row := int(i / 16)
        var x := -8.0 + float(column) * 0.82 + randf_range(-0.12, 0.12)
        var z := -6.0 + float(row) * 0.82 + randf_range(-0.12, 0.12)
        var y := 0.38 + float(row % 3) * 0.16 + randf_range(0.0, 0.06)
        _spawn_bundle(Vector3(x, y, z), BUNDLE_VALUE)

func _spawn_bundle(pos: Vector3, amount: int) -> void:
    var body := RigidBody3D.new()
    body.name = "CashBundle"
    body.position = pos
    body.rotation.y = randf_range(-PI, PI)
    body.rotation.z = randf_range(-0.10, 0.10)
    body.mass = 0.18
    body.gravity_scale = 1.0
    body.linear_damp = 1.8
    body.angular_damp = 3.0
    body.collision_layer = 2
    body.collision_mask = 1 | 2
    body.can_sleep = true
    body.set_meta("cash_amount", amount)
    body.add_to_group("money_bundles")
    var physics_material := PhysicsMaterial.new()
    physics_material.friction = 0.92
    physics_material.bounce = 0.02
    body.physics_material_override = physics_material
    add_child(body)

    var bill_green := _mat(Color(0.19, 0.52, 0.22), 0.0)
    bill_green.roughness = 0.92
    var bill_edge := _mat(Color(0.72, 0.78, 0.53), 0.0)
    var band_mat := _mat(Color(0.86, 0.72, 0.34), 0.22)
    var bundle := MeshInstance3D.new()
    var bundle_mesh := BoxMesh.new()
    bundle_mesh.size = Vector3(0.62, 0.15, 0.34)
    bundle.mesh = bundle_mesh
    bundle.material_override = bill_green
    body.add_child(bundle)
    for layer in range(3):
        var paper_line := MeshInstance3D.new()
        var line_mesh := BoxMesh.new()
        line_mesh.size = Vector3(0.625, 0.012, 0.345)
        paper_line.mesh = line_mesh
        paper_line.material_override = bill_edge
        paper_line.position.y = -0.055 + float(layer) * 0.052
        body.add_child(paper_line)
    var band := MeshInstance3D.new()
    var band_mesh := BoxMesh.new()
    band_mesh.size = Vector3(0.12, 0.158, 0.352)
    band.mesh = band_mesh
    band.material_override = band_mat
    body.add_child(band)
    var emblem := MeshInstance3D.new()
    var emblem_mesh := CylinderMesh.new()
    emblem_mesh.top_radius = 0.055
    emblem_mesh.bottom_radius = 0.055
    emblem_mesh.height = 0.008
    emblem.mesh = emblem_mesh
    emblem.material_override = bill_edge
    emblem.position = Vector3(0, 0.079, 0)
    emblem.rotation.x = deg_to_rad(90)
    body.add_child(emblem)

    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = Vector3(0.68, 0.22, 0.39)
    collision.shape = shape
    body.add_child(collision)

func _try_collect() -> void:
    if active_tool == 3:
        _vacuum_pull(0.18)
        return
    var max_range := 2.0 if active_tool == 1 else (3.0 if active_tool == 2 else 2.2)
    var max_items := 2 if active_tool == 1 else (4 if active_tool == 2 else 1)
    var forward := -camera.global_transform.basis.z
    var candidates: Array[Node] = []
    for item in get_tree().get_nodes_in_group("money_bundles"):
        if not is_instance_valid(item):
            continue
        var offset: Vector3 = item.global_position - camera.global_position
        var distance := offset.length()
        if distance > max_range:
            continue
        if distance > 0.1 and forward.dot(offset.normalized()) < 0.25:
            continue
        candidates.append(item)
    candidates.sort_custom(func(a: Node, b: Node) -> bool:
        return camera.global_position.distance_squared_to(a.global_position) < camera.global_position.distance_squared_to(b.global_position)
    )
    var collected := 0
    var total := 0
    for item in candidates:
        if collected >= max_items:
            break
        var value := int(item.get_meta("cash_amount"))
        if _collect_bundle(item):
            collected += 1
            total += value
    if collected > 0:
        _log(TOOL_NAMES[active_tool] + " ile $" + _money(total) + " topladın.")
    else:
        _set_status("Para yığınına yaklaş ve sol tıkla.")


func _collect_bundle(item: Node) -> bool:
    if not is_instance_valid(item) or not item.has_meta("cash_amount"):
        return false
    var amount := int(item.get_meta("cash_amount"))
    if carried + amount > _capacity():
        _set_status("Taşıma kapasitesi doldu! Öğütücüye para götür.")
        return false
    carried += amount
    vault_cash = maxi(0, vault_cash - amount)
    item.queue_free()
    return true

func _vacuum_pull(delta: float) -> void:
    vacuum_pull_timer -= delta
    var forward := -camera.global_transform.basis.z
    var collected_value := 0
    for item in get_tree().get_nodes_in_group("money_bundles"):
        if not is_instance_valid(item) or not item is RigidBody3D:
            continue
        var offset: Vector3 = camera.global_position - item.global_position
        var distance := offset.length()
        if distance > 6.0 or distance < 0.05:
            continue
        var toward_player := offset.normalized()
        if forward.dot(-toward_player) < 0.35:
            continue
        if distance < 1.25:
            var value := int(item.get_meta("cash_amount"))
            if _collect_bundle(item):
                collected_value += value
            if carried >= _capacity():
                _set_status("Süpürge haznesi doldu! Öğütücüye boşalt.")
                return
        else:
            var body := item as RigidBody3D
            body.sleeping = false
            body.apply_central_force(toward_player * 22.0 * body.mass)
    if collected_value > 0:
        _log("Elektrikli süpürge $" + _money(collected_value) + " değerinde para çekti.")


func _deposit_money() -> void:
    if player.global_position.distance_to(grinder_position) > 4.5:
        _set_status("Para boşaltmak için öğütücünün yanına git.")
        return
    if Time.get_ticks_msec() / 1000.0 < grinder_lock_until:
        _set_status("Öğütücü geçici olarak kilitli!")
        return
    if carried <= 0:
        _set_status("Öğütücüye götürecek paran yok.")
        return
    wallet += carried
    _log("Öğütücü $" + _money(carried) + " kazandırdı.")
    carried = 0

func _capacity() -> int:
    return TOOL_CAPACITY[active_tool] * bag_level


func _select_tool(level: int) -> void:
    if level > tool_level:
        _set_status("Bu aleti almak için mağazayı aç (TAB).")
        return
    active_tool = level
    _update_held_tool()
    _set_status("Aktif alet: " + TOOL_NAMES[level])


func _buy_tool() -> void:
    if tool_level >= 3:
        _set_status("Bütün aletler açıldı.")
        return
    var next := tool_level + 1
    var cost: int = int(TOOL_COST[next])
    if wallet < cost:
        _set_status("Yeterli paran yok.")
        return
    wallet -= cost
    tool_level = next
    active_tool = next
    _update_held_tool()
    _log(TOOL_NAMES[next] + " satın alındı. Yeni ekipman elinde!")

func _upgrade_bag() -> void:
    var cost := 100000 * bag_level
    if wallet < cost:
        _set_status("Çanta yükseltmesi için paran yetersiz.")
        return
    wallet -= cost
    bag_level += 1
    _log("Çanta kapasitesi artırıldı.")

func _gift_add_cash(amount: int, username: String = "İzleyici") -> void:
    var value := maxi(0, amount)
    vault_cash += value
    var count := mini(40, int(ceil(float(value) / BUNDLE_VALUE)))
    for i in range(count):
        _spawn_bundle(Vector3(player.global_position.x + randf_range(-4, 4), 0.13, player.global_position.z + randf_range(-4, 4)), BUNDLE_VALUE)
    _log(username + " kasaya $" + _money(value) + " ekledi.")

func _gift_remove_cash(amount: int, username: String = "İzleyici") -> void:
    var remaining := maxi(0, amount)
    for bundle in get_tree().get_nodes_in_group("money_bundles"):
        if remaining <= 0:
            break
        remaining -= int(bundle.get_meta("cash_amount"))
        bundle.queue_free()
    vault_cash = maxi(0, vault_cash - amount)
    _log(username + " kasadan para sildi.")

func _gift_avalanche(count: int, username: String = "İzleyici") -> void:
    var total := clampi(count, 1, 30)
    vault_cash += total * BUNDLE_VALUE
    for i in range(total):
        _spawn_bundle(Vector3(player.global_position.x + randf_range(-3, 3), 0.13, player.global_position.z + randf_range(-3, 3)), BUNDLE_VALUE)
    _log(username + " para çığı gönderdi!")

func _gift_drone_add(username: String = "İzleyici") -> void:
    drone_count += 1
    var drone := Node3D.new()
    add_child(drone)
    var mesh := MeshInstance3D.new()
    var shape := BoxMesh.new()
    shape.size = Vector3(0.55, 0.2, 0.55)
    mesh.mesh = shape
    mesh.material_override = _mat(Color(0.9, 0.7, 0.15), 0.5)
    drone.add_child(mesh)
    drone_nodes.append(drone)
    _log(username + " drone gönderdi!")

func _gift_drone_remove(username: String = "İzleyici") -> void:
    if drone_count <= 0:
        return
    drone_count -= 1
    if not drone_nodes.is_empty():
        drone_nodes.pop_back().queue_free()
    _log(username + " bir drone kaldırdı.")

func _animate_drones(now: float) -> void:
    for i in range(drone_nodes.size()):
        var angle := now * 1.5 + float(i) * 1.2
        drone_nodes[i].global_position = player.global_position + Vector3(cos(angle) * 2.0, 2.2 + sin(now * 2.0 + i) * 0.25, sin(angle) * 2.0)


func _gift_tool_up(count: int, username: String = "İzleyici") -> void:
    tool_level = mini(3, tool_level + count)
    active_tool = tool_level
    _update_held_tool()
    _log(username + " alet seviyeni yükseltti.")


func _gift_tool_down(count: int, username: String = "İzleyici") -> void:
    active_tool = maxi(0, active_tool - count)
    _update_held_tool()
    _log(username + " alet seviyeni düşürdü.")

func _gift_bag(amount: int, username: String = "İzleyici") -> void:
    bag_level = maxi(1, bag_level + amount)
    _log(username + " çanta kapasiteni değiştirdi.")

func _gift_wallet(amount: int, username: String = "İzleyici") -> void:
    wallet += amount
    _log(username + " cüzdanına $" + _money(amount) + " gönderdi.")

func _gift_flight(seconds: float, username: String = "İzleyici") -> void:
    flight_until = maxf(flight_until, Time.get_ticks_msec() / 1000.0 + seconds)
    _log(username + " uçuş gücü verdi!")

func _gift_throw(strength: float, username: String = "İzleyici") -> void:
    player.velocity.y = 12.0 * strength
    _log(username + " seni havaya fırlattı!")

func _gift_grinder_lock(seconds: float, username: String = "İzleyici") -> void:
    grinder_lock_until = maxf(grinder_lock_until, Time.get_ticks_msec() / 1000.0 + seconds)
    _log(username + " öğütücüyü kilitledi!")

func apply_live_event(event: Dictionary) -> void:
    var username := str(event.get("username", "İzleyici"))
    var action := str(event.get("action", ""))
    var amount := int(event.get("amount", 1000000))
    var count := int(event.get("count", 1))
    var seconds := float(event.get("seconds", 10))
    match action:
        "cash_add": _gift_add_cash(amount, username)
        "cash_remove": _gift_remove_cash(amount, username)
        "avalanche": _gift_avalanche(count, username)
        "drone_add": _gift_drone_add(username)
        "drone_remove": _gift_drone_remove(username)
        "tool_up": _gift_tool_up(count, username)
        "tool_down": _gift_tool_down(count, username)
        "bag_up": _gift_bag(count, username)
        "wallet_add": _gift_wallet(amount, username)
        "flight": _gift_flight(seconds, username)
        "throw": _gift_throw(float(event.get("strength", 1.0)), username)
        "grinder_lock": _gift_grinder_lock(seconds, username)
        "reset": _reset_game()


func _reset_game() -> void:
    for bundle in get_tree().get_nodes_in_group("money_bundles"):
        bundle.queue_free()
    for drone in drone_nodes:
        drone.queue_free()
    drone_nodes.clear()
    drone_count = 0
    wallet = 0
    carried = 0
    vault_cash = START_CASH
    tool_level = 0
    active_tool = 0
    bag_level = 1
    _update_held_tool()
    _spawn_initial_cash()
    player.global_position = Vector3(0, 0, 11)
    player.velocity = Vector3.ZERO
    _log("Oyun sıfırlandı.")

func _build_hud() -> void:
    hud = CanvasLayer.new()
    add_child(hud)
    var root := Control.new()
    root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    root.mouse_filter = Control.MOUSE_FILTER_IGNORE
    hud.add_child(root)
    var panel := Panel.new()
    panel.position = Vector2(18, 18)
    panel.size = Vector2(390, 175)
    root.add_child(panel)
    wallet_label = _label(panel, "", Vector2(15, 12), Vector2(360, 30), 22)
    vault_label = _label(panel, "", Vector2(15, 48), Vector2(360, 28), 19)
    carried_label = _label(panel, "", Vector2(15, 82), Vector2(360, 28), 18)
    tool_label = _label(panel, "", Vector2(15, 118), Vector2(360, 28), 18)
    _label(root, "TEST HEDİYELERİ", Vector2(1030, 8), Vector2(220, 25), 16)
    _button(root, "KASAYA +1M", Vector2(1030, 38), func(): _gift_add_cash(1000000, "TEST"))
    _button(root, "PARA ÇIĞI", Vector2(1030, 84), func(): _gift_avalanche(6, "TEST"))
    _button(root, "DRONE", Vector2(1030, 130), func(): _gift_drone_add("TEST"))
    _button(root, "ALET YÜKSELT", Vector2(1030, 176), func(): _gift_tool_up(1, "TEST"))
    _button(root, "UÇUŞ VER", Vector2(1030, 222), func(): _gift_flight(8, "TEST"))
    _button(root, "FIRLAT", Vector2(1030, 268), func(): _gift_throw(1.5, "TEST"))
    _button(root, "ÖĞÜTÜCÜ KİLİT", Vector2(1030, 314), func(): _gift_grinder_lock(10, "TEST"))
    _button(root, "SIFIRLA", Vector2(1030, 360), func(): _reset_game())
    log_label = _label(root, "", Vector2(24, 520), Vector2(650, 110), 15)
    status_label = _label(root, "", Vector2(24, 635), Vector2(900, 32), 18)
    _label(root, "WASD: Hareket | Fare: Bakış | Sol tık: Topla | E: Öğütücü | TAB: Mağaza | F2: Fare", Vector2(24, 680), Vector2(950, 25), 14)
    shop_panel = Panel.new()
    shop_panel.position = Vector2(420, 205)
    shop_panel.size = Vector2(440, 270)
    shop_panel.visible = false
    root.add_child(shop_panel)
    _label(shop_panel, "EKİPMAN MAĞAZASI", Vector2(18, 12), Vector2(380, 35), 23)
    shop_info = _label(shop_panel, "", Vector2(18, 52), Vector2(380, 55), 17)
    _button(shop_panel, "SONRAKİ ALETİ SATIN AL", Vector2(18, 118), _buy_tool, Vector2(390, 40))
    _button(shop_panel, "ÇANTAYI BÜYÜT", Vector2(18, 164), _upgrade_bag, Vector2(390, 40))
    _button(shop_panel, "KAPAT", Vector2(18, 210), _toggle_shop, Vector2(390, 40))

func _label(parent: Control, text_value: String, pos: Vector2, dimensions: Vector2, font_size: int) -> Label:
    var label := Label.new()
    label.text = text_value
    label.position = pos
    label.size = dimensions
    label.add_theme_font_size_override("font_size", font_size)
    parent.add_child(label)
    return label

func _button(parent: Control, text_value: String, pos: Vector2, callback: Callable, dimensions: Vector2 = Vector2(220, 40)) -> Button:
    var button := Button.new()
    button.text = text_value
    button.position = pos
    button.size = dimensions
    button.pressed.connect(callback)
    parent.add_child(button)
    return button

func _toggle_shop() -> void:
    shop_panel.visible = not shop_panel.visible
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if shop_panel.visible else Input.MOUSE_MODE_CAPTURED

func _refresh_hud() -> void:
    if wallet_label == null:
        return
    wallet_label.text = "CÜZDAN: $" + _money(wallet)
    vault_label.text = "KASADA: $" + _money(vault_cash)
    carried_label.text = "TAŞINAN: $" + _money(carried) + " / $" + _money(_capacity())
    tool_label.text = "ALET: " + TOOL_NAMES[active_tool] + " | DRONE: " + str(drone_count)
    status_label.text = status_message
    log_label.text = "\n".join(logs)
    shop_info.text = "Cüzdan: $" + _money(wallet) + "\nAlet: " + TOOL_NAMES[active_tool] + "\nÇanta: $" + _money(_capacity())

func _money(value: int) -> String:
    var s := str(value)
    var out := ""
    for i in range(s.length()):
        out += s.substr(i, 1)
        var remaining := s.length() - i - 1
        if remaining > 0 and remaining % 3 == 0:
            out += "."
    return out

func _set_status(message: String) -> void:
    status_message = message

func _log(message: String) -> void:
    logs.push_front(message)
    if logs.size() > 5:
        logs.resize(5)
    _set_status(message)
    _refresh_hud()
