extends Node3D

const STORE = preload("res://scripts/world_store.gd")
const UNIT := 2.0
const CREATOR_AUTH = preload("res://scripts/creator_auth.gd")

var world_root: Node3D
var player: CharacterBody3D
var camera: Camera3D
var ui: CanvasLayer
var move_axis := Vector2.ZERO
var yaw := 0.0
var pitch := -0.12
var category := "Избранные миры"
var world_mode := "Выживание"
var chat_panel: PanelContainer
var chat_log: RichTextLabel
var chat_input: LineEdit
var command_panel: PanelContainer
var player_tag := ""
var player_tag_color := Color.WHITE
var player_tag_rainbow := false
var tag_label: Label3D
var creator_verified := false
var creator_auth
var rainbow_time := 0.0

func _ready() -> void:
    STORE.ensure_dirs()
    world_root = Node3D.new()
    add_child(world_root)
    creator_auth = CREATOR_AUTH.new()
    add_child(creator_auth)
    creator_auth.verified.connect(_on_creator_verified)
    show_menu()

func clear_ui() -> void:
    if is_instance_valid(ui):
        ui.queue_free()
    ui = CanvasLayer.new()
    add_child(ui)
    chat_panel = null
    command_panel = null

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
    title.position = Vector2(24, 18)
    title.add_theme_font_size_override("font_size", 34)
    root.add_child(title)

    var tabs_scroll := ScrollContainer.new()
    tabs_scroll.position = Vector2(20, 78)
    tabs_scroll.anchor_right = 1.0
    tabs_scroll.offset_right = -20
    tabs_scroll.custom_minimum_size.y = 56
    tabs_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
    tabs_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    root.add_child(tabs_scroll)
    var tabs := HBoxContainer.new()
    tabs.add_theme_constant_override("separation", 8)
    tabs_scroll.add_child(tabs)
    for name in ["Избранные миры", "Публичные", "Глобальные", "Сервера владельца"]:
        var tab := Button.new()
        tab.text = name
        tab.custom_minimum_size = Vector2(170, 48)
        tab.pressed.connect(_set_category.bind(name))
        tabs.add_child(tab)

    var panel := PanelContainer.new()
    panel.position = Vector2(20, 148)
    panel.anchor_right = 1.0
    panel.anchor_bottom = 1.0
    panel.offset_right = -20
    panel.offset_bottom = -86
    root.add_child(panel)
    var list := VBoxContainer.new()
    list.add_theme_constant_override("separation", 10)
    panel.add_child(list)
    var heading := Label.new()
    heading.text = category
    heading.add_theme_font_size_override("font_size", 23)
    list.add_child(heading)

    if category == "Избранные миры":
        var saved := STORE.load_worlds()
        if saved.is_empty():
            var empty := Label.new()
            empty.text = "Пока нет миров. Нажми «Новый мир», чтобы создать первый."
            empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
    create.position = Vector2(20, -70)
    create.anchor_top = 1.0
    create.anchor_bottom = 1.0
    create.custom_minimum_size = Vector2(190, 52)
    create.pressed.connect(create_world_dialog)
    root.add_child(create)

    var creator_login := Button.new()
    creator_login.text = "Вход создателя"
    creator_login.anchor_left = 1.0
    creator_login.anchor_right = 1.0
    creator_login.anchor_top = 1.0
    creator_login.anchor_bottom = 1.0
    creator_login.offset_left = -190
    creator_login.offset_right = -20
    creator_login.offset_top = -70
    creator_login.offset_bottom = -18
    creator_login.pressed.connect(_open_creator_login)
    root.add_child(creator_login)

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
    player_tag = ""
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
    player.name = "Игрок"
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
    tag_label = Label3D.new()
    tag_label.position = Vector3(0, 2.1, 0)
    tag_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    tag_label.font_size = 48
    tag_label.outline_size = 8
    tag_label.visible = false
    player.add_child(tag_label)

func make_game_hud() -> void:
    var root := Control.new()
    root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    ui.add_child(root)

    var top := HBoxContainer.new()
    top.position = Vector2(12, 10)
    top.add_theme_constant_override("separation", 8)
    root.add_child(top)
    var back := Button.new()
    back.text = "Меню"
    back.custom_minimum_size = Vector2(76, 44)
    back.pressed.connect(show_menu)
    top.add_child(back)
    var title := Label.new()
    title.text = "MultiSpace • " + world_mode
    title.add_theme_font_size_override("font_size", 18)
    title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    top.add_child(title)

    var move := HBoxContainer.new()
    move.anchor_left = 0.0
    move.anchor_top = 1.0
    move.anchor_bottom = 1.0
    move.offset_left = 12
    move.offset_top = -76
    move.offset_bottom = -12
    move.add_theme_constant_override("separation", 5)
    root.add_child(move)
    var controls := [["←", Vector2.LEFT], ["→", Vector2.RIGHT], ["↑", Vector2.UP], ["↓", Vector2.DOWN]]
    for item in controls:
        var button := Button.new()
        button.text = item[0]
        button.custom_minimum_size = Vector2(48, 56)
        button.button_down.connect(func(): move_axis = item[1])
        button.button_up.connect(func(): move_axis = Vector2.ZERO)
        move.add_child(button)

    var actions := VBoxContainer.new()
    actions.anchor_left = 1.0
    actions.anchor_right = 1.0
    actions.anchor_top = 1.0
    actions.anchor_bottom = 1.0
    actions.offset_left = -142
    actions.offset_right = -12
    actions.offset_top = -132
    actions.offset_bottom = -12
    actions.add_theme_constant_override("separation", 6)
    root.add_child(actions)
    var jump := Button.new()
    jump.text = "Прыжок"
    jump.custom_minimum_size = Vector2(130, 54)
    jump.pressed.connect(func():
        if player and player.is_on_floor():
            player.velocity.y = 7.0
    )
    actions.add_child(jump)
    var place := Button.new()
    place.text = "Поставить"
    place.custom_minimum_size = Vector2(130, 54)
    place.pressed.connect(place_block)
    actions.add_child(place)

    var chat_button := Button.new()
    chat_button.text = "Чат"
    chat_button.anchor_left = 1.0
    chat_button.anchor_right = 1.0
    chat_button.offset_left = -92
    chat_button.offset_right = -12
    chat_button.offset_top = 64
    chat_button.offset_bottom = 108
    chat_button.pressed.connect(toggle_chat)
    root.add_child(chat_button)

func toggle_chat() -> void:
    if is_instance_valid(chat_panel):
        chat_panel.visible = not chat_panel.visible
        if is_instance_valid(command_panel):
            command_panel.visible = chat_panel.visible and command_panel.visible
        return
    build_chat()

func build_chat() -> void:
    chat_panel = PanelContainer.new()
    chat_panel.position = Vector2(12, 62)
    chat_panel.size = Vector2(360, 300)
    chat_panel.custom_minimum_size = Vector2(300, 250)
    ui.add_child(chat_panel)
    var layout := VBoxContainer.new()
    layout.add_theme_constant_override("separation", 6)
    chat_panel.add_child(layout)

    var header := HBoxContainer.new()
    layout.add_child(header)
    var heading := Label.new()
    heading.text = "Чат MultiSpace"
    heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    header.add_child(heading)
    var commands := Button.new()
    commands.text = "Команды"
    commands.pressed.connect(toggle_commands)
    header.add_child(commands)
    var close := Button.new()
    close.text = "×"
    close.pressed.connect(func(): chat_panel.visible = false)
    header.add_child(close)

    chat_log = RichTextLabel.new()
    chat_log.bbcode_enabled = true
    chat_log.fit_content = true
    chat_log.scroll_following = true
    chat_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
    chat_log.text = "[color=lightgray]Чат мира запущен. Введи /help для списка команд.[/color]"
    layout.add_child(chat_log)

    var entry := HBoxContainer.new()
    layout.add_child(entry)
    chat_input = LineEdit.new()
    chat_input.placeholder_text = "Сообщение или команда..."
    chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    chat_input.text_submitted.connect(_send_chat)
    entry.add_child(chat_input)
    var send := Button.new()
    send.text = "Отправить"
    send.pressed.connect(func(): _send_chat(chat_input.text))
    entry.add_child(send)

func toggle_commands() -> void:
    if is_instance_valid(command_panel):
        command_panel.visible = not command_panel.visible
        return
    command_panel = PanelContainer.new()
    command_panel.position = Vector2(382, 62)
    command_panel.size = Vector2(300, 300)
    command_panel.custom_minimum_size = Vector2(250, 230)
    ui.add_child(command_panel)
    var list := VBoxContainer.new()
    command_panel.add_child(list)
    var title := Label.new()
    title.text = "Список команд"
    title.add_theme_font_size_override("font_size", 18)
    list.add_child(title)
    var scroll := ScrollContainer.new()
    scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    list.add_child(scroll)
    var commands := VBoxContainer.new()
    scroll.add_child(commands)
    var entries := [
        ["/help", "Показать список команд"],
        ["/set_tag [player] [tag] [Color]", "Установить цветной тег игроку"],
        ["/clear_tag [player]", "Убрать тег игрока"],
        ["/creator_login", "Подтвердить аккаунт создателя"]
    ]
    for item in entries:
        var line := Label.new()
        line.text = item[0] + "\n" + item[1]
        line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        commands.add_child(line)

func _send_chat(raw_text: String) -> void:
    var message := raw_text.strip_edges()
    if message.is_empty():
        return
    chat_input.clear()
    if message.begins_with("/"):
        run_command(message)
    else:
        chat_log.append_text("\n[color=white]Игрок: " + message.c_escape() + "[/color]")

func run_command(command: String) -> void:
    var parts := command.split(" ", false, 3)
    var cmd := str(parts[0]).to_lower()
    if cmd == "/creator_login":
        _open_creator_login()
        return
    if cmd == "/help":
        chat_log.append_text("\n[color=lightblue]Команды: /set_tag [player] [tag] [Color], /clear_tag [player][/color]")
        return
    if cmd == "/set_tag":
        if parts.size() < 4:
            chat_log.append_text("\n[color=orange]Использование: /set_tag [player] [tag] [Color][/color]")
            return
        var target := str(parts[1])
        if target.to_lower() not in ["player", "игрок", "я", player.name.to_lower()]:
            chat_log.append_text("\n[color=orange]Игрок не найден: " + target.c_escape() + "[/color]")
            return
        var color_text := str(parts[3]).strip_edges()
        if color_text.to_lower() == "rainbow" and not creator_verified:
            chat_log.append_text("\\n[color=orange]RAINBOW доступен только подтверждённому создателю MultiSpace.[/color]")
            return
        var chosen := [true, Color.WHITE] if color_text.to_lower() == "rainbow" else _parse_tag_color(color_text)
        if not chosen[0]:
            chat_log.append_text("\n[color=orange]Неизвестный цвет. Пример: gold, red, blue или #FFAA00[/color]")
            return
        player_tag = str(parts[2]).replace("_", " ")
        player_tag_color = chosen[1]
        player_tag_rainbow = color_text.to_lower() == "rainbow"
        tag_label.text = player_tag
        tag_label.modulate = player_tag_color
        tag_label.visible = not player_tag.is_empty()
        chat_log.append_text("\n[color=lightgreen]Тег игрока обновлён: " + player_tag.c_escape() + "[/color]")
        return
    if cmd == "/clear_tag":
        if parts.size() < 2 or str(parts[1]).to_lower() in ["player", "игрок", "я", player.name.to_lower()]:
            player_tag = ""
            player_tag_rainbow = false
            tag_label.visible = false
            chat_log.append_text("\n[color=lightgreen]Тег убран.[/color]")
        else:
            chat_log.append_text("\n[color=orange]Игрок не найден.[/color]")
        return
    chat_log.append_text("\n[color=orange]Неизвестная команда. Напиши /help.[/color]")

func _open_creator_login() -> void:
    creator_auth.open_dialog(ui)

func _on_creator_verified() -> void:
    creator_verified = true
    if is_instance_valid(chat_log):
        chat_log.append_text("\\n[color=lightgreen]Создатель подтверждён! Теперь доступен радужный тег.[/color]")

func _parse_tag_color(value: String) -> Array:
    var key := value.to_lower()
    var colors := {
        "white": Color.WHITE, "белый": Color.WHITE,
        "red": Color("#ff5555"), "красный": Color("#ff5555"),
        "green": Color("#55dd77"), "зелёный": Color("#55dd77"), "зеленый": Color("#55dd77"),
        "blue": Color("#5599ff"), "синий": Color("#5599ff"),
        "yellow": Color("#ffdd55"), "жёлтый": Color("#ffdd55"), "желтый": Color("#ffdd55"),
        "gold": Color("#ffb52e"), "золотой": Color("#ffb52e"),
        "purple": Color("#bb77ff"), "фиолетовый": Color("#bb77ff"),
        "aqua": Color("#55ddff"), "бирюзовый": Color("#55ddff"),
        "pink": Color("#ff77bb"), "розовый": Color("#ff77bb")
    }
    if colors.has(key):
        return [true, colors[key]]
    if value.begins_with("#") and (value.length() == 7 or value.length() == 9):
        return [true, Color.from_string(value, Color.WHITE)]
    return [false, Color.WHITE]

func place_block() -> void:
    if not is_instance_valid(camera):
        return
    var point := camera.global_position - camera.global_basis.z * 5.0
    var cell := Vector3(round(point.x / UNIT), round(point.y / UNIT), round(point.z / UNIT))
    add_block(cell, mat(Color("#79ad50")))

func _process(delta: float) -> void:
    if creator_verified and player_tag_rainbow and player_tag.to_lower() != "" and is_instance_valid(tag_label):
        rainbow_time = fposmod(rainbow_time + delta * 0.65, 1.0)
        tag_label.modulate = Color.from_hsv(rainbow_time, 0.9, 1.0)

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
