#!/usr/bin/env python3
# Uzycie: python3 generuj-ekran-startowy.py <katalog>
# CO: ekran startowy Arkada20 (SVG) w rozmiarach ekranow: 7" 1024x600, 5" 800x480
#     i HDMI 1920x1080. Logo z arkada20-logo-transparent.svg (obok tego pliku),
#     pod nim rzad pikseli w kolorach logo, w tle ciemny fiolet z liniami jak na
#     ekranie automatu.
# DLACZEGO bez tekstu: logo jest skladane z pikseli, wiec grafika nie zalezy od
#     czcionek zainstalowanych tam, gdzie sie ja renderuje.
import os
import re
import sys

OUT = sys.argv[1]
TU = os.path.dirname(os.path.abspath(__file__))
C = dict(bg1="#1d1035", bg2="#0a0614", line="#2ee6ff", pink="#ff3ea5", white="#f4f1ff")

logo = open(os.path.join(TU, "arkada20-logo-transparent.svg")).read()
# CO: sama zawartosc logo, bez znacznika <svg> i tytulu (logo ma viewBox 613x140).
wnetrze = re.sub(r"(?s)^.*?<svg[^>]*>|</svg>\s*$", "", logo)
wnetrze = re.sub(r"<title>.*?</title>", "", wnetrze)
LW, LH = 613, 140


def ekran(w, h, kropki=True):
    skala = w * 0.62 / LW
    lx, ly = (w - LW * skala) / 2, h * 0.42 - LH * skala / 2
    # CO: rzad pikseli pod logo: zielononiebieskie, rozowy w srodku jak "ladowanie".
    px = max(6, round(w / 110))
    odstep = px * 2
    kolory = [C["line"], C["line"], C["pink"], C["line"], C["line"]]
    rzad_w = len(kolory) * px + (len(kolory) - 1) * odstep
    rx, ry = (w - rzad_w) / 2, ly + LH * skala + h * 0.12
    piksele = "".join(
        f'<rect x="{rx + i * (px + odstep):.1f}" y="{ry:.1f}" width="{px}" height="{px}" fill="{k}"/>'
        for i, k in enumerate(kolory))
    linia = max(2, round(h / 200))
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">
<defs>
  <radialGradient id="tlo" cx="50%" cy="45%" r="75%">
    <stop offset="0" stop-color="{C["bg1"]}"/><stop offset="1" stop-color="{C["bg2"]}"/>
  </radialGradient>
  <pattern id="linie" width="{linia * 2}" height="{linia * 2}" patternUnits="userSpaceOnUse">
    <rect width="{linia * 2}" height="{linia}" fill="#000" fill-opacity=".18"/>
  </pattern>
</defs>
<rect width="{w}" height="{h}" fill="url(#tlo)"/>
<rect width="{w}" height="{h}" fill="url(#linie)"/>
<g transform="translate({lx:.1f},{ly:.1f}) scale({skala:.4f})">{wnetrze}</g>
<g shape-rendering="crispEdges">{piksele if kropki else ""}</g>
</svg>
'''


for w, h in ((1024, 600), (800, 480), (1920, 1080)):
    open(os.path.join(OUT, f"ekran-startowy-{w}x{h}.svg"), "w").write(ekran(w, h))
    # CO: tlo bez kropek dla Plymouth, ktory rysuje kropki sam i je animuje.
    open(os.path.join(OUT, f"ekran-startowy-{w}x{h}-tlo.svg"), "w").write(ekran(w, h, kropki=False))
    print(f"ekran-startowy-{w}x{h}.svg, ekran-startowy-{w}x{h}-tlo.svg")

# CO: pojedyncze piksele (zielononiebieski i rozowy) do animacji w Plymouth.
for nazwa, kolor in (("piksel-niebieski", C["line"]), ("piksel-rozowy", C["pink"])):
    open(os.path.join(OUT, f"{nazwa}.svg"), "w").write(
        f'<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16"><rect width="16" height="16" fill="{kolor}"/></svg>\n')
