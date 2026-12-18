"""日本語訳の作業用。

  python tr.py split <source.json> [size]   英文を番号付きで work/en_NNN.txt に切り出す
  python tr.py merge <source.json>          work/ja_NNN.txt を検証して ../ja_mod/ja.json にまとめる
  python tr.py todo  <source.json>          ja.json にまだ無い英文を work/todo.txt に出す(ゲーム更新後)
  python tr.py extract <source.json>        ゲームから英文の一覧を書き出す(下の JA_MOD_EXTRACT と同じ)
  python tr.py wiki <out.txt>               ゲーム内 Wiki で訳の無い行を書き出す(Wiki は中国語訳に無いので todo に出ない)

source.json はゲーム同梱の中国語訳(キーがゲームの英文)。ja_mod.gd の抽出モードで取る:
  JA_MOD_EXTRACT=<出力先> Defilade.exe --headless
ゲームの著作物なのでリポジトリには入れない(work/ は .gitignore)。

訳ファイルの書式: 1行1件「番号<TAB>訳」。改行は \\n、タブは \\t と書く。
%s %d {name} などの差し込みは、ゲームが「英文に出てきた順」に埋めるので、訳でも同じ順・同じ数にする。
"""
import json, re, sys, os, glob

HERE = os.path.dirname(os.path.abspath(__file__))
WORK = os.path.join(HERE, "work")
OUT = os.path.join(HERE, "..", "ja_mod", "ja.json")
MARK = re.compile(r"%(?:%|[-+0#]*\d*(?:\.\d+)?[sdifxXeEgGc])|\{\w+\}")


def esc(s):
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\t", "\\t")


def unesc(s):
    out, i = [], 0
    while i < len(s):
        c = s[i]
        if c == "\\" and i + 1 < len(s):
            n = s[i + 1]
            out.append({"n": "\n", "t": "\t", "\\": "\\"}.get(n, "\\" + n))
            i += 2
        else:
            out.append(c)
            i += 1
    return "".join(out)


def keys(src):
    return list(json.load(open(src, encoding="utf-8"))["messages"].keys())


def edges(s):
    lead = s[: len(s) - len(s.lstrip(" \n"))]
    trail = s[len(s.rstrip(" \n")):]
    return lead, trail


VALUE = re.compile(r"^\{\w+\}=")


def check(en, ja):
    # "{SIDE}=LEFT" のような項目は、文中の{SIDE}に入る値そのもの。訳は値だけを書く
    val = VALUE.sub("", en)
    probs = []
    if MARK.findall(val) != MARK.findall(ja):
        probs.append("marks %s -> %s" % (MARK.findall(val), MARK.findall(ja)))
    if edges(en) != edges(ja):
        probs.append("edge whitespace %r -> %r" % (edges(en), edges(ja)))
    return probs


def split(src, size=250):
    os.makedirs(WORK, exist_ok=True)
    ks = keys(src)
    for b in range(0, len(ks), size):
        with open(os.path.join(WORK, "en_%03d.txt" % (b // size)), "w", encoding="utf-8", newline="\n") as f:
            for i in range(b, min(b + size, len(ks))):
                f.write("%d\t%s\n" % (i, esc(ks[i])))
    print(len(ks), "keys ->", (len(ks) + size - 1) // size, "files")


def load_ja():
    """ja_NNN.txt は「番号<TAB>訳」か、en_NNN.txt と行を揃えた「訳」だけの行(= はそのまま英語)。"""
    ja = {}
    for p in sorted(glob.glob(os.path.join(WORK, "ja_*.txt"))):
        name = os.path.basename(p)
        lines = open(p, encoding="utf-8").read().split("\n")
        while lines and lines[-1] == "":
            lines.pop()
        if all(re.match(r"^\d+\t", l) for l in lines if l.strip()):
            for ln, line in enumerate(lines, 1):
                if line.strip():
                    idx, _, text = line.partition("\t")
                    ja[int(idx)] = (unesc(text), "%s:%d" % (name, ln))
            continue
        en = open(os.path.join(WORK, name.replace("ja_", "en_")), encoding="utf-8").read().rstrip("\n").split("\n")
        if len(en) != len(lines):
            print("%s: %d lines but en has %d -- skipped whole file" % (name, len(lines), len(en)))
            continue
        for ln, (e, line) in enumerate(zip(en, lines), 1):
            if line == "=":
                continue
            ja[int(e.partition("\t")[0])] = (unesc(line), "%s:%d" % (name, ln))
    return ja


def merge(src):
    ks = keys(src)
    ja = load_ja()
    # 今の ja.json の訳を土台にして、work/ja_*.txt にある分だけ上書きする。
    # work/ は git に入らないので、無い状態で merge しても訳が消えないようにする(2026-12-18)
    old = json.load(open(OUT, encoding="utf-8"))["messages"] if os.path.exists(OUT) else {}
    msgs, bad, kept = {}, 0, 0
    for i, en in enumerate(ks):
        if i not in ja:
            if en in old:
                msgs[en] = old[en]
                kept += 1
            continue
        text, where = ja[i]
        # 前後の空白・改行は画面の並びに効くので英文のものをそのまま使う(訳には中身だけ書く)
        lead, trail = edges(en)
        text = lead + text.strip(" \n") + trail
        probs = check(en, text)
        if probs:
            bad += 1
            print("%s #%d %r\n    %s" % (where, i, en[:80], "; ".join(probs)))
            continue
        msgs[en] = text
    # 中国語訳に無い文(source.json に出てこない)の訳。どちらもリポジトリに入れる
    #   extra_ja.tsv: 画面に出るが中国語訳に無い文 / wiki_ja.tsv: ゲーム内 Wiki の本文(2026-12-18〜)
    nx = 0
    for name in ("extra_ja.tsv", "wiki_ja.tsv"):
        extra = os.path.join(HERE, name)
        if not os.path.exists(extra):
            continue
        for ln, line in enumerate(open(extra, encoding="utf-8").read().splitlines(), 1):
            if not line.strip() or line.startswith("#"):
                continue
            en, _, text = line.partition("\t")
            en, text = unesc(en), unesc(text)
            probs = check(en, text) if text else ["no translation"]
            if probs:
                bad += 1
                print("%s:%d %r\n    %s" % (name, ln, en[:80], "; ".join(probs)))
            elif en not in msgs:
                msgs[en] = text
                nx += 1
    doc = {"locale": "ja", "name": "日本語", "lines": len(msgs), "messages": msgs}
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        json.dump(doc, f, ensure_ascii=False, indent=0)
    print("%d / %d translated (+%d extra, %d kept from ja.json), %d rejected -> %s" % (
        len(msgs) - nx, len(ks), nx, kept, bad, os.path.normpath(OUT)))


GAME = r"F:\SteamLibrary\steamapps\common\Defilade"


def extract(src):
    """ゲームを画面なしで起動し、同梱の中国語訳(=訳すべき英文の一覧)を src に書き出させる。
    ja_mod がゲームに入っていること(install.ps1 済み)が前提。"""
    import subprocess
    os.makedirs(os.path.dirname(os.path.abspath(src)), exist_ok=True)
    before = os.path.getmtime(src) if os.path.exists(src) else 0
    env = dict(os.environ, JA_MOD_EXTRACT=os.path.abspath(src))
    subprocess.run([os.path.join(GAME, "Defilade.exe"), "--headless"], cwd=GAME, env=env,
                   capture_output=True, timeout=600)
    if not os.path.exists(src) or os.path.getmtime(src) == before:
        sys.exit("書き出されなかった。ja_mod が入っているか(install.ps1)、ゲームの場所 %s を確かめる" % GAME)
    print(len(keys(src)), "keys ->", src)


def wiki(out):
    """ゲーム内 Wiki の全ページを画面なしで開き、訳の無いまま英語で出る行を out に「番号<TAB>英文」で書く。
    Wiki の本文は中国語訳に無いので todo には出てこない。訳は wiki_ja.tsv に「英文<TAB>訳」で足す。
    ja.json を書き換えた後は、ゲームの ja_mod/ に入れて(install.ps1)から流すこと。"""
    import subprocess, tempfile
    tour = os.path.join(GAME, "ja_mod", "tour.gd")
    raw = os.path.join(tempfile.mkdtemp(), "wiki_raw.txt")
    import shutil
    shutil.copyfile(os.path.join(HERE, "wiki_scan.gd"), tour)
    try:
        env = dict(os.environ, JA_MOD_TOUR="1", JA_WIKI_OUT=raw)
        subprocess.run([os.path.join(GAME, "Defilade.exe"), "--headless"], cwd=GAME, env=env,
                       capture_output=True, timeout=600)
    finally:
        os.remove(tour)
    if not os.path.exists(raw):
        sys.exit("Wiki を読めなかった。ja_mod が入っているか(install.ps1)を確かめる")
    # wiki_scan.gd は Godot の c_escape で書くので戻す
    ce = {"n": "\n", "t": "\t", "\\": "\\", "'": "'", '"': '"', "r": "\r"}
    lines = [re.sub(r"\\(.)", lambda m: ce.get(m.group(1), "\\" + m.group(1)), l.split("\t", 1)[1])
             for l in open(raw, encoding="utf-8").read().splitlines() if not l.startswith("#") and "\t" in l]
    with open(out, "w", encoding="utf-8", newline="\n") as f:
        for i, s in enumerate(lines):
            f.write("%d\t%s\n" % (i, esc(s)))
    print(len(lines), "English lines in the wiki ->", out, "(キー名と型式名の27行ほどは英語のままでよい)")


def todo(src):
    have = json.load(open(OUT, encoding="utf-8"))["messages"] if os.path.exists(OUT) else {}
    ks = keys(src)
    os.makedirs(WORK, exist_ok=True)
    n = 0
    with open(os.path.join(WORK, "todo.txt"), "w", encoding="utf-8", newline="\n") as f:
        for i, en in enumerate(ks):
            if en not in have:
                f.write("%d\t%s\n" % (i, esc(en)))
                n += 1
    print(n, "untranslated -> work/todo.txt")


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    cmd, src = sys.argv[1], sys.argv[2]
    if cmd == "split":
        split(src, int(sys.argv[3]) if len(sys.argv) > 3 else 250)
    elif cmd == "merge":
        merge(src)
    elif cmd == "todo":
        todo(src)
    elif cmd == "extract":
        extract(src)
    elif cmd == "wiki":
        wiki(src)
