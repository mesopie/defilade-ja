extends Node
# Defilade 日本語化mod の本体(proxy DLL が autoload として読ませる)。
#
# ゲームには既に Language(res://scripts/ui/language.gd)という翻訳の仕組みがあり、
# 中国語は LANGS 定数の JSON を読んで LangTranslation + Dossier.lang + _compile で効かせている。
# LANGS は const で足せないので、Language.use() と同じ手順をここで日本語の JSON に対して踏む。
# 設定画面の言語の行には「日本語」ボタンを1つ差し込み、選んだ言語はゲームと同じ設定ファイル
# (ui/language)に保存する。キーが無い(まだ一度も選んでいない)時は日本語で起動する。

const ID := "ja"
const FONTS := [
	"C:/Windows/Fonts/NotoSansJP-VF.ttf",
	"C:/Windows/Fonts/BIZ-UDGothicR.ttc",
	"C:/Windows/Fonts/YuGothM.ttc",
	"C:/Windows/Fonts/meiryo.ttc",
]

var L: GDScript
var dir := ""
var font: FontFile
var _buttons: Array[Button] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	dir = (get_script() as Script).resource_path.get_base_dir()
	var extract := OS.get_environment("JA_MOD_EXTRACT")
	if extract != "":
		# 訳の元になる英文の一覧(ゲーム同梱の中国語訳のキー)を書き出して終わる
		var f := FileAccess.open(extract, FileAccess.WRITE)
		f.store_string(FileAccess.get_file_as_string("res://Assets/lang/zh_CN.json"))
		f.close()
		get_tree().quit()
		return
	L = load("res://scripts/ui/language.gd")
	if L == null:
		push_warning("[ja_mod] language.gd not found; the game changed")
		return
	font = _load_font()
	get_tree().node_added.connect(_on_node_added)
	if _wanted():
		# ゲーム側の Language.boot() より後に効かせる
		await get_tree().process_frame
		apply()
	if OS.get_environment("JA_MOD_AUDIT") == "1":
		L.audit = true
	# 開発用: tools/tour.gd を ja_mod/ に写した時だけ、メニューを巡回して英語の残りを集める
	if OS.get_environment("JA_MOD_TOUR") == "1" and FileAccess.file_exists(dir.path_join("tour.gd")):
		add_child((load(dir.path_join("tour.gd")) as GDScript).new())
	if OS.get_environment("JA_MOD_SELFTEST") == "1":
		_selftest()

# JA_MOD_SELFTEST=1 Defilade.exe --headless で、訳が引けることと言語の行にボタンが入ることを確かめて終わる
func _selftest() -> void:
	for s: String in ["SINGLE PLAYER", "Wave 3 is on us.", "UNDERSTOOD, SARGE!", "Took 4 men"]:
		print("[ja_mod selftest] tr %s -> %s" % [s, tr(s)])
	var row := LanguageRow.line(Label.new(), [], func(_b: Button) -> void: pass)
	add_child(row)
	for i in 3:
		await get_tree().process_frame
	var names := []
	for c in row.get_children():
		if c is Button and c.has_meta("lang"):
			names.append("%s=%s" % [c.get_meta("lang"), (c as Button).text])
	print("[ja_mod selftest] language row: ", ", ".join(names), " current=", L.current)
	get_tree().quit()

func _wanted() -> bool:
	var prefs := ConfigFile.new()
	if PlainVar.load_config(prefs, L._prefs_path()) != OK:
		return true
	return String(prefs.get_value("ui", L.KEY, ID)) == ID

func _save_choice() -> void:
	var prefs := ConfigFile.new()
	PlainVar.load_config(prefs, L._prefs_path())
	prefs.set_value("ui", L.KEY, ID)
	prefs.save(L._prefs_path())

func _load_font() -> FontFile:
	for p: String in FONTS:
		if FileAccess.file_exists(p):
			var f := FontFile.new()
			if f.load_dynamic_font(p) == OK:
				print("[ja_mod] font ", p)
				return f
	push_warning("[ja_mod] no Japanese font found")
	return null

# Language.use() の日本語版
func apply() -> bool:
	var raw := FileAccess.get_file_as_string(dir.path_join("ja.json"))
	var doc: Variant = JSON.parse_string(raw)
	if not (doc is Dictionary) or not (doc as Dictionary).has("messages"):
		push_warning("[ja_mod] ja.json is not readable")
		return false
	L._off()
	var msgs: Dictionary = doc["messages"]
	var map := {}
	for en: String in msgs:
		map[en] = String(msgs[en])
	for en: String in msgs:
		var up := en.to_upper()
		if up != en and not map.has(up):
			map[up] = String(msgs[en])
	var t: Translation = load("res://scripts/ui/lang_translation.gd").new()
	t.locale = ID
	for k: String in map:
		t.add_message(k, map[k])
	L._tr = t
	TranslationServer.add_translation(t)
	_font_on()
	Dossier.lang = map
	L._compile(map)
	Dossier.lang_on = true
	TranslationServer.set_locale(ID)
	L.current = ID
	print("[language] ja: %d lines (ja_mod)" % msgs.size())
	return true

func _font_on() -> void:
	if font == null:
		return
	L._font = font
	for base: Font in L._bases():
		var fb := base.fallbacks.duplicate()
		if not fb.has(font):
			fb.append(font)
		base.fallbacks = fb

# --- 設定画面の言語の行に「日本語」を足す ---

func _on_node_added(n: Node) -> void:
	if n is Button and n.has_meta("lang") and String(n.get_meta("lang")) == String(L.LANGS[-1]["id"]):
		_add_button.call_deferred(n)

func _add_button(last: Button) -> void:
	if not is_instance_valid(last) or last.get_parent() == null:
		return
	var row := last.get_parent()
	for c in row.get_children():
		if c.has_meta("lang") and String(c.get_meta("lang")) == ID:
			return
	var b := last.duplicate(0) as Button
	b.text = "日本語"
	b.set_meta("lang", ID)
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	if font != null:
		var v := FontVariation.new()
		v.base_font = font
		var was := last.get_theme_font("font") as FontVariation
		if was != null:
			v.variation_opentype = was.variation_opentype
			v.spacing_glyph = was.spacing_glyph
		b.add_theme_font_override("font", v)
	b.pressed.connect(_pick.bind(row))
	row.add_child(b)
	row.move_child(b, last.get_index() + 1)
	for c in row.get_children():
		if c is Button and c != b and c.has_meta("lang"):
			(c as Button).pressed.connect(_relight.bind(row), CONNECT_DEFERRED)
	_relight(row)

func _pick(row: Node) -> void:
	if L.current == ID:
		return
	if not apply():
		return
	_save_choice()
	_relight(row)
	LanguageRow._redraw(get_tree().root)

func _relight(row: Node) -> void:
	if not is_instance_valid(row):
		return
	var bs: Array[Button] = []
	for c in row.get_children():
		if c is Button and c.has_meta("lang"):
			bs.append(c)
	LanguageRow._light(bs)

func _exit_tree() -> void:
	if L != null and L.audit and not L.missed.is_empty():
		var f := FileAccess.open(dir.path_join("missing.txt"), FileAccess.WRITE)
		if f != null:
			for k: String in L.missed:
				f.store_line(k.c_escape())
