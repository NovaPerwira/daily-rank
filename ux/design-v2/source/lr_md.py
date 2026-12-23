"""Render a Markdown document as a FigCraft frame (headings, paragraphs, lists, tables, quotes, code) for the Blueprint page."""
import re
import lr
from lr import TH, F, T, row, col, divider, set_theme, LIGHT

DOC_W = 860
PAD = 48


def clean(s):
    s = re.sub(r"\[([^\]]+)\]\(([^)]+)\)", r"\1", s)
    s = re.sub(r"\*\*([^*]+)\*\*", r"\1", s)
    s = re.sub(r"(?<!\*)\*([^*\n]+)\*(?!\*)", r"\1", s)
    s = s.replace("`", "").replace("<br>", " ").replace("<br/>", " ")
    return s.strip()


def parse(md):
    lines = md.replace("\r\n", "\n").split("\n")
    blocks, i = [], 0
    while i < len(lines):
        ln = lines[i]
        if ln.startswith("```"):
            lang = ln[3:].strip()
            j = i + 1
            body = []
            while j < len(lines) and not lines[j].startswith("```"):
                body.append(lines[j]); j += 1
            blocks.append(("code", lang, "\n".join(body)))
            i = j + 1
        elif re.match(r"^#{1,4} ", ln):
            n = len(ln) - len(ln.lstrip("#"))
            blocks.append(("h", n, clean(ln[n:])))
            i += 1
        elif ln.strip().startswith("|"):
            rows = []
            while i < len(lines) and lines[i].strip().startswith("|"):
                cells = [clean(c) for c in lines[i].strip().strip("|").split("|")]
                if not all(re.fullmatch(r":?-{2,}:?", c.replace(" ", "")) for c in cells if c) or not any(cells):
                    rows.append(cells)
                i += 1
            blocks.append(("table", rows))
        elif re.match(r"^\s*([-*]|\d+\.) ", ln):
            items = []
            while i < len(lines) and re.match(r"^\s*([-*]|\d+\.) ", lines[i]):
                m = re.match(r"^\s*(?:([-*])|(\d+)\.) (.*)$", lines[i])
                items.append(("• " if m.group(1) else f"{m.group(2)}. ") + clean(m.group(3)))
                i += 1
            blocks.append(("list", items))
        elif ln.startswith(">"):
            q = []
            while i < len(lines) and lines[i].startswith(">"):
                q.append(clean(lines[i].lstrip("> "))); i += 1
            blocks.append(("quote", " ".join(q)))
        elif ln.strip() == "---":
            blocks.append(("hr",)); i += 1
        elif ln.strip() == "":
            i += 1
        else:
            para = []
            while i < len(lines) and lines[i].strip() and not re.match(r"^(#{1,4} |```|\||>|\s*([-*]|\d+\.) |---$)", lines[i]):
                para.append(lines[i].strip()); i += 1
            if not para:  # a line the rules above did not claim; avoid looping forever
                para = [lines[i].strip()]; i += 1
            blocks.append(("p", clean(" ".join(para))))
    return blocks


def block_node(b):
    k = b[0]
    if k == "h":
        size, style = {1: (30, "Bold"), 2: (20, "SemiBold"), 3: (15, "SemiBold"), 4: (13, "SemiBold")}[b[1]]
        return T(b[2], size, style, TH["primary"] if b[1] == 2 else TH["text"], sizingH="fill")
    if k == "p":
        return T(b[1], 12, "Regular", TH["text"], sizingH="fill", lineHeight="160%")
    if k == "list":
        return col(*[T(t, 12, "Regular", TH["text"], sizingH="fill", lineHeight="150%") for t in b[1]], gap=5, sizingH="fill")
    if k == "quote":
        return F("Quote", [T(b[1], 12, "Medium", TH["text2"], sizingH="fill")], fill=TH["primarySoft"], cornerRadius=10, padding=[10, 14, 10, 14], layout="horizontal", sizingH="fill", sizingV="hug")
    if k == "hr":
        return divider()
    if k == "code":
        if b[1] == "mermaid":
            txt = "Diagram alur (Mermaid): lihat halaman Diagram di file ini, atau file blueprint/06-peta-fitur-dan-alur.md di repo."
            return F("Diagram note", [T(txt, 11, "Medium", TH["primary"], sizingH="fill")], fill=TH["primarySoft"], cornerRadius=10, padding=[10, 14, 10, 14], layout="horizontal", sizingH="fill", sizingV="hug")
        return F("Code", [T(b[2], 10, "Regular", TH["text2"], sizingH="fill")], fill=TH["fill"], cornerRadius=10, padding=12, layout="horizontal", sizingH="fill", sizingV="hug")
    if k == "table":
        rows = b[1]
        if not rows:
            return divider()
        n = max(len(r) for r in rows)
        out = []
        for ri, r in enumerate(rows):
            cells = [F("Cell", [T(r[ci] if ci < len(r) else "", 10, "SemiBold" if ri == 0 else "Regular", TH["text"] if ri else TH["primary"], sizingH="fill")],
                       fill=TH["primarySoft"] if ri == 0 else "none", stroke=TH["border"], padding=[7, 9, 7, 9], layout="horizontal", sizingH="fill", sizingV="hug", crossAlign="min")
                     for ci in range(n)]
            out.append(row(*cells, gap=0, crossAlign="min", sizingH="fill"))
        return col(*out, gap=0, sizingH="fill")
    return divider()


def render_doc(fc, md, x, y, name):
    """Create the document frame, then add the blocks in chunks (a numeric parent id keeps each batch small)."""
    set_theme(LIGHT)
    blocks = parse(md)
    start = len(lr.cmds)
    lr.emit(F(name, [], x=x, y=y, width=DOC_W, fill="#FFFFFF", cornerRadius=28, padding=PAD, layout="vertical", gap=12, sizingH="fixed", sizingV="hug", clip=False))
    frame_id = fc.batch(lr.cmds[start:])[0]["id"]
    chunk = []
    for b in blocks:
        chunk.append(b)
        if len(chunk) >= 14:
            _flush(fc, frame_id, chunk)
            chunk = []
    if chunk:
        _flush(fc, frame_id, chunk)
    return frame_id, len(blocks)


def _flush(fc, frame_id, chunk):
    start = len(lr.cmds)
    for b in chunk:
        lr.emit(block_node(b), parent=frame_id)
    fc.batch(lr.cmds[start:])
