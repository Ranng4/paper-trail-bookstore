#!/usr/bin/env python
"""把 docs/实验报告.md 生成为 docs/实验报告.docx。

用法:
    uv run --with python-docx --with pillow python scripts/build_report.py

设计要点:
- 以课程模板 实验报告模板.docx 为基底，保留页边距与标题样式；
- Markdown 子集: 标题、段落、无序/有序列表、表格、围栏代码块、图片、引用；
- 全文只有一个节，页面统一 A4 纵向（210×297mm）；
- 图片按可用宽度等比缩放，超过正文宽时收缩；截图压缩为 JPEG 以控制体积；
- 行内图片标记 `{fullpage}` 的图独占一页（分页符 + 版心内最大化）；
- 表格统一按正文宽等宽分列，表头加粗并加底纹。
"""
from __future__ import annotations

import io
import os
import re
import sys
import tempfile

from docx import Document
from docx.enum.section import WD_ORIENT
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Cm, Emu, Pt, RGBColor
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MD = os.path.join(ROOT, "docs", "实验报告.md")
OUT = os.path.join(ROOT, "docs", "实验报告.docx")
TEMPLATE_CANDIDATES = [
    os.path.join(ROOT, "docs", "_template.docx"),
    os.path.join(os.path.dirname(ROOT), "数据库系统原理课程设计 2026", "实验报告模板.docx"),
]

BODY_FONT = "宋体"
HEAD_FONT = "黑体"
MONO_FONT = "Consolas"
CODE_SIZE = 9
IMG_MAX_W = 15.2   # cm，略小于 14.65 正文宽以防溢出
PAGE_W_CM, PAGE_H_CM = 21.0, 29.7      # A4 纵向，全文统一
TOP_MARGIN_CM = BOTTOM_MARGIN_CM = 2.54


def usable_width_cm(doc) -> float:
    s = doc.sections[0]
    return Emu(int(s.page_width - s.left_margin - s.right_margin)).cm


def set_cell_shading(cell, hex_color: str) -> None:
    tcPr = cell._tc.get_or_add_tcPr()
    shd = OxmlElement("w:shd")
    shd.set(qn("w:val"), "clear")
    shd.set(qn("w:color"), "auto")
    shd.set(qn("w:fill"), hex_color)
    tcPr.append(shd)


def set_run_font(run, name=BODY_FONT, size=None, bold=None, mono=False) -> None:
    run.font.name = MONO_FONT if mono else name
    run._element.rPr.rFonts.set(qn("w:eastAsia"), name)
    if size:
        run.font.size = Pt(size)
    if bold is not None:
        run.bold = bold


def add_inline(par, text: str, size=11, base_bold=False) -> None:
    """处理 **粗体**、`代码`、[文字](链接) 三种行内标记。"""
    pattern = re.compile(r"(\*\*.+?\*\*|`[^`]+`|\[[^\]]+\]\([^)]+\))")
    for piece in pattern.split(text):
        if not piece:
            continue
        if piece.startswith("**") and piece.endswith("**"):
            r = par.add_run(piece[2:-2])
            set_run_font(r, size=size, bold=True)
        elif piece.startswith("`") and piece.endswith("`"):
            r = par.add_run(piece[1:-1])
            set_run_font(r, size=size - 0.5, mono=True)
            r.font.color.rgb = RGBColor(0xA3, 0x1D, 0x1D)
        elif piece.startswith("["):
            label = piece[1:piece.index("]")]
            r = par.add_run(label)
            set_run_font(r, size=size, bold=base_bold)
            r.font.color.rgb = RGBColor(0x1F, 0x4E, 0x79)
        else:
            r = par.add_run(piece)
            set_run_font(r, size=size, bold=base_bold)


def compress_image(path: str, max_w_px=1600) -> str:
    """把图片转为 JPEG（白底），控制 docx 体积；PNG 截图也一并压缩。"""
    im = Image.open(path)
    if im.mode in ("RGBA", "LA", "P"):
        im = im.convert("RGBA")
        bg = Image.new("RGB", im.size, "white")
        bg.paste(im, mask=im.split()[-1])
        im = bg
    else:
        im = im.convert("RGB")
    if im.width > max_w_px:
        h = int(im.height * max_w_px / im.width)
        im = im.resize((max_w_px, h), Image.LANCZOS)
    fd, tmp = tempfile.mkstemp(suffix=".jpg")
    os.close(fd)
    im.save(tmp, "JPEG", quality=85, optimize=True)
    return tmp


def take_last_paragraph(doc):
    """把正文最后一个有文字的段落从 body 摘出来。"""
    body = doc.element.body
    for child in reversed(list(body)):
        if child.tag == qn("w:p"):
            txt = "".join(t.text or "" for t in child.iter(qn("w:t")))
            if txt.strip():
                body.remove(child)
                return txt
    return None


def add_full_page_picture(doc, rel_path: str) -> None:
    """整幅图独占一页，页面始终 A4 纵向。

    宽图按版心宽度等比缩放（不再为它开横向节）。代价是图比原来的横向页
    小一些：14.65cm 版心宽下，14px 的源字号约合 7.5pt。
    """
    cap = take_last_paragraph(doc)
    p = doc.add_paragraph()
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.space_before = Pt(0)
    p.paragraph_format.space_after = Pt(2)
    p.paragraph_format.keep_with_next = True
    # 整幅图独占一页：原先靠横向分节符自然分页，现在节统一了就显式分页
    p.paragraph_format.page_break_before = True
    if cap:
        r = p.add_run(cap)
        set_run_font(r, name=HEAD_FONT, size=10.5, bold=True)

    path = os.path.normpath(os.path.join(ROOT, "docs", rel_path))
    if not os.path.exists(path):
        return
    tmp = compress_image(path, max_w_px=2600)
    try:
        with Image.open(tmp) as im:
            iw, ih = im.size
        box_w = usable_width_cm(doc)
        box_h = PAGE_H_CM - TOP_MARGIN_CM - BOTTOM_MARGIN_CM - 1.6
        scale = min(box_w / iw, box_h / ih)
        p = doc.add_paragraph()
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.paragraph_format.space_before = Pt(0)
        p.paragraph_format.space_after = Pt(0)
        p.add_run().add_picture(tmp, width=Cm(iw * scale), height=Cm(ih * scale))
    finally:
        try:
            os.remove(tmp)
        except OSError:
            pass


def add_picture(doc, rel_path: str, max_w_cm=IMG_MAX_W, into=None) -> None:
    """into 给定时把图片放进已有段落而不是新建。"""
    path = os.path.normpath(os.path.join(ROOT, "docs", rel_path))
    if not os.path.exists(path):
        p = doc.add_paragraph()
        add_inline(p, f"[缺失图片: {rel_path}]", size=10)
        return
    tmp = compress_image(path)
    try:
        with Image.open(tmp) as im:
            w_px, h_px = im.size
        w_cm = min(max_w_cm, usable_width_cm(doc))
        h_cm = w_cm * h_px / w_px
        # 单页正文高度约 24.6cm，留出图注空间
        max_h = 21.0
        if h_cm > max_h:
            h_cm = max_h
            w_cm = h_cm * w_px / h_px
        p = into if into is not None else doc.add_paragraph()
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        if into is None:
            p.paragraph_format.space_before = Pt(4)
            p.paragraph_format.space_after = Pt(2)
        p.add_run().add_picture(tmp, width=Cm(w_cm), height=Cm(h_cm))
    finally:
        try:
            os.remove(tmp)
        except OSError:
            pass


def add_code_block(doc, code: str) -> None:
    tbl = doc.add_table(rows=1, cols=1)
    tbl.alignment = WD_TABLE_ALIGNMENT.CENTER
    tbl.autofit = False
    cell = tbl.rows[0].cells[0]
    set_cell_shading(cell, "F4F4F6")
    cell.width = Cm(usable_width_cm(doc) - 0.4)
    cell.paragraphs[0].text = ""
    lines = code.rstrip("\n").split("\n")
    first = True
    for line in lines:
        par = cell.paragraphs[0] if first else cell.add_paragraph()
        first = False
        par.paragraph_format.space_before = Pt(1)
        par.paragraph_format.space_after = Pt(1)
        par.paragraph_format.line_spacing = 1.0
        r = par.add_run(line if line else " ")
        set_run_font(r, size=CODE_SIZE, mono=True)


def apply_table_borders(tbl) -> None:
    tblPr = tbl._tbl.tblPr
    borders = OxmlElement("w:tblBorders")
    for edge in ("top", "left", "bottom", "right", "insideH", "insideV"):
        el = OxmlElement(f"w:{edge}")
        el.set(qn("w:val"), "single")
        el.set(qn("w:sz"), "4")
        el.set(qn("w:space"), "0")
        el.set(qn("w:color"), "999999")
        borders.append(el)
    tblPr.append(borders)


IMG_IN_CELL = re.compile(r"^!\[([^\]]*)\]\(([^)]+)\)$")


def add_table(doc, rows: list[list[str]]) -> None:
    if not rows:
        return
    ncol = max(len(r) for r in rows)
    # 全是图片的两列/多列表格：按图片宽度分栏，避免单元格挤压
    pic_cols = any(IMG_IN_CELL.match(c.strip()) for r in rows for c in r)
    cell_w = (usable_width_cm(doc) - 0.5) / ncol if pic_cols else None
    tbl = doc.add_table(rows=0, cols=ncol)
    apply_table_borders(tbl)
    tbl.alignment = WD_TABLE_ALIGNMENT.CENTER
    tbl.autofit = True
    for i, row in enumerate(rows):
        cells = tbl.add_row().cells
        for j in range(ncol):
            text = row[j] if j < len(row) else ""
            cell = cells[j]
            cell.text = ""
            par = cell.paragraphs[0]
            par.paragraph_format.space_before = Pt(1)
            par.paragraph_format.space_after = Pt(1)
            m_img = IMG_IN_CELL.match(text.strip())
            if m_img and cell_w:
                add_picture(doc, m_img.group(2), max_w_cm=cell_w, into=par)
            else:
                add_inline(par, text.strip(), size=9, base_bold=(i == 0))
            if i == 0:
                set_cell_shading(cell, "E8EEF6")
    doc.add_paragraph().paragraph_format.space_after = Pt(2)


def add_heading(doc, text: str, level: int) -> None:
    sizes = {1: 15, 2: 13.5, 3: 12, 4: 11}
    p = doc.add_paragraph()
    p.paragraph_format.space_before = Pt(10 if level <= 2 else 8)
    p.paragraph_format.space_after = Pt(4)
    p.paragraph_format.keep_with_next = True
    r = p.add_run(text)
    set_run_font(r, name=HEAD_FONT, size=sizes.get(level, 11), bold=True)


def add_list_item(doc, text: str, marker: str) -> None:
    """模板未定义 List Bullet 样式，手工缩进加项目符号。"""
    p = doc.add_paragraph()
    p.paragraph_format.left_indent = Cm(0.75)
    p.paragraph_format.first_line_indent = Cm(-0.45)
    p.paragraph_format.space_after = Pt(1)
    p.paragraph_format.line_spacing = 1.2
    r = p.add_run(marker + " ")
    set_run_font(r, size=11)
    add_inline(p, text, size=11)


def parse_markdown(md: str):
    """把 Markdown 切成块: ('h', level, text) / ('p', text) / ('ul', [items])
    / ('ol', [items]) / ('table', rows) / ('code', text) / ('img', path) / ('quote', text)"""
    lines = md.split("\n")
    i = 0
    blocks = []
    while i < len(lines):
        line = lines[i]
        s = line.strip()
        if not s:
            i += 1
            continue
        if s.startswith("```"):
            i += 1
            buf = []
            while i < len(lines) and not lines[i].strip().startswith("```"):
                buf.append(lines[i])
                i += 1
            i += 1
            lang = s[3:].strip()
            if lang == "mermaid":
                continue  # mermaid 已渲染为图片
            blocks.append(("code", "\n".join(buf)))
            continue
        m = re.match(r"^(#{1,4})\s+(.*)$", s)
        if m:
            blocks.append(("h", len(m.group(1)), m.group(2).strip()))
            i += 1
            continue
        m = re.match(r"^!\[([^\]]*)\]\(([^)]+)\)\{fullpage\}$", s)
        if m:
            blocks.append(("img_fullpage", m.group(1), m.group(2)))
            i += 1
            continue
        m = re.match(r"^!\[([^\]]*)\]\(([^)]+)\)$", s)
        if m:
            blocks.append(("img", m.group(1), m.group(2)))
            i += 1
            continue
        if s.startswith(">"):
            buf = []
            while i < len(lines) and lines[i].strip().startswith(">"):
                buf.append(lines[i].strip().lstrip(">").strip())
                i += 1
            blocks.append(("quote", " ".join(buf)))
            continue
        if s.startswith("|"):
            rows = []
            while i < len(lines) and lines[i].strip().startswith("|"):
                raw = lines[i].strip().strip("|")
                if not re.match(r"^\s*:?-{2,}", raw):
                    rows.append([c.strip() for c in raw.split("|")])
                i += 1
            blocks.append(("table", rows))
            continue
        m = re.match(r"^([-*])\s+(.*)$", s)
        if m:
            items = []
            while i < len(lines):
                mm = re.match(r"^([-*])\s+(.*)$", lines[i].strip())
                if not mm:
                    break
                items.append(mm.group(2))
                i += 1
            blocks.append(("ul", items))
            continue
        m = re.match(r"^(\d+)[.、)]\s+(.*)$", s)
        if m:
            items = []
            while i < len(lines):
                mm = re.match(r"^(\d+)[.、)]\s+(.*)$", lines[i].strip())
                if not mm:
                    break
                items.append(mm.group(2))
                i += 1
            blocks.append(("ol", items))
            continue
        # 普通段落：合并连续非空行
        buf = [s]
        i += 1
        while i < len(lines):
            t = lines[i].strip()
            if (not t or t.startswith("#") or t.startswith("```") or t.startswith("|")
                    or t.startswith(">") or re.match(r"^[-*]\s", t) or re.match(r"^\d+[.、)]\s", t)
                    or re.match(r"^!\[", t)):
                break
            buf.append(t)
            i += 1
        blocks.append(("p", " ".join(buf)))
    return blocks


def unify_page_size(doc) -> None:
    """全文所有节统一 A4 纵向——含模板继承来的节与分节符。"""
    for sec in doc.sections:
        sec.orientation = WD_ORIENT.PORTRAIT
        sec.page_width, sec.page_height = Cm(PAGE_W_CM), Cm(PAGE_H_CM)


def build() -> int:
    template = next((t for t in TEMPLATE_CANDIDATES if os.path.exists(t)), None)
    doc = Document(template) if template else Document()
    # 清空模板正文，保留节属性
    body = doc.element.body
    for child in list(body):
        if child.tag == qn("w:sectPr"):
            continue
        body.remove(child)

    md = open(MD, encoding="utf-8").read()
    # 去掉一级标题（模板已有抬头），保留其余
    blocks = parse_markdown(md)

    for blk in blocks:
        kind = blk[0]
        if kind == "h":
            _, level, text = blk
            if level == 1:
                p = doc.add_paragraph()
                p.alignment = WD_ALIGN_PARAGRAPH.CENTER
                r = p.add_run(text)
                set_run_font(r, name=HEAD_FONT, size=16, bold=True)
            else:
                add_heading(doc, text, level)
        elif kind == "p":
            p = doc.add_paragraph()
            p.paragraph_format.space_after = Pt(3)
            p.paragraph_format.line_spacing = 1.25
            add_inline(p, blk[1], size=11)
        elif kind == "ul":
            for item in blk[1]:
                add_list_item(doc, item, "•")
        elif kind == "ol":
            for n, item in enumerate(blk[1], 1):
                add_list_item(doc, item, f"{n}.")
        elif kind == "table":
            add_table(doc, blk[1])
        elif kind == "code":
            add_code_block(doc, blk[1])
        elif kind == "img_fullpage":
            add_full_page_picture(doc, blk[2])
        elif kind == "img":
            add_picture(doc, blk[2])
            cap = doc.add_paragraph()
            cap.alignment = WD_ALIGN_PARAGRAPH.CENTER
            cap.paragraph_format.space_after = Pt(6)
            r = cap.add_run(blk[1])
            set_run_font(r, size=9)
            r.font.color.rgb = RGBColor(0x55, 0x55, 0x55)
        elif kind == "quote":
            p = doc.add_paragraph()
            p.paragraph_format.left_indent = Cm(0.6)
            p.paragraph_format.space_after = Pt(4)
            add_inline(p, blk[1], size=10, base_bold=False)

    unify_page_size(doc)
    doc.save(OUT)
    size = os.path.getsize(OUT)
    print(f"saved {OUT}  {size} bytes ({size/1024/1024:.2f} MB)")
    return 0


if __name__ == "__main__":
    raise SystemExit(build())
