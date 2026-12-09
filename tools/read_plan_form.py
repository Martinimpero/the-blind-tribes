"""Prints every answered field of the filled decision sheet.  Usage: python tools/read_plan_form.py <pdf>"""
import sys, pymupdf
doc = pymupdf.open(sys.argv[1])
rows = {}
for page in doc:
    for w in page.widgets():
        v = (w.field_value or "").strip()
        if v and v != "Select...":
            rows[w.field_name] = v
for k, v in rows.items():
    print("%-16s %s" % (k, v.replace("\n", " / ")))
print("--", len(rows), "answered fields")
