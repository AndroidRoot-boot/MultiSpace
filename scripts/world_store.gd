extends RefCounted

const ROOT := "user://worlds"

static func ensure_dirs() -> void:
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT))

static func load_worlds() -> Array[Dictionary]:
    ensure_dirs()
    var result: Array[Dictionary] = []
    var dir := DirAccess.open(ROOT)
    if dir == null:
        return result
    dir.list_dir_begin()
    var entry := dir.get_next()
    while entry != "":
        if dir.current_is_dir() and entry != "." and entry != "..":
            var path := ROOT.path_join(entry).path_join("world.json")
            if FileAccess.file_exists(path):
                var file := FileAccess.open(path, FileAccess.READ)
                if file:
                    var parsed = JSON.parse_string(file.get_as_text())
                    if parsed is Dictionary:
                        result.append(parsed)
        entry = dir.get_next()
    dir.list_dir_end()
    return result

static func create_world(world_name: String, world_mode: String) -> Dictionary:
    ensure_dirs()
    var safe_name := world_name if world_name != "" else "Мой мир"
    var id := str(Time.get_unix_time_from_system()) + "_" + str(randi() % 100000)
    var folder := ROOT.path_join(id)
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
    var data := {"id": id, "name": safe_name, "mode": world_mode, "favorite": true, "format": 1}
    var file := FileAccess.open(folder.path_join("world.json"), FileAccess.WRITE)
    if file:
        file.store_string(JSON.stringify(data, "\t"))
    return data
