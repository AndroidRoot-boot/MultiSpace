extends Node

signal verified
const BASE_URL := "https://multispace-owner-auth.onrender.com"
const OWNER_EMAIL := "alechandr2018vlg@gmail.com"
var http: HTTPRequest
var dialog: ConfirmationDialog
var email_field: LineEdit
var code_field: LineEdit
var status_label: Label
var action := ""
var token := ""

func _ready() -> void:
    http = HTTPRequest.new()
    http.timeout = 20.0
    add_child(http)
    http.request_completed.connect(_on_completed)
    var cfg := ConfigFile.new()
    if cfg.load("user://creator_auth.cfg") == OK:
        token = str(cfg.get_value("auth", "token", ""))
        if not token.is_empty():
            _send("check", "/auth/check", {}, token)

func configured() -> bool:
    return BASE_URL.begins_with("https://") and not BASE_URL.contains("SET-RENDER-SERVICE-URL-HERE")

func open_dialog(parent: Node) -> void:
    if is_instance_valid(dialog):
        dialog.queue_free()
    dialog = ConfirmationDialog.new()
    dialog.title = "Подтверждение создателя"
    dialog.ok_button_text = "Проверить код"
    dialog.add_button("Отправить код", true, "request_code")
    var fields := VBoxContainer.new()
    fields.custom_minimum_size = Vector2(310, 145)
    email_field = LineEdit.new()
    email_field.text = OWNER_EMAIL
    email_field.editable = false
    fields.add_child(email_field)
    code_field = LineEdit.new()
    code_field.placeholder_text = "Шестизначный код из письма"
    code_field.max_length = 6
    code_field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
    fields.add_child(code_field)
    status_label = Label.new()
    status_label.text = "Код действует 10 минут."
    status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    fields.add_child(status_label)
    dialog.add_child(fields)
    parent.add_child(dialog)
    dialog.custom_action.connect(_on_custom_action)
    dialog.confirmed.connect(_verify)
    dialog.popup_centered(Vector2i(390, 270))

func _on_custom_action(name: StringName) -> void:
    if str(name) == "request_code":
        if not configured():
            status_label.text = "Сервер ещё не опубликован. Сначала настрой URL в creator_auth.gd."
            return
        status_label.text = "Отправляем код..."
        _send("request", "/auth/request-code", {"email": OWNER_EMAIL})

func _verify() -> void:
    if not configured():
        status_label.text = "Сервер ещё не опубликован. Сначала настрой URL в creator_auth.gd."
        dialog.popup_centered(Vector2i(390, 270))
        return
    var code := code_field.text.strip_edges()
    if code.length() != 6 or not code.is_valid_int():
        status_label.text = "Введи шестизначный код."
        dialog.popup_centered(Vector2i(390, 270))
        return
    status_label.text = "Проверяем код..."
    _send("verify", "/auth/verify-code", {"email": OWNER_EMAIL, "code": code})

func _send(kind: String, endpoint: String, data: Dictionary, bearer: String = "") -> void:
    if not configured():
        if is_instance_valid(status_label):
            status_label.text = "Сервер не настроен: требуется HTTPS URL."
        return
    if http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
        if is_instance_valid(status_label):
            status_label.text = "Подожди завершения предыдущего запроса."
        return
    action = kind
    var headers := PackedStringArray(["Content-Type: application/json"])
    if not bearer.is_empty():
        headers.append("Authorization: Bearer " + bearer)
    var err := http.request(BASE_URL.trim_suffix("/") + endpoint, headers, HTTPClient.METHOD_POST, JSON.stringify(data))
    if err != OK and is_instance_valid(status_label):
        status_label.text = "Ошибка запуска запроса: " + str(err)

func _on_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
    var kind := action
    action = ""
    var data = JSON.parse_string(body.get_string_from_utf8())
    if result != HTTPRequest.RESULT_SUCCESS or not (data is Dictionary):
        if kind == "check":
            _erase_token()
        elif is_instance_valid(status_label):
            status_label.text = "Нет ответа от сервера. Проверь интернет и адрес."
        return
    if kind == "request":
        status_label.text = "Если адрес разрешён, код отправлен. Проверь почту." if code == 200 and data.get("ok", false) else str(data.get("error", "Не удалось отправить код."))
    elif kind == "verify":
        if code == 200 and data.get("ok", false) and not str(data.get("token", "")).is_empty():
            token = str(data.token)
            var cfg := ConfigFile.new()
            cfg.set_value("auth", "token", token)
            cfg.save("user://creator_auth.cfg")
            verified.emit()
            dialog.hide()
        else:
            status_label.text = str(data.get("error", "Код не подошёл."))
            dialog.popup_centered(Vector2i(390, 270))
    elif kind == "check":
        if code == 200 and data.get("creator", false):
            verified.emit()
        else:
            _erase_token()

func _erase_token() -> void:
    token = ""
    var cfg := ConfigFile.new()
    cfg.set_value("auth", "token", "")
    cfg.save("user://creator_auth.cfg")
