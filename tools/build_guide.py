#!/usr/bin/env python3
"""Build docs/guide.pdf from docs/guide.md (small markdown subset).

Supported: # / ## / ### headings, paragraphs, '- ' bullets, ``` code fences,
| tables |, **bold**, `code`, and IMG:<path>[|width_cm] lines.
Usage: python3 tools/build_guide.py [in.md] [out.pdf]
"""
import os, re, sys
from reportlab.lib.pagesizes import A4
from reportlab.lib.units import cm
from reportlab.lib import colors
from reportlab.lib.styles import ParagraphStyle
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import (SimpleDocTemplate, Paragraph, Spacer, Preformatted, Table,
                                TableStyle, Image, PageBreak, KeepTogether)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "docs", "guide.md")
OUT = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "docs", "guide.pdf")

FD = "/usr/share/fonts/truetype/dejavu/"
pdfmetrics.registerFont(TTFont("Sans", FD + "DejaVuSans.ttf"))
pdfmetrics.registerFont(TTFont("Sans-Bold", FD + "DejaVuSans-Bold.ttf"))
pdfmetrics.registerFont(TTFont("Mono", FD + "DejaVuSansMono.ttf"))
from reportlab.lib.fonts import addMapping
addMapping("Sans", 0, 0, "Sans"); addMapping("Sans", 1, 0, "Sans-Bold")

INK = colors.HexColor("#1d2128"); ACCENT = colors.HexColor("#9a6f1c"); MUTED = colors.HexColor("#5b616b")
S = {
    "h1": ParagraphStyle("h1", fontName="Sans-Bold", fontSize=20, leading=25, textColor=ACCENT, spaceBefore=6, spaceAfter=8),
    "h2": ParagraphStyle("h2", fontName="Sans-Bold", fontSize=14, leading=18, textColor=INK, spaceBefore=12, spaceAfter=5),
    "h3": ParagraphStyle("h3", fontName="Sans-Bold", fontSize=11.5, leading=15, textColor=ACCENT, spaceBefore=8, spaceAfter=3),
    "p": ParagraphStyle("p", fontName="Sans", fontSize=10, leading=14, textColor=INK, spaceAfter=5),
    "li": ParagraphStyle("li", fontName="Sans", fontSize=10, leading=13.5, textColor=INK, leftIndent=12, bulletIndent=2, spaceAfter=2),
    "code": ParagraphStyle("code", fontName="Mono", fontSize=8.3, leading=10.6, textColor=INK, backColor=colors.HexColor("#f2efe8"),
                           borderPadding=5, leftIndent=4, rightIndent=4, spaceBefore=3, spaceAfter=8),
    "cell": ParagraphStyle("cell", fontName="Sans", fontSize=8.8, leading=11.2, textColor=INK),
    "cellh": ParagraphStyle("cellh", fontName="Sans-Bold", fontSize=8.8, leading=11.2, textColor=colors.white),
}

def inline(t):
    t = t.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
    t = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", t)
    t = re.sub(r"`([^`]+)`", r'<font name="Mono" color="#7a4f0c">\1</font>', t)
    return t

def table(rows, width):
    data = []
    for i, r in enumerate(rows):
        data.append([Paragraph(inline(c), S["cellh"] if i == 0 else S["cell"]) for c in r])
    n = len(rows[0])
    tb = Table(data, colWidths=[width / n] * n, repeatRows=1)
    tb.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), INK),
        ("ROWBACKGROUNDS", (0, 1), (-1, -1), [colors.white, colors.HexColor("#f6f4ef")]),
        ("GRID", (0, 0), (-1, -1), 0.4, colors.HexColor("#c9c4b8")),
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("TOPPADDING", (0, 0), (-1, -1), 3), ("BOTTOMPADDING", (0, 0), (-1, -1), 3)]))
    return tb

def build():
    lines = []
    for ln in open(SRC, encoding="utf-8").read().splitlines():
        if ln.startswith("INCLUDE:"):
            inc = os.path.join(ROOT, ln[8:].strip())
            if os.path.exists(inc):
                lines += open(inc, encoding="utf-8").read().splitlines()
            continue
        lines.append(ln)
    doc = SimpleDocTemplate(OUT, pagesize=A4, leftMargin=2 * cm, rightMargin=2 * cm, topMargin=1.8 * cm,
                            bottomMargin=1.8 * cm, title="Dynasty Engine — Guide", author="Dynasty Engine")
    width = A4[0] - 4 * cm
    story, para, i = [], [], 0
    def flush():
        if para:
            story.append(Paragraph(inline(" ".join(para)), S["p"])); para.clear()
    while i < len(lines):
        ln = lines[i]
        if ln.startswith("```"):
            flush(); i += 1; buf = []
            while i < len(lines) and not lines[i].startswith("```"):
                buf.append(lines[i]); i += 1
            story.append(Preformatted("\n".join(buf), S["code"])); i += 1; continue
        if ln.startswith("|"):
            flush(); rows = []
            while i < len(lines) and lines[i].startswith("|"):
                cells = [c.strip() for c in lines[i].strip().strip("|").split("|")]
                if not all(re.fullmatch(r":?-+:?", c) for c in cells):
                    rows.append(cells)
                i += 1
            story.append(table(rows, width)); story.append(Spacer(1, 6)); continue
        if ln.startswith("IMG:"):
            flush(); spec = ln[4:].strip().split("|"); path = spec[0]
            w = float(spec[1]) * cm if len(spec) > 1 else width
            if os.path.exists(path):
                from reportlab.lib.utils import ImageReader
                iw, ih = ImageReader(path).getSize()
                story.append(Image(path, width=w, height=w * ih / iw)); story.append(Spacer(1, 6))
            i += 1; continue
        if ln.strip() == "PAGEBREAK":
            flush(); story.append(PageBreak()); i += 1; continue
        m = re.match(r"(#{1,3}) (.*)", ln)
        if m:
            flush(); story.append(Paragraph(inline(m.group(2)), S["h" + str(len(m.group(1)))])); i += 1; continue
        m2 = re.match(r"\s*(- |(\d+)\. )", ln)
        if m2:
            flush(); text = ln[m2.end():]; i += 1
            while i < len(lines) and lines[i].startswith("  ") and lines[i].strip() and not re.match(r"\s*(- |\d+\. )", lines[i]):
                text += " " + lines[i].strip(); i += 1
            bullet = (m2.group(2) + ".") if m2.group(2) else "•"
            story.append(Paragraph(inline(text), S["li"], bulletText=bullet)); continue
        if not ln.strip():
            flush(); i += 1; continue
        para.append(ln.strip()); i += 1
    flush()
    def footer(c, d):
        c.saveState(); c.setFont("Sans", 8); c.setFillColor(MUTED)
        c.drawString(2 * cm, 1.1 * cm, "Dynasty Engine — guide"); c.drawRightString(A4[0] - 2 * cm, 1.1 * cm, str(d.page)); c.restoreState()
    doc.build(story, onFirstPage=footer, onLaterPages=footer)
    print("wrote", OUT)

if __name__ == "__main__":
    build()
