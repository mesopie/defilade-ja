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
# チュートリアルの教官の字幕は、声の部品(res://scripts/fx/coach_voice.gd)が持つ英文の語の一覧(words / chunks)を
# 毎フレーム教官(coach.gd)の set_caption に渡して、1語ずつ自前で描く。訳は引かない。
# 教官の側を書き換えても次のフレームで英語に戻るので、大元の Voice の words / chunks をセリフごとに1回訳文に差し替える(_process)。
var _voices: Array[Node] = []
const CAP_CHARS := 30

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
	process_priority = 1000  # ゲームが字幕を入れたのと同じフレームのうちに差し替える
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
	var sc := n.get_script() as Script
	if sc != null and sc.resource_path.ends_with("fx/coach_voice.gd") and "words" in n and "chunks" in n:
		_voices.append(n)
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

# --- 教官の字幕 ---

func _process(_dt: float) -> void:
	if _voices.is_empty() or L == null or L.current != ID:
		return
	for v: Node in _voices.duplicate():
		if not is_instance_valid(v):
			_voices.erase(v)
		else:
			_voice_caption(v)

func _voice_caption(v: Node) -> void:
	var words: Array = v.get("words")
	if words.is_empty() or v.has_meta("ja_words") and words == v.get_meta("ja_words"):
		return
	var en := []
	for w: Dictionary in words:
		en.append(String(w.get("w", "")))
	var line := " ".join(en)
	var ja := String(tr(line))
	if ja == line:
		v.set_meta("ja_words", words)
		return
	# 日本語のかたまりは、英文の同じ割合の位置にある語の時刻に出す(声に合わせる)
	var chunks: Array = v.get("chunks")
	var at: Array[float] = []
	var total := 0
	for w: String in en:
		at.append(float(total))
		total += w.length() + 1
	var pieces := _ja_pieces(ja)
	var nw := words.duplicate()
	nw.clear()
	var nc := chunks.duplicate()
	nc.clear()
	var done := 0
	for i in pieces.size():
		var want := float(done) / ja.length() * total
		var k := 0
		while k + 1 < at.size() and at[k + 1] <= want:
			k += 1
		var t := float(words[k].get("t", 0.0))
		if not nw.is_empty():
			t = maxf(t, float(nw[-1]["t"]) + 0.05)
		# 1つのかたまりは、英文で次のかたまりが始まる語の手前まで出し続ける
		var nxt := float(done + pieces[i].length()) / ja.length() * total
		var k2 := k
		while k2 + 1 < at.size() and at[k2 + 1] < nxt:
			k2 += 1
		var last: Dictionary = words[k2]
		var d := maxf(0.07, float(last.get("t", t)) + float(last.get("d", 0.07)) - t)
		nw.append({"w": pieces[i], "t": t, "d": d})
		done += pieces[i].length()
		if not chunks.is_empty() and chunks[0] is PackedInt32Array:
			nc.append(PackedInt32Array([i]))
		else:
			nc.append([i])
	v.set("words", nw)
	v.set("chunks", nc)
	v.set_meta("ja_words", nw)

# 訳文を句読点で、1つが CAP_CHARS 文字以内のかたまりに分ける(日本語は語の間に空白が無いので、かたまり1つを1語として渡す)。
# 句読点の間が長すぎる時は、真ん中に近い助詞の後ろで切る
func _ja_pieces(s: String) -> Array[String]:
	var parts: Array[String] = []
	var cur := ""
	for ch in s:
		cur += ch
		if ch in "、。!?！？":
			parts.append(cur)
			cur = ""
	if cur != "":
		parts.append(cur)
	var small: Array[String] = []
	for p in parts:
		_ja_cut(p, small)
	var out: Array[String] = []
	var acc := ""
	for p in small:
		if acc != "" and acc.length() + p.length() > CAP_CHARS:
			out.append(acc)
			acc = ""
		acc += p
	if acc.strip_edges() != "":
		out.append(acc.strip_edges())
	return out

func _ja_cut(p: String, out: Array[String]) -> void:
	if p.length() <= CAP_CHARS:
		out.append(p)
		return
	var best := -1
	for i in range(2, p.length() - 2):
		if p[i - 1] in "をにがはでとものへ" and not (p[i] in "、。ぁぃぅぇぉっゃゅょーをにがはでとも"):
			if best < 0 or absi(i - p.length() / 2) < absi(best - p.length() / 2):
				best = i
	if best < 0:
		best = p.length() / 2
	_ja_cut(p.substr(0, best), out)
	_ja_cut(p.substr(best), out)

func _exit_tree() -> void:
	if L != null and L.audit and not L.missed.is_empty():
		var f := FileAccess.open(dir.path_join("missing.txt"), FileAccess.WRITE)
		if f != null:
			for k: String in L.missed:
				f.store_line(k.c_escape())
