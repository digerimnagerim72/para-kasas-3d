extends Node3D

const START_CASH := 8000000
const BUNDLE_VALUE := 100000
const TOOL_NAMES := ["El", "Kova", "Kürek", "Süpürge"]
const TOOL_CAPACITY := [100000, 250000, 500000, 1000000]
const TOOL_COST := [0, 80000, 300000, 900000]

var player: CharacterBody3D
var camera: Camera3D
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

func _build_world() -> void:
    var light := DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-50, -25, 0)
    light.light_energy = 1.15
    light.shadow_enabled = true
    add_child(light)
    var fill := OmniLight3D.new()
    fill.position = Vector3(0, 5, -8)
    fill.light_energy = 2.0
    fill.omni_range = 22.0
    add_child(fill)
    _box(self, "Floor", Vector3(0, -0.3, 0), Vector3(30, 0.6, 30), Color(0.12, 0.14, 0.17))
    _box(self, "LeftWall", Vector3(-15, 4, 0), Vector3(0.5, 8, 30), Color(0.22, 0.24, 0.28))
    _box(self, "RightWall", Vector3(15, 4, 0), Vector3(0.5, 8, 30), Color(0.22, 0.24, 0.28))
    _box(self, "BackWall", Vector3(0, 4, -15), Vector3(30, 8, 0.5), Color(0.19, 0.21, 0.25))
    _box(self, "FrontWall", Vector3(0, 4, 15), Vector3(30, 8, 0.5), Color(0.19, 0.21, 0.25))
    _box(self, "GrinderBody", grinder_position + Vector3(0, 0.7, 0), Vector3(3.4, 1.4, 2.2), Color(0.65, 0.12, 0.08))
    _box(self, "GrinderMouth", grinder_position + Vector3(0, 1.5, 0), Vector3(2.5, 0.25, 1.6), Color(0.035, 0.04, 0.05))
    var grinder_light := OmniLight3D.new()
    grinder_light.position = grinder_position + Vector3(0, 2.3, 0)
    grinder_light.light_color = Color(1.0, 0.18, 0.06)
    grinder_light.light_energy = 1.8
    grinder_light.omni_range = 5.0
    add_child(grinder_light)

func _build_player() -> void:
    player = CharacterBody3D.new()
    player.name = "Player"
    player.position = Vector3(0, 0, 11)
    add_child(player)
    var collision := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.35
    capsule.height = 1.8
    collision.shape = capsule
    collision.position.y = 0.9
    player.add_child(collision)
    camera = Camera3D.new()
    camera.position = Vector3(0, 1.55, 0)
    camera.current = true
    player.add_child(camera)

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
    _refresh_hud()

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        player.rotate_y(-event.relative.x * MOUSE_SENS)
        camera.rotate_x(-event.relative.y * MOUSE_SENS)
        camera.rotation.x = clampf(camera.rotation.x, deg_to_rad(-85), deg_to_rad(85))
    elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
        if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
            _try_collect()
    elif event is InputEventKey and event.pressed and not event.echo:
        if event.keycode == KEY_ESCAPE:
            Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        elif event.keycode == KEY_F2:
            Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED

func _spawn_initial_cash() -> void:
    for i in range(80):
        var col := i % 8
        var row := int(i / 8)
        _spawn_bundle(Vector3(-8.4 + col * 2.4, 0.13, -8.0 + row * 1.8), BUNDLE_VALUE)

func _spawn_bundle(pos: Vector3, amount: int) -> void:
    var body := StaticBody3D.new()
    body.name = "CashBundle"
    body.position = pos
    body.collision_layer = 2
    body.collision_mask = 0
    body.set_meta("cash_amount", amount)
    body.add_to_group("money_bundles")
    add_child(body)
    var mesh := MeshInstance3D.new()
    var box_mesh := BoxMesh.new()
    box_mesh.size = Vector3(0.65, 0.22, 0.42)
    mesh.mesh = box_mesh
    mesh.material_override = _mat(Color(0.04, 0.48, 0.20))
    body.add_child(mesh)
    var band := MeshInstance3D.new()
    var band_mesh := BoxMesh.new()
    band_mesh.size = Vector3(0.67, 0.05, 0.08)
    band.mesh = band_mesh
    band.position.y = 0.04
    band.material_override = _mat(Color(0.95, 0.72, 0.2), 0.35)
    body.add_child(band)
    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = Vector3(0.75, 0.35, 0.52)
    collision.shape = shape
    body.add_child(collision)

func _try_collect() -> void:
    var start := camera.global_position
    var finish := start - camera.global_transform.basis.z * 7.0
    var query := PhysicsRayQueryParameters3D.create(start, finish)
    query.exclude = [player.get_rid()]
    query.collision_mask = 2
    var hit := get_world_3d().direct_space_state.intersect_ray(query)
    if hit.is_empty():
        return
    var obj: Object = hit["collider"]
    if not obj is StaticBody3D or not obj.has_meta("cash_amount"):
        return
    var amount := int(obj.get_meta("cash_amount"))
    if carried + amount > _capacity():
        _set_status("Çantan dolu! Öğütücüye para taşı.")
        return
    carried += amount
    vault_cash = maxi(0, vault_cash - amount)
    obj.queue_free()
    _log("$" + _money(amount) + " topladın.")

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
    _set_status("Aktif alet: " + TOOL_NAMES[level])

func _buy_tool() -> void:
    if tool_level >= 3:
        _set_status("Bütün aletler açıldı.")
        return
    var next := tool_level + 1
    var cost := TOOL_COST[next]
    if wallet < cost:
        _set_status("Yeterli paran yok.")
        return
    wallet -= cost
    tool_level = next
    active_tool = next
    _log(TOOL_NAMES[next] + " satın alındı.")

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
    _log(username + " alet seviyeni yükseltti.")

func _gift_tool_down(count: int, username: String = "İzleyici") -> void:
    active_tool = maxi(0, active_tool - count)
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
