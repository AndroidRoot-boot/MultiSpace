extends Node3D

const STORE = preload("res://scripts/world_store.gd")
const UNIT := 2.0

var world_root: Node3D
var player: CharacterBody3D
var camera: Camera3D
var ui: CanvasLayer
var move_axis := Vector2.ZERO
var yaw := 0.0
var pitch := -0.12
var category := "Избранные миры"
var world_mode := "Выживание"

func _ready() -> void:
    STORE.ensure_dirs()
    world_root = Node3D.new()
    add_child(world_root)
    show_menu()

func clear_ui() -> void:
    if is_instance_valid(ui):
        ui.queue_free()
    ui = CanvasLayer.new()
    add_child(ui)

func show_menu() -> void:
    player = null
    clear_ui()
    var root := Control.new()
    root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    ui.add_child(root)
    var bg := ColorRect.new()
    bg.color = Color("#192d3e")
    bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    root.add_child(bg)

    var title := Label.new()
    title.text = "MultiSpace"
    title.position = Vector2(34, 24)
    title.add_theme_font_size_override("font_size", 42)
    root.add_child(title)

    var tabs := HBoxContainer.new()
    tabs.position = Vector2(34, 104)
    tabs.add_theme_constant_override("separation", 8)
    root.add_child(tabs)
    for name in ["Избранные миры", "Публичные", "Глобальные", "Сервера владельца"]:
        var tab := Button.new()
        tab.text = name
        tab.custom_minimum_size = Vector2(210, 54)
        tab.pressed.connect(_set_category.bind(name))
        tabs.add_child(tab)

    var panel := PanelContainer.new()
    panel.position = Vector2(34, 180)
    panel.size = Vector2(1190, 420)
    root.add_child(panel)
    var list := VBoxContainer.new()
    list.add_theme_constant_override("separation", 12)
    panel.add_child(list)
    var heading := Label.new()
    heading.text = category
    heading.add_theme_font_size_override("font_size", 26)
    list.add_child(heading)

    if category == "Избранные миры":
        var saved := STORE.load_worlds()
        if saved.is_empty():
            var empty := Label.new()
            empty.text = "Пока нет миров. Нажми «Новый мир», чтобы создать первый."
            list.add_child(empty)
        for data in saved:
            var row := HBoxContainer.new()
            var label := Label.new()
            label.text = "%s  •  %s" % [data.get("name", "Мир"), data.get("mode", "Выживание")]
            label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
            row.add_child(label)
            var play := Button.new()
            play.text = "Играть"
            play.pressed.connect(start_world.bind(data))
            row.add_child(play)
            list.add_child(row)
    else:
        var info := Label.new()
        info.text = "Сетевой каталог ещё не подключён. Здесь будут настоящие серверы после создания серверной части."
        info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        list.add_child(info)

    var create := Button.new()
    create.text = "＋ Новый мир"
    create.position = Vector2(34, 630)
    create.custom_minimum_size = Vector2(220, 56)
    create.pressed.connect(create_world_dialog)
    root.add_child(create)

func _set_category(value: String) -> void:
    category = value
    show_menu()

func create_world_dialog() -> void:
    var dialog := ConfirmationDialog.new()
    dialog.title = "Создать мир"
    dialog.ok_button_text = "Создать"
    var fields := VBoxContainer.new()
    var name := LineEdit.new()
    name.text = "Мой мир"
    name.placeholder_text = "Название мира"
    fields.add_child(name)
    var mode := OptionButton.new()
    mode.add_item("Выживание")
    mode.add_item("Творческий")
    fields.add_child(mode)
    dialog.add_child(fields)
    ui.add_child(dialog)
    dialog.confirmed.connect(func():
        var chosen := "Творческий" if mode.selected == 1 else "Выживание"
        start_world(STORE.create_world(name.text.strip_edges(), chosen))
    )
    dialog.popup_centered(Vector2i(430, 220))

func start_world(data: Dictionary) -> void:
    world_mode = str(data.get("mode", "Выживание"))
    clear_ui()
    for child in world_root.get_children():
        child.queue_free()
    make_world()
    make_player()
    make_game_hud()

func mat(color: Color) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = 1.0
    return material

func add_block(cell: Vector3, material: Material) -> void:
    var body := StaticBody3D.new()
    body.position = cell * UNIT
    var mesh := MeshInstance3D.new()
    var cube := BoxMesh.new()
    cube.size = Vector3.ONE * UNIT
    mesh.mesh = cube
    mesh.material_override = material
    body.add_child(mesh)
    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = cube.size
    collision.shape = shape
    body.add_child(collision)
    world_root.add_child(body)

func make_world() -> void:
    var grass := mat(Color("#79ad50"))
    var soil := mat(Color("#96704d"))
    var stone := mat(Color("#858d91"))
    var trunk := mat(Color("#a87948"))
    var leaves := mat(Color("#39965b"))
    for x in range(-10, 11):
        for z in range(-10, 11):
            add_block(Vector3(x, -1, z), grass if (x + z) % 5 != 0 else soil)
    for tree in [Vector2i(-5, -4), Vector2i(5, 5), Vector2i(-7, 6)]:
        for y in range(3):
            add_block(Vector3(tree.x, y, tree.y), trunk)
        for dx in range(-2, 3):
            for dz in range(-2, 3):
                if abs(dx) + abs(dz) <= 3:
                    add_block(Vector3(tree.x + dx, 3, tree.y + dz), leaves)
        add_block(Vector3(tree.x, 4, tree.y), leaves)
    for i in range(5):
        add_block(Vector3(7 + i, 0, -5), stone)

func make_player() -> void:
    player = CharacterBody3D.new()
    player.position = Vector3(0, 3.5, 8)
    world_root.add_child(player)
    var collision := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.48
    capsule.height = 1.8
    collision.shape = capsule
    player.add_child(collision)
    camera = Camera3D.new()
    camera.position.y = 0.55
    camera.current = true
    player.add_child(camera)

func make_game_hud() -> void:
    var back := Button.new()
    back.text = "Меню"
    back.position = Vector2(16, 16)
    back.pressed.connect(show_menu)
    ui.add_child(back)

    var title := Label.new()
    title.text = "MultiSpace  •  " + world_mode
    title.position = Vector2(130, 22)
    title.add_theme_font_size_override("font_size", 22)
    ui.add_child(title)

    var move := HBoxContainer.new()
    move.position = Vector2(20, 520)
    move.add_theme_constant_override("separation", 8)
    ui.add_child(move)
    var controls := [["←", Vector2.LEFT], ["→", Vector2.RIGHT], ["↑", Vector2.UP], ["↓", Vector2.DOWN]]
    for item in controls:
        var button := Button.new()
        button.text = item[0]
        button.custom_minimum_size = Vector2(60, 60)
        button.button_down.connect(func(): move_axis = item[1])
        button.button_up.connect(func(): move_axis = Vector2.ZERO)
        move.add_child(button)

    var jump := Button.new()
    jump.text = "Прыжок"
    jump.anchor_left = 1.0
    jump.anchor_right = 1.0
    jump.anchor_top = 1.0
    jump.anchor_bottom = 1.0
    jump.offset_left = -150
    jump.offset_right = -20
    jump.offset_top = -90
    jump.offset_bottom = -28
    jump.pressed.connect(func():
        if player and player.is_on_floor():
            player.velocity.y = 7.0
    )
    ui.add_child(jump)

    var place := Button.new()
    place.text = "Поставить блок"
    place.anchor_left = 1.0
    place.anchor_right = 1.0
    place.anchor_top = 1.0
    place.anchor_bottom = 1.0
    place.offset_left = -190
    place.offset_right = -20
    place.offset_top = -165
    place.offset_bottom = -105
    place.pressed.connect(place_block)
    ui.add_child(place)

func place_block() -> void:
    if not is_instance_valid(camera):
        return
    var point := camera.global_position - camera.global_basis.z * 5.0
    var cell := Vector3(round(point.x / UNIT), round(point.y / UNIT), round(point.z / UNIT))
    add_block(cell, mat(Color("#79ad50")))

func _physics_process(delta: float) -> void:
    if not is_instance_valid(player):
        return
    var direction := -player.global_basis.z * move_axis.y + player.global_basis.x * move_axis.x
    direction.y = 0
    direction = direction.normalized()
    player.velocity.x = direction.x * 5.0
    player.velocity.z = direction.z * 5.0
    if not player.is_on_floor():
        player.velocity.y -= 20.0 * delta
    player.move_and_slide()

func _input(event: InputEvent) -> void:
    if not is_instance_valid(player):
        return
    if event is InputEventScreenDrag and event.position.x > get_viewport().size.x * 0.42:
        yaw -= event.relative.x * 0.006
        pitch = clamp(pitch - event.relative.y * 0.006, -1.15, 1.15)
        player.rotation.y = yaw
        camera.rotation.x = pitch
    elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        yaw -= event.relative.x * 0.003
        pitch = clamp(pitch - event.relative.y * 0.003, -1.15, 1.15)
        player.rotation.y = yaw
        camera.rotation.x = pitch
