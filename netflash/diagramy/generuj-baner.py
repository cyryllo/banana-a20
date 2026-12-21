#!/usr/bin/env python3
"""CO: pozioma grafika netflash (SVG) dla strony, wersja en i pl.
Uzycie: netflash-grafika.py KATALOG_WYJSCIA"""
import sys

T = {
    "en": dict(komp="Your computer", obraz="image .img.xz", siec="network (SSH)",
               plyta="Banana Pro", ram="receiver in RAM", karta="SD card",
               kroki=["1. connect over SSH", "2. stream the image", "3. write to the card",
                      "4. check both checksums", "5. restart into the new system"],
               dol="no card swapping, no keyboard, no screen needed"),
    "pl": dict(komp="Twój komputer", obraz="obraz .img.xz", siec="sieć (SSH)",
               plyta="Banana Pro", ram="odbiornik w RAM", karta="karta SD",
               kroki=["1. połączenie przez SSH", "2. obraz płynie siecią", "3. zapis na kartę",
                      "4. sprawdzenie obu sum", "5. restart do nowego systemu"],
               dol="bez wyjmowania karty, bez klawiatury i ekranu"),
}

def svg(t):
    B, C, J = "#ffd93b", "#1d2330", "#5b6475"
    kroki = "".join(
        f'<g transform="translate({40 + i * 304},470)"><rect width="288" height="64" rx="12" fill="#fff" stroke="#e1e4ea"/>'
        f'<text x="144" y="40" text-anchor="middle" font-size="18" fill="{C}">{k}</text></g>'
        for i, k in enumerate(t["kroki"]))
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="1600" height="600" viewBox="0 0 1600 600" font-family="DejaVu Sans, Noto Sans, sans-serif">
<rect width="1600" height="600" fill="#f6f7f9"/>
<text x="800" y="70" text-anchor="middle" font-size="48" font-weight="bold" fill="{C}">netflash</text>
<!-- komputer -->
<g transform="translate(110,120)">
  <rect width="380" height="230" rx="18" fill="#fff" stroke="{C}" stroke-width="4"/>
  <rect x="24" y="22" width="332" height="150" rx="8" fill="#2b3240"/>
  <rect x="54" y="58" width="196" height="40" rx="6" fill="{B}"/>
  <text x="152" y="85" text-anchor="middle" font-size="20" fill="{C}" font-weight="bold">{t["obraz"]}</text>
  <text x="54" y="135" font-size="18" fill="#cfd5df" font-family="DejaVu Sans Mono, monospace">$ netflash.sh</text>
  <rect x="150" y="230" width="80" height="26" fill="{C}"/><rect x="100" y="254" width="180" height="12" rx="6" fill="{C}"/>
  <text x="190" y="310" text-anchor="middle" font-size="28" font-weight="bold" fill="{C}">{t["komp"]}</text>
</g>
<!-- strzalka -->
<g transform="translate(530,235)">
  <line x1="0" y1="0" x2="470" y2="0" stroke="{C}" stroke-width="6" stroke-dasharray="18 12"/>
  <polygon points="470,-20 510,0 470,20" fill="{C}"/>
  <circle cx="90" cy="0" r="14" fill="{B}" stroke="{C}" stroke-width="3"/>
  <circle cx="235" cy="0" r="14" fill="{B}" stroke="{C}" stroke-width="3"/>
  <circle cx="380" cy="0" r="14" fill="{B}" stroke="{C}" stroke-width="3"/>
  <text x="235" y="-36" text-anchor="middle" font-size="26" fill="{J}">{t["siec"]}</text>
</g>
<!-- plytka -->
<g transform="translate(1080,110)">
  <rect width="420" height="270" rx="16" fill="#e8c51f" stroke="{C}" stroke-width="4"/>
  <rect x="26" y="26" width="86" height="86" rx="6" fill="{C}"/>
  <text x="69" y="76" text-anchor="middle" font-size="18" fill="{B}" font-weight="bold">A20</text>
  <rect x="134" y="26" width="190" height="86" rx="10" fill="#fff" stroke="{C}" stroke-width="3"/>
  <text x="229" y="76" text-anchor="middle" font-size="18" fill="{C}">{t["ram"]}</text>
  <rect x="290" y="160" width="112" height="70" rx="6" fill="#fff" stroke="{C}" stroke-width="3"/>
  <polygon points="290,160 312,160 290,182" fill="{C}"/>
  <text x="346" y="202" text-anchor="middle" font-size="17" fill="{C}">{t["karta"]}</text>
  <path d="M229 112 C 229 180, 250 195, 284 195" fill="none" stroke="{C}" stroke-width="4"/>
  <polygon points="276,184 292,195 276,206" fill="{C}"/>
  <g fill="{C}">{"".join(f'<rect x="{26 + i * 22}" y="245" width="12" height="16" rx="2"/>' for i in range(11))}</g>
  <text x="210" y="320" text-anchor="middle" font-size="28" font-weight="bold" fill="{C}">{t["plyta"]}</text>
</g>
{kroki}
<text x="800" y="580" text-anchor="middle" font-size="22" fill="{J}">{t["dol"]}</text>
</svg>'''

for j, t in T.items():
    open(f"{sys.argv[1]}/netflash-baner-{j}.svg", "w").write(svg(t))
