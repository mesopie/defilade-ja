extends Node
# Wiki の全ページをゲームの中で開き、訳の無いまま英語で出る行を集める(開発用。配布物には入れない)。
#   tools/wiki_scan.gd をゲームの ja_mod/tour.gd として写し、JA_MOD_TOUR=1 JA_WIKI_OUT=<出力> で画面なしで起動する。
#   使い方は tools/tr.py wiki(写す・起動する・消すまでやる)。
# 2026-12-18: Wiki の本文(WikiWords.CHAPTERS)はゲーム同梱の中国語訳に入っておらず、訳の一覧(source.json)に
# 出てこなかった。Wiki は1行ずつ Label に入れて auto_translate で引くので、出る行をそのまま訳のキーにすればよい。

func _ready() -> void:
	var out_path := OS.get_environment("JA_WIKI_OUT")
	# メインメニューが出て、言語が日本語に切り替わるまで待つ
	await get_tree().create_timer(25.0).timeout
	var P: GDScript = load("res://scripts/ui/wiki/wiki_page.gd")
	var page: Node = P.new()
	get_tree().root.add_child(page)
	await get_tree().process_frame
	page.open(null, Callable())
	await get_tree().process_frame
	var seen := {}
	var lines: Array[String] = []
	var n_pages: int = page.page_count()
	for i in n_pages:
		page.show_page(i)
		for j in 3:
			await get_tree().process_frame
		var stack: Array[Node] = [page]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			for c in n.get_children():
				stack.append(c)
			if not (n is Label or n is Button or n is RichTextLabel):
				continue
			var s := ""
			if n is RichTextLabel:
				s = (n as RichTextLabel).text
			elif n is Label:
				s = (n as Label).text
			else:
				s = (n as Button).text
			if s.strip_edges() == "" or seen.has(s):
				continue
			seen[s] = true
			# 訳が引けない(tr が英文をそのまま返す)行で、英字が3文字以上続くものだけ。
			# 訳が英字を含む行("Wiki" "スカーミッシュRTS")は訳済みなので数えない
			if n.can_auto_translate() and tr(s) != s:
				continue
			var re := RegEx.create_from_string("[A-Za-z]{3,}")
			if re.search(s) != null:
				lines.append("%d\t%s" % [i, s.c_escape()])
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_line("# pages %d, english lines %d" % [n_pages, lines.size()])
	for l in lines:
		f.store_line(l)
	f.close()
	page.queue_free()
	get_tree().quit()
