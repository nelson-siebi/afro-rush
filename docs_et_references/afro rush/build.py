"""Assemble the Afro Rush design document (Markdown) and render it to PDF.

Usage: python3 build.py   -> writes out/afro-rush-gdd.md and out/afro-rush-gdd.pdf
Agents: edit out/afro-rush-gdd.md (or the src/ parts), then rerun to regenerate the PDF.
"""
import re, sys, pathlib, markdown
from weasyprint import HTML

ROOT = pathlib.Path(__file__).parent
SRC = ROOT / "src"
OUT = ROOT / "out"
OUT.mkdir(exist_ok=True)

if len(sys.argv) > 1:  # build from a single edited markdown file
    md_text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
else:
    md_text = "\n\n".join(p.read_text(encoding="utf-8") for p in sorted(SRC.glob("*.md")))
    (OUT / "afro-rush-gdd.md").write_text(md_text, encoding="utf-8")

def fix_lists(t):
    """Insert a blank line before a list that directly follows a paragraph line."""
    out, prev = [], ""
    for line in t.split("\n"):
        is_item = re.match(r"^(\s*)(- |\d+\. )", line)
        prev_item = re.match(r"^(\s*)(- |\d+\. |> )", prev) or prev.startswith("    ")
        if is_item and prev.strip() and not prev_item and not prev.startswith("|"):
            out.append("")
        out.append(line)
        prev = line
    return "\n".join(out)

md_text = fix_lists(md_text)
body = markdown.markdown(md_text, extensions=["tables", "fenced_code", "toc", "sane_lists"])
# task-list checkboxes
body = body.replace("<li>[ ] ", '<li class="task"><span class="box"></span>')

# table of contents from h1
toc_items = re.findall(r'<h1 id="([^"]+)">(.*?)</h1>', body)
toc = "".join(f'<li><a href="#{i}">{re.sub("<.*?>", "", t)}</a></li>' for i, t in toc_items)

CSS = """
@page { size: A4; margin: 20mm 18mm 20mm 18mm;
  @bottom-center { content: "Afro Rush · Document de conception · page " counter(page); font-size: 8.5pt; color: #8a8a8a; font-family: 'DejaVu Sans', sans-serif; } }
@page :first { margin: 0; @bottom-center { content: none; } }
body { font-family: 'DejaVu Sans', sans-serif; font-size: 10.2pt; line-height: 1.5; color: #1d1d1f; }
.cover { height: 297mm; background: #101014; color: #fff; padding: 60mm 22mm 0 22mm; box-sizing: border-box; page-break-after: always; position: relative; }
.cover .band { height: 6mm; width: 70mm; background: linear-gradient(90deg,#f28c28,#1aa37a,#d4a017); margin-bottom: 14mm; }
.cover h1 { font-size: 46pt; margin: 0; letter-spacing: 1px; color: #fff; border: none; page-break-before: avoid; }
.cover .sub { font-size: 16pt; color: #f2a65a; margin-top: 4mm; }
.cover .desc { font-size: 11.5pt; color: #cfcfd4; margin-top: 18mm; max-width: 140mm; line-height: 1.6; }
.cover .meta { position: absolute; bottom: 25mm; left: 22mm; font-size: 10pt; color: #9a9aa2; line-height: 1.7; }
.tocpage { page-break-after: always; }
.tocpage h2 { font-size: 20pt; color: #101014; border: none; }
.tocpage ol { list-style: none; padding: 0; font-size: 11.5pt; }
.tocpage li { padding: 2.2mm 0; border-bottom: 1px solid #ececec; }
.tocpage a { color: #1d1d1f; text-decoration: none; }
.tocpage a::after { content: leader('.') target-counter(attr(href), page); color: #8a8a8a; }
h1 { font-size: 20pt; color: #101014; page-break-before: always; border-bottom: 3px solid #f28c28; padding-bottom: 2mm; margin-top: 0; }
h2 { font-size: 13.5pt; color: #0f7a5b; margin-top: 7mm; page-break-after: avoid; }
h3 { font-size: 11.5pt; page-break-after: avoid; }
p { margin: 2mm 0 2.5mm 0; }
table { border-collapse: collapse; width: 100%; margin: 3mm 0 4mm 0; font-size: 9pt; page-break-inside: auto; }
th { background: #101014; color: #fff; text-align: left; padding: 2mm 2.2mm; font-weight: bold; }
td { padding: 1.8mm 2.2mm; border-bottom: 1px solid #e3e3e6; vertical-align: top; }
tr:nth-child(even) td { background: #f7f7f9; }
tr { page-break-inside: avoid; }
blockquote { margin: 3mm 0; padding: 3mm 4mm; background: #fff6ec; border-left: 4px solid #f28c28; color: #3a3a3c; }
blockquote p { margin: 1mm 0; }
code { font-family: 'DejaVu Sans Mono', monospace; font-size: 8.6pt; background: #f2f2f4; padding: 0 1mm; border-radius: 2px; }
pre { background: #101014; color: #e9e9ee; padding: 4mm; border-radius: 3px; font-size: 8.4pt; line-height: 1.4; page-break-inside: avoid; }
pre code { background: none; color: inherit; padding: 0; }
ul, ol { margin: 1.5mm 0 3mm 0; padding-left: 6mm; }
li { margin: 0.8mm 0; }
li.task { list-style: none; margin-left: -5mm; }
.box { display: inline-block; width: 3mm; height: 3mm; border: 1.2px solid #6b6b70; border-radius: 1px; margin-right: 2mm; vertical-align: -0.3mm; }
.ok, .todo, .later { display: inline-block; font-size: 7.6pt; font-weight: bold; padding: 0.3mm 1.8mm; border-radius: 6px; vertical-align: 0.4mm; white-space: nowrap; }
.ok { background: #d9f2e8; color: #0b6b4e; }
.todo { background: #fde9cf; color: #9a5300; }
.later { background: #e4e6f5; color: #3b4294; }
h2 .ok, h2 .todo, h2 .later { font-size: 7.6pt; }
"""

cover = """
<div class="cover"><div class="band"></div>
<h1>AFRO RUSH</h1><div class="sub">World Circuit · Document de conception</div>
<div class="desc">Jeu de course arcade réaliste avec bonus de combat, multijoueur local et en ligne,
progression, éditeur de pistes et communauté. Identité africaine, ambition mondiale.<br><br>
Document vivant : référence pour le propriétaire du projet et les agents IA, de la création
du jeu jusqu'à son lancement et sa vie après la sortie.</div>
<div class="meta">Version 0.1 · 10 novembre 2026<br>Propriétaire : Nelson (Nelsius Studio)<br>
Plateformes V1 : Android et PC (Unity 6, URP)<br>Statuts : Validé · À valider · Plus tard</div></div>
"""

html = f"""<!DOCTYPE html><html lang="fr"><head><meta charset="utf-8"><title>Afro Rush – Document de conception</title>
<style>{CSS}</style></head><body>{cover}
<div class="tocpage"><h2>Sommaire</h2><ol>{toc}</ol></div>{body}</body></html>"""

(OUT / "afro-rush-gdd.html").write_text(html, encoding="utf-8")
HTML(string=html, base_url=str(ROOT)).write_pdf(OUT / "afro-rush-gdd.pdf")
print("OK", OUT / "afro-rush-gdd.pdf")
