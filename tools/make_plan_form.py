"""Builds docs/The Blind Tribes - Development Plan Decision Sheet.pdf (a fillable PDF form).
Content lives in ITEMS below. HTML -> PDF with Edge headless, then pymupdf adds form fields
over the boxes the HTML draws (each box holds a short white token that marks it).
Read the answers back with:  python tools/read_plan_form.py <filled.pdf>
"""
import os, subprocess, sys, html
import pymupdf

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
DOCS = os.path.join(ROOT, "docs")
OUT = os.path.join(DOCS, "The Blind Tribes - Development Plan Decision Sheet.pdf")
EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from plan_items import SECTIONS, ITEMS, GLOSSARY

CSS = """
@page { size: A4; margin: 12mm 14mm 12mm 14mm; }
body { font-family: "Segoe UI", Arial, sans-serif; font-size: 9pt; line-height: 1.38; color: #1b1f24; }
h1 { font-size: 22pt; margin: 0 0 2mm 0; }
h2 { font-size: 13.5pt; margin: 7mm 0 1mm 0; border-bottom: 1.5px solid #1b1f24; padding-bottom: 1mm; page-break-after: avoid; }
.sub { color: #555; margin-bottom: 3mm; }
.small { font-size: 8.5pt; color: #555; }
.box { border: 1px solid #c9ced6; background: #f7f8fa; padding: 2.5mm 3.5mm; margin: 2mm 0 3mm 0; }
code { font-family: Consolas, monospace; font-size: 8.6pt; background: #eef1f5; }
.item { border: 1px solid #c9ced6; border-radius: 2mm; padding: 2mm 3mm 2.2mm 3mm; margin: 3mm 0; }
.lab { font-size: 7.6pt; font-weight: 700; letter-spacing: .06em; text-transform: uppercase; color: #5a6472; margin: 2mm 0 0.4mm 0; }
.item p { margin: 0.6mm 0 0.8mm 0; } .item ul { margin: 0.6mm 0 0.8mm 4mm; padding: 0; } .item li { margin-bottom: 0.6mm; }
.decbox { page-break-inside: avoid; }
.alt { color: #333; }
.cost { color: #333; background: #f7f8fa; border-left: 2.5px solid #8a93a0; padding: 0.4mm 2mm; margin-top: 0.8mm; }
.hd { font-size: 10pt; font-weight: 600; margin-bottom: 0.8mm; }
.id { display: inline-block; background: #1b1f24; color: #fff; border-radius: 1mm; padding: 0 1.6mm; margin-right: 1.5mm; font-size: 9pt; }
.blk { color: #a65b00; font-size: 8pt; font-weight: 600; margin-left: 2mm; }
.q { margin: 0.5mm 0; } .q b { font-weight: 600; }
.ctx { margin: 0.5mm 0; color: #444; font-size: 8.6pt; }
.sg { margin: 0.8mm 0 1.2mm 0; background: #eef6ee; border-left: 2.5px solid #14793a; padding: 0.8mm 2mm; }
.dec { margin: 1mm 0 1mm 0; font-weight: 600; }
.dec span.o { margin-left: 3mm; margin-right: 1mm; }
.rb { display: inline-block; width: 10pt; height: 10pt; border: 1px solid #555; border-radius: 50%; vertical-align: -2pt; position: relative; overflow: visible; }
.tk, .tf { color: #fff; font-size: 4pt; line-height: 4pt; position: absolute; left: 1pt; top: 1pt; white-space: nowrap; font-weight: 400; }
.nt { border: 1px solid #8a93a0; height: 15mm; position: relative; background: #fffdf2; }
.nt .tk { left: 1.5pt; top: 1.5pt; }
.fld { display: inline-block; border: 1px solid #8a93a0; height: 6.5mm; position: relative; background: #fffdf2; vertical-align: middle; }
.big { height: 28mm; display: block; }
.pb { page-break-before: always; }
td { vertical-align: middle; padding: 1mm 2mm 1mm 0; }
"""

fields = []  # (token, kind, name)

def dec(item, choices=("Approve", "Change", "Deny")):
    tok = "d%s" % item
    fields.append((tok, "combo", "%s_decision" % item, list(choices)))
    return '<span class="fld" style="width:46mm"><span class="tf">%s</span></span>' % tok

def note(item):
    tok = "n%s" % item
    fields.append((tok, "text", "%s_notes" % item, None))
    return '<div class="nt"><span class="tk">%s</span></div>' % tok

def fld(tok, name, width_mm, big=False):
    fields.append((tok, "text", name, "big" if big else None))
    return '<span class="fld%s" style="width:%smm"><span class="tf">%s</span></span>' % (" big" if big else "", width_mm, tok)

def build_html():
    h = ['<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><title>THE BLIND TRIBES - Development plan decision sheet</title><style>%s</style></head><body>' % CSS]
    h.append("<h1>Development plan: decision sheet</h1>")
    h.append('<div class="sub">THE BLIND TRIBES &middot; fillable form &middot; one decision per item</div>')
    h.append('<table style="width:100%"><tr><td style="width:14%"><b>Reviewer</b></td><td>' + fld("tname", "reviewer", 62) +
             '</td><td style="width:10%"><b>Date</b></td><td>' + fld("tdate", "date", 36) + "</td></tr></table>")
    h.append('<div class="box"><b>How to use this sheet</b><ul style="margin:1mm 0 0 4mm;padding:0">'
             '<li>Each item has a <b>question</b>, <b>what exists today</b>, <b>my proposal</b> (green, how it would work), <b>why</b>, the <b>alternatives</b> I considered and a <b>size and risk</b> note.</li>'
             '<li>Pick <b>Approve</b> (go with my proposal), <b>Change</b> (write what you want instead) or <b>Deny</b> (we do not do this). The notes box is yours: answers to my questions go there too.</li>'
             '<li>Items marked <span class="blk" style="margin:0">BLOCKS</span> hold up the next piece of implementation; answer those first if you are short of time.</li>'
             '<li>Nothing is built from this sheet until you save it and send it back. I read the fields directly, so type in the boxes rather than writing on top.</li>'
             '<li>Where an item says <b>I need from you</b>, write a value or a sentence in the notes, not just Approve.</li></ul></div>')
    h.append('<div class="box small"><b>What exists today</b> (so the suggestions make sense): menu with solo / host / join and generated-cave option; core loop with 3 prey, 1 ambush predator, food carcass push and carry, injury / downed / revive, win by depositing food; handcrafted and generated caves; terrain stack with carving and a tested but unwired edit sync; camera now smooth on bumpy floors; release <code>alpha-demo-0.2.1</code>. Not built: lobby, end flow, pause, settings, digging, entity framework.</div>')
    h.append('<div class="box small"><b>Terms used below</b><ul style="margin:1mm 0 0 4mm;padding:0">' + ''.join('<li><b>%s:</b> %s</li>' % g for g in GLOSSARY) + '</ul></div>')
    h.append('<div class="box small"><b>Sizes</b> are rough: <b>S</b> about a day of work, <b>M</b> several days, <b>L</b> a week or more. They are estimates to compare items, not promises.</div>')
    for sid, stitle, sdesc in SECTIONS:
        h.append('<h2>%s. %s</h2><div class="small">%s</div>' % (sid, html.escape(stitle), html.escape(sdesc)))
        for it in ITEMS:
            if it[1] != sid:
                continue
            iid, _, blocking, title, q, ctx, prop, why, alt, cost = it
            h.append('<div class="item"><div class="hd"><span class="id">%s</span>%s%s</div>' % (iid, title, '<span class="blk">BLOCKS NEXT STEP</span>' if blocking else ""))
            h.append('<div class="q"><b>Question:</b> %s</div>' % q)
            h.append('<div class="lab">What exists today</div><div class="ctx">%s</div>' % ctx)
            h.append('<div class="lab">My proposal</div><div class="sg">%s</div>' % prop)
            h.append('<div class="lab">Why I suggest it</div><div>%s</div>' % why)
            h.append('<div class="lab">Alternatives I considered</div><div class="alt">%s</div>' % alt)
            h.append('<div class="lab">Size and risk</div><div class="cost">%s</div>' % cost)
            h.append('<div class="decbox"><div class="dec">Your decision: %s <span class="small" style="font-weight:400">&nbsp;Approve, Change or Deny; write answers or changes below</span></div>' % dec(iid))
            h.append(note(iid) + "</div></div>")
    h.append('<h2 class="pb">Things I did not think of</h2>')
    for tok, label in [("xmissing", "What did I miss (features, entities, rules, risks)?"), ("xcut", "What should be cut or postponed that I proposed?"), ("xvision", "Vision notes: how should the game feel, what must never change?")]:
        h.append('<p><b>%s</b></p>%s' % (label, fld(tok, tok, 178, big=True)))
    h.append("<h2>Overall</h2>")
    h.append('<div class="dec">Overall: %s</div>' % dec("ALL", ("Approved as marked", "Approved after my changes are applied", "Not approved, discuss first")).replace("46mm", "90mm"))
    h.append("<p class=\"small\">Saving the file keeps what you typed. Send it back or drop it in the project's <code>docs</code> folder and say so; I will read the fields and write the plan from your answers.</p>")
    h.append("</body></html>")
    return "\n".join(h)

def main():
    html_path = os.path.join(DOCS, "plan_decision_sheet.html")
    tmp_pdf = os.path.join(DOCS, "_plan_tmp.pdf")
    with open(html_path, "w", encoding="utf-8") as f:
        f.write(build_html())
    subprocess.run([EDGE, "--headless=old", "--disable-gpu", "--no-pdf-header-footer", "--print-to-pdf=" + tmp_pdf, "file:///" + html_path.replace("\\", "/")], check=True, capture_output=True)
    import time
    for _ in range(120):  # Edge may return before the file is written
        if os.path.exists(tmp_pdf) and os.path.getsize(tmp_pdf) > 0:
            time.sleep(1)
            break
        time.sleep(0.5)
    doc = pymupdf.open(tmp_pdf)
    placed = 0
    missing = []
    for tok, kind, name, extra in fields:
        found = False
        for page in doc:
            hits = page.search_for(tok)
            if not hits:
                continue
            r = hits[0]
            c = pymupdf.Point((r.x0 + r.x1) / 2, (r.y0 + r.y1) / 2)
            best = None
            for d in page.get_drawings():
                dr = d.get("rect")
                if dr and dr.contains(c) and dr.width < 600 and (best is None or dr.get_area() < best.get_area()):
                    best = dr
            if best is None:
                continue
            w = pymupdf.Widget()
            w.rect = pymupdf.Rect(best.x0 + 0.8, best.y0 + 0.8, best.x1 - 0.8, best.y1 - 0.8)
            w.field_name = name
            if kind == "combo":
                w.field_type = pymupdf.PDF_WIDGET_TYPE_COMBOBOX
                w.choice_values = ["Select..."] + extra
                w.field_value = "Select..."
                w.text_fontsize = 9
                w.text_font = "Helv"
                w.border_width = 0
                w.fill_color = None
            else:
                w.field_type = pymupdf.PDF_WIDGET_TYPE_TEXT
                w.field_flags = pymupdf.PDF_TX_FIELD_IS_MULTILINE if (extra == "big" or name.endswith("_notes")) else 0
                w.text_fontsize = 9
                w.text_font = "Helv"
                w.border_width = 0
                w.fill_color = None
            page.add_widget(w)
            placed += 1
            found = True
            break
        if not found:
            missing.append(tok)
    doc.set_metadata({"title": "The Blind Tribes - Development Plan Decision Sheet", "author": "", "subject": "Fillable decision form"})
    doc.save(OUT, garbage=3, deflate=True)
    doc.close()
    os.remove(tmp_pdf)
    print("fields placed %d of %d; missing: %s" % (placed, len(fields), missing))

if __name__ == "__main__":
    main()
