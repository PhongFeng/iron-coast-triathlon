extends RefCounted

var checks := []

func check(label: String, passed: bool) -> void:
	checks.append({"name": "i18n_" + label, "passed": passed})

func run() -> Array:
	_catalog()
	_locales()
	_round_trip()
	_font()
	return checks

func _tokens(pattern: RegEx, value: String) -> Array:
	return pattern.search_all(value).map(func(hit): return hit.get_string())

func _catalog() -> void:
	var en := I18n.EN
	var zh := I18n.ZH
	check("keys", not en.is_empty() and en.size() == zh.size() and zh.has_all(en.keys()))
	var pattern := RegEx.create_from_string("%(?:%|[+0-9.]*[dfs])")
	var errors := []
	for key in en:
		var translated: String = zh.get(key, "")
		if en[key].strip_edges().is_empty() or translated.strip_edges().is_empty() or 				_tokens(pattern, en[key]) != _tokens(pattern, translated):
			errors.append(key)
	check("formats " + str(errors), errors.is_empty())
	check("tags", en["tag.you"] == "YOU" and zh["tag.you"] == "你"
		and en["tag.ghost"] == "PB GHOST" and zh["tag.ghost"] == "PB 幽灵")
	for i in RivalAI.PROFILES.size():
		var key := "rival.%d" % (i+1)
		check(key, en.get(key) == RivalAI.PROFILES[i].name and zh.get(key) != en.get(key))
	for name in RaceConfig.STAGES:
		check(name, en.get("stage." + name.to_lower()) == name)

func _locales() -> void:
	check("saved", GameState.resolve_language("zh", "en", true) == "zh"
		and GameState.resolve_language("en", "zh_CN", false) == "en")
	for invalid in [null, 1, false, [], {}, "", "zh_CN", "fr"]:
		check("default_" + str(invalid), GameState.resolve_language(invalid, "zh_CN", true) == "en"
			and GameState.resolve_language(invalid, "fr_FR", false) == "en"
			and GameState.resolve_language(invalid, "ZH-Hant", false) == "zh")

func _round_trip() -> void:
	var original := GameState.save_path
	var path := "user://i18n_%d_%d.json" % [OS.get_process_id(), get_instance_id()]
	var trace := [[0,0,0,0],[6,300,0,1],[12,300,0,2],[18,1400,0,3],[24,1400,0,4],[30,2000,0,5]]
	var payload := {"version":2, "course_id":"iron_coast_v2", "best_score":45,
		"master_volume":0.25, "sfx_volume":0.5, "bgm_volume":0.75, "ghost_enabled":false,
		"pb_ticks":30, "pb_splits_ticks":[6,6,6,6,6], "pb_trace":trace, "language":42}
	var file := FileAccess.open(path, FileAccess.WRITE)
	check("fixture", file != null)
	if not file:
		return
	file.store_string(JSON.stringify(payload))
	file.close()
	GameState.save_path = path
	GameState.load_save()
	check("malformed_save", I18n.language == GameState.resolve_language(null, OS.get_locale(), DisplayServer.get_name() == "headless"))
	GameState.language = "en"
	check("ordinal", I18n.ordinal(2) == "2nd"
		and I18n.ordinal(11) == "11th" and I18n.ordinal(21) == "21st")
	var changes := []
	var capture := func(lang): changes.append(lang)
	I18n.language_changed.connect(capture)
	check("invalid", not I18n.set_language("de") and not I18n.set_language(null)
		and changes.is_empty() and GameState._read(path).language == 42)
	check("switch", I18n.set_language("zh") and I18n.set_language("zh") and changes == ["zh"]
		and I18n.ordinal(3) == "第3名" and I18n.stage_name(2) == "骑行" and I18n.racer_name(0) == "你")
	payload.language = "zh"
	check("payload", GameState._read(path) == JSON.parse_string(JSON.stringify(payload)))
	GameState.language = "en"
	GameState.pb_trace = []
	GameState.load_save()
	check("reload", changes == ["zh", "en", "zh"] and I18n.language == "zh"
		and GameState.pb_ticks == 30 and GameState.pb_trace == JSON.parse_string(JSON.stringify(trace))
		and GameState.pb_splits_ticks == payload.pb_splits_ticks and not GameState.ghost_enabled
		and GameState.master_volume == 0.25 and GameState.sfx_volume == 0.5 and GameState.bgm_volume == 0.75)
	changes.clear()
	for lang in ["en", "zh", "en", "zh"]:
		I18n.set_language(lang)
		GameState.load_save()
		payload.language = lang
		check("persist_%d" % changes.size(), I18n.language == lang
			and GameState._read(path) == JSON.parse_string(JSON.stringify(payload)))
	check("one_event_per_switch", changes == ["en", "zh", "en", "zh"])
	I18n.language_changed.disconnect(capture)
	DirAccess.remove_absolute(path)
	GameState.save_path = original
	GameState.load_save()

func _font() -> void:
	var font := load("res://assets/fonts/ui_cjk.ttf") as FontFile
	check("font", font != null and not font.allow_system_fallback and font.data.size() < 500000)
	if not font:
		return
	var required := I18n.SYMBOLS
	for code in range(32, 127):
		required += String.chr(code)
	for catalog in I18n.CATALOG.values():
		required += "".join(catalog.values())
	var missing := ""
	for c in required:
		if not font.has_char(c.unicode_at(0)):
			missing += c
	check("glyphs " + missing, missing.is_empty())
