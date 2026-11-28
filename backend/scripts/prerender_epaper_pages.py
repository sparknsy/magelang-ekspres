import json
import os
import re
import time
import pypdfium2 as pdfium

ROOT = r"c:\laragon\www\magelang ekspres"
STORE_PATH = os.path.join(ROOT, "backend", "storage", "db_store.json")

with open(STORE_PATH, "r", encoding="utf-8") as f:
    store = json.load(f)

t0 = time.time()
rendered = 0
extracted = 0

for pub in store.get("publications", []):
    pages = pub.get("pages") or []
    for pg in pages:
        rel_url = pg.get("url") or ""
        if not rel_url.lower().endswith(".pdf"):
            continue
        pdf_abs = os.path.join(ROOT, rel_url.lstrip("/").replace("/", os.sep))
        if not os.path.isfile(pdf_abs):
            continue

        jpg_abs = re.sub(r"\.pdf$", ".jpg", pdf_abs, flags=re.IGNORECASE)
        jpg_url = re.sub(r"\.pdf$", ".jpg", rel_url, flags=re.IGNORECASE)

        doc = pdfium.PdfDocument(pdf_abs)
        if len(doc) > 0:
            page = doc[0]
            # Render crisp ~1400px wide newspaper sheet (~120-200 KB JPEG -> 5ms load!)
            w, h = page.get_size()
            scale = min(2.0, max(1.0, 1400.0 / max(w, 1.0)))
            bitmap = page.render(scale=scale)
            pil_img = bitmap.to_pil().convert("RGB")
            pil_img.save(jpg_abs, "JPEG", quality=84, optimize=True, progressive=True)
            bitmap.close()
            pg["preview_url"] = jpg_url
            pg["image_url"] = jpg_url
            rendered += 1

            # Extract real text directly from the PDF page for "Mode Baca"
            textpage = page.get_textpage()
            raw_txt = textpage.get_text_range() or ""
            textpage.close()
            page.close()

            # Clean whitespace into readable paragraphs
            lines = [re.sub(r"\s+", " ", ln).strip() for ln in raw_txt.replace("\r\n", "\n").replace("\r", "\n").split("\n")]
            lines = [ln for ln in lines if ln]
            pg["pdf_text"] = "\n".join(lines)
            if pg["pdf_text"]:
                extracted += 1
        doc.close()

with open(STORE_PATH, "w", encoding="utf-8") as f:
    json.dump(store, f, ensure_ascii=False, indent=2)

print(f"DONE in {time.time() - t0:.1f}s | Pre-rendered {rendered} PDF pages to fast JPEGs | Extracted PDF text from {extracted} pages")
