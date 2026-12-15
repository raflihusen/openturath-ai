#!/usr/bin/env python3
"""Membuat lib/core/notebook_fonts.dart: font aplikasi (subset, woff2, base64)
untuk disuntikkan ke WebView NotebookLM. Jalankan dari folder openturath_ai.

  python3 tool/make_notebook_fonts.py

Outfit dan Scheherazade New berlisensi OFL (lihat assets/native_fonts/OFL-*.txt).
"""
import base64, io, pathlib
from fontTools import subset
from fontTools.ttLib import TTFont

FONTS = pathlib.Path("assets/native_fonts")
LATIN = "U+0020-007E,U+00A0-024F,U+2000-206F,U+2190-2193"
ARABIC = ("U+0020-007E,U+00A0,U+00AB,U+00BB,U+0600-06FF,U+0750-077F,U+08A0-08FF,"
          "U+FB50-FDFF,U+FE70-FEFF,U+2000-206F,U+25CC")
SOURCES = [
    ("OT Source Sans", 400, "normal", "SourceSans3-Regular.ttf", LATIN, None),
    ("OT Source Sans", 400, "italic", "SourceSans3-Italic.ttf", LATIN, None),
    ("OT Source Sans", "600 700", "normal", "SourceSans3-SemiBold.ttf", LATIN, None),
    ("OT LotusHusen", 400, "normal", "LotusHusenApp-Regular.ttf", None, "122%"),
    ("OT LotusHusen", "600 700", "normal", "LotusHusenApp-Bold.ttf", None, "122%"),
]

def woff2_b64(path, unicodes):
    font = TTFont(str(FONTS / path))
    if unicodes is not None:
        opts = subset.Options()
        opts.flavor = "woff2"
        opts.layout_features = ["*"]
        opts.notdef_outline = True
        sub = subset.Subsetter(opts)
        sub.populate(unicodes=subset.parse_unicodes(unicodes))
        sub.subset(font)
    font.flavor = "woff2"
    buf = io.BytesIO()
    font.save(buf)
    return base64.b64encode(buf.getvalue()).decode()

faces = []
for family, weight, style, path, unicodes, size_adjust in SOURCES:
    adj = f"size-adjust:{size_adjust};" if size_adjust else ""
    faces.append(
        f'@font-face{{font-family:"{family}";font-weight:{weight};font-style:{style};'
        f'{adj}font-display:swap;src:url(data:font/woff2;base64,{woff2_b64(path, unicodes)}) format("woff2");}}')
css = "".join(faces)
dart = f"""// GENERATED oleh tool/make_notebook_fonts.py. Jangan diubah tangan.
//
// Font WebView (Source Sans 3 Regular/Italic/SemiBold dan LotusHusenApp Regular/Bold)
// sebagai @font-face berisi data URI, disuntikkan ke halaman NotebookLM agar bacaan
// Latin & Arab tampil nyaman, bersih, dan konsisten.
const notebookFontsScript = r'''
(function () {{
  if (window.top !== window || !['notebooklm.google.com', 'notebook.google.com'].includes(location.hostname)) return;
  if (document.getElementById('ot-fonts')) return;
  var style = document.createElement('style');
  style.id = 'ot-fonts';
  style.textContent = `{css}`;
  (document.head || document.documentElement).appendChild(style);
}})();
''';
"""
pathlib.Path("lib/core/notebook_fonts.dart").write_text(dart, encoding="utf8")
print("ok", len(dart))
