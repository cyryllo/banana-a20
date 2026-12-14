#!/usr/bin/env python3
"""Diagramy do README netflash, po angielsku i po polsku.

CO: rysuje trzy obrazki (przeglad, kroki, co dziala w czasie zapisu) jako SVG
    i PNG: diagram-NAZWA.svg/.png (angielski) i diagram-NAZWA-pl.svg/.png.
DLACZEGO wlasny generator zamiast Mermaid: GitHub rysuje Mermaid po swojemu
    i dluzsze napisy wychodzily poza ksztalty. Tu rozmiary pol sa ustawione
    recznie, a po narysowaniu Inkscape podaje prawdziwe wymiary kazdego
    napisu: skrypt sprawdza, czy kazdy tekst miesci sie w swoim polu i czy
    napisy przy strzalkach nie wchodza na zadne pole. Blad = brak obrazkow.

Uzycie: python3 generuj-diagramy.py   (potrzebny inkscape)
"""

import os
import subprocess
import sys

TU = os.path.dirname(os.path.abspath(__file__))
FONT = "DejaVu Sans"

KOLOR = {
    "pc": ("#e8f0fb", "#2f6fb4"),      # komputer: tlo, ramka
    "plytka": ("#e9f6ea", "#3a8f45"),  # plytka
    "ram": ("#e9f6ea", "#3a8f45"),
    "stary": ("#eeeeee", "#8a8f98"),   # zamrozony stary system
    "jadro": ("#fff6e0", "#c98a00"),
    "karta": ("#fdf0e6", "#c2611f"),
    "blad": ("#fdecec", "#c62828"),
    "grupa_pc": ("#f6f9fe", "#2f6fb4"),
    "grupa_plytka": ("#f5fbf5", "#3a8f45"),
}


class Rysunek:
    """Prosty zbior ksztaltow SVG z identyfikatorami do sprawdzania."""

    def __init__(self, szer, wys):
        self.szer, self.wys = szer, wys
        self.el = []
        self.pola = {}       # id pola -> (x, y, w, h), pola, w ktorych sa teksty
        self.grupy = set()   # pola-grupy (duze ramki), napisy moga na nich lezec
        self.teksty = []     # (id tekstu, id pola albo None)
        self.n = 0

    def _id(self, p):
        self.n += 1
        return f"{p}{self.n}"

    def pole(self, x, y, w, h, kolor, linie, rozmiar=15, gruby=False, grupa=False,
             tytul=None, mono=False):
        """Prostokat z wysrodkowanymi liniami tekstu (albo tytulem u gory dla grupy)."""
        tlo, ramka = KOLOR[kolor]
        pid = self._id("pole")
        self.pola[pid] = (x, y, w, h)
        if grupa:
            self.grupy.add(pid)
        self.el.append(f'<rect id="{pid}" x="{x}" y="{y}" width="{w}" height="{h}" rx="10" '
                       f'fill="{tlo}" stroke="{ramka}" stroke-width="{2 if grupa else 1.6}"/>')
        if tytul:
            self._tekst(x + w / 2, y + 26, tytul, 17, True, pid, ramka)
        if linie:
            krok = rozmiar * 1.35
            y0 = y + h / 2 - (len(linie) - 1) * krok / 2 + rozmiar * 0.35
            for i, linia in enumerate(linie):
                if mono:
                    # DLACZEGO od lewej: linie potoku maja byc wyrownane w kolumnie
                    self._tekst(x + 30, y0 + i * krok, linia, rozmiar, False, pid, "#1d1d1f",
                                kotwica="start", mono=True)
                else:
                    self._tekst(x + w / 2, y0 + i * krok, linia, rozmiar, gruby and i == 0, pid,
                                "#1d1d1f")
        return pid

    def _tekst(self, x, y, s, rozmiar, gruby, pid, kolor, kotwica="middle", mono=False):
        tid = self._id("tekst")
        s = s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
        rodzina = "DejaVu Sans Mono" if mono else FONT
        self.el.append(f'<text id="{tid}" x="{x}" y="{y}" font-family="{rodzina}" font-size="{rozmiar}" '
                       f'font-weight="{"bold" if gruby else "normal"}" fill="{kolor}" '
                       f'text-anchor="{kotwica}"{' xml:space="preserve"' if mono else ""}>{s}</text>')
        self.teksty.append((tid, pid))

    def napis(self, x, y, s, rozmiar=14, kotwica="middle", kolor="#333333", gruby=False):
        """Napis poza polem (przy strzalce): nie moze wchodzic na zadne pole."""
        self._tekst(x, y, s, rozmiar, gruby, None, kolor, kotwica)

    def strzalka(self, x1, y1, x2, y2, kolor="#444444", przerywana=False):
        kreska = ' stroke-dasharray="6,4"' if przerywana else ""
        self.el.append(f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{kolor}" '
                       f'stroke-width="2" marker-end="url(#grot)"{kreska}/>')

    def svg(self):
        return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{self.szer}" height="{self.wys}" '
                f'viewBox="0 0 {self.szer} {self.wys}">\n'
                '<defs><marker id="grot" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="6" '
                'markerHeight="6" orient="auto-start-reverse"><path d="M0,0 L10,5 L0,10 z" '
                'fill="#444444"/></marker></defs>\n'
                f'<rect width="{self.szer}" height="{self.wys}" fill="#ffffff"/>\n'
                + "\n".join(self.el) + "\n</svg>\n")


# ---------------------------------------------------------------------------
# Teksty w dwoch jezykach
# ---------------------------------------------------------------------------
T = {
    "en": {
        "pc": "Your computer", "plytka": "Banana Pro (running)",
        "obraz": ["Image file", "(disk, NAS share, download)"],
        "skrypt": ["netflash.sh"],
        "karta": ["SD card", "(the system being replaced)"],
        "ram": ["RAM disk (tmpfs)", "busybox + receiver"],
        "s1": "(1) SSH: prepare", "s2": "(2) image over the network",
        "s3": "(3) write, check twice",
        "s4": "(4) when both checksums match, the board restarts into the new system",
        "kroki_pc": "Computer", "kroki_pl": "Board",
        "kroki": [
            ("pc", "1. Check the .sha file next to the image"),
            ("pc", "2. SSH: board model, CPU, card and its size"),
            ("pc", "3. Summary, you type YES"),
            ("pc", "4. SSH: RAM disk, busybox, receiver"),
            ("pl", "5. Hardware watchdog and disk swap off"),
            ("pc", "6. Send the image over the network"),
            ("pl", "7. Freeze all programs of the old system"),
            ("pl", "8. All file systems read-only"),
            ("pl", "9. Write the image, count bytes, SHA-256"),
            ("pl", "10. Read the card back, second SHA-256"),
            ("pl", "11. Send the result to the computer"),
            ("pc", "12. Compare with its own checksum"),
        ],
        "ok": "13. All OK: send RESTART", "zle": "Error: unfreeze, no restart",
        "restart": "14. Restart (watchdog as backup)",
        "ping": "15. Wait until the board stops answering ping",
        "zgodne": "match", "niezgodne": "no match",
        "ram_t": "RAM (tmpfs /run/netflash): keeps working",
        "ram_l": ["busybox: static, no libraries from the card",
                  "receiver in its own netflash.slice"],
        "potok": ["image -> tee -> dd -> SD card",
                  "         tee -> sha256sum",
                  "         tee -> wc -c"],
        "stary_t": "Old system on the card: frozen",
        "stary_l": ["system.slice: sshd, journald, services",
                    "user.slice: logged-in users",
                    "file systems: read-only",
                    "nothing reads the card any more"],
        "jadro": ["Linux kernel (in RAM): network, SD card driver, sysrq, watchdog"],
        "karta2": ["SD card"],
    },
    "pl": {
        "pc": "Twój komputer", "plytka": "Banana Pro (działa)",
        "obraz": ["Plik obrazu", "(dysk, udział NAS, pobranie)"],
        "skrypt": ["netflash.sh"],
        "karta": ["Karta SD", "(system, który podmieniamy)"],
        "ram": ["Dysk w RAM (tmpfs)", "busybox + odbiornik"],
        "s1": "(1) SSH: przygotowanie", "s2": "(2) obraz przez sieć",
        "s3": "(3) zapis, dwa sprawdzenia",
        "s4": "(4) gdy obie sumy się zgadzają, płytka uruchamia się z nowego systemu",
        "kroki_pc": "Komputer", "kroki_pl": "Płytka",
        "kroki": [
            ("pc", "1. Sprawdzenie pliku .sha obok obrazu"),
            ("pc", "2. SSH: model, procesor, karta i jej rozmiar"),
            ("pc", "3. Podsumowanie, wpisujesz YES"),
            ("pc", "4. SSH: dysk w RAM, busybox, odbiornik"),
            ("pl", "5. Watchdog i swap na dyskach wyłączone"),
            ("pc", "6. Wysyłka obrazu przez sieć"),
            ("pl", "7. Zamrożenie programów starego systemu"),
            ("pl", "8. Systemy plików tylko do odczytu"),
            ("pl", "9. Zapis obrazu, liczba bajtów, SHA-256"),
            ("pl", "10. Odczyt karty, druga suma SHA-256"),
            ("pl", "11. Wysłanie wyniku do komputera"),
            ("pc", "12. Porównanie z własną sumą"),
        ],
        "ok": "13. Wszystko się zgadza: RESTART", "zle": "Błąd: odmrożenie, bez restartu",
        "restart": "14. Restart (watchdog na zapas)",
        "ping": "15. Czekanie, aż płytka przestanie odpowiadać",
        "zgodne": "zgodne", "niezgodne": "niezgodne",
        "ram_t": "RAM (tmpfs /run/netflash): działa dalej",
        "ram_l": ["busybox: statyczny, bez bibliotek z karty",
                  "odbiornik w osobnym netflash.slice"],
        "potok": ["obraz -> tee -> dd -> karta SD",
                  "         tee -> sha256sum",
                  "         tee -> wc -c"],
        "stary_t": "Stary system na karcie: zamrożony",
        "stary_l": ["system.slice: sshd, journald, usługi",
                    "user.slice: zalogowani użytkownicy",
                    "systemy plików: tylko do odczytu",
                    "nic już nie czyta karty"],
        "jadro": ["Jądro Linuksa (w RAM): sieć, sterownik karty SD, sysrq, watchdog"],
        "karta2": ["Karta SD"],
    },
}


def przeglad(t):
    r = Rysunek(1000, 410)
    r.pole(20, 40, 330, 300, "grupa_pc", None, grupa=True, tytul=t["pc"])
    r.pole(650, 40, 330, 300, "grupa_plytka", None, grupa=True, tytul=t["plytka"])
    r.pole(45, 95, 280, 75, "pc", t["obraz"], gruby=True)
    r.pole(45, 230, 280, 75, "pc", t["skrypt"], gruby=True)
    r.pole(675, 95, 280, 75, "karta", t["karta"], gruby=True)
    r.pole(675, 230, 280, 75, "ram", t["ram"], gruby=True)
    r.strzalka(185, 170, 185, 228)
    r.strzalka(325, 252, 673, 252)
    r.napis(500, 243, t["s1"])
    r.strzalka(325, 290, 673, 290)
    r.napis(500, 281, t["s2"])
    r.strzalka(745, 230, 745, 172)
    r.napis(755, 206, t["s3"], kotwica="start")
    r.napis(500, 385, t["s4"], rozmiar=15, gruby=True, kolor="#3a8f45")
    return r


def kroki(t):
    lewa, prawa, w, h, krok = 30, 550, 420, 42, 68
    r = Rysunek(1000, 90 + (len(t["kroki"]) + 3) * krok + 20)
    r.napis(lewa + w / 2, 40, t["kroki_pc"], rozmiar=18, gruby=True, kolor="#2f6fb4")
    r.napis(prawa + w / 2, 40, t["kroki_pl"], rozmiar=18, gruby=True, kolor="#3a8f45")
    r.el.append(f'<line x1="500" y1="55" x2="500" y2="{r.wys - 15}" stroke="#cccccc" '
                'stroke-width="1.5" stroke-dasharray="4,4"/>')
    y = 70
    poprz = None
    for strona, tekst in t["kroki"]:
        x = lewa if strona == "pc" else prawa
        r.pole(x, y, w, h, "pc" if strona == "pc" else "plytka", [tekst], rozmiar=15)
        if poprz:
            r.strzalka(poprz[0] + w / 2, poprz[1] + h, x + w / 2, y - 2)
        poprz = (x, y)
        y += krok
    # CO: krok 12 (porownanie) jest po lewej. Niezgodne sumy: pole bledu obok
    #     niego, po prawej. Zgodne: krok 13 pod nim, potem 14 po prawej, 15 po lewej.
    y12 = poprz[1]
    r.pole(prawa, y12, w, h, "blad", [t["zle"]], rozmiar=15)
    r.strzalka(lewa + w, y12 + h / 2, prawa - 2, y12 + h / 2, kolor="#c62828", przerywana=True)
    r.napis(500, y12 + h / 2 - 8, t["niezgodne"], rozmiar=13, kolor="#c62828")
    r.pole(lewa, y, w, h, "pc", [t["ok"]], rozmiar=15)
    r.strzalka(lewa + w / 2, y12 + h, lewa + w / 2, y - 2)
    r.napis(lewa + w / 2 + 10, y - 9, t["zgodne"], kotwica="start", rozmiar=13, kolor="#3a8f45")
    y2 = y + krok
    r.pole(prawa, y2, w, h, "plytka", [t["restart"]], rozmiar=15)
    r.strzalka(lewa + w, y + h / 2, prawa - 2, y2 + h / 2)
    y3 = y2 + krok
    r.pole(lewa, y3, w, h, "pc", [t["ping"]], rozmiar=15)
    r.strzalka(prawa, y2 + h / 2, lewa + w + 2, y3 + h / 2)
    return r


def zapis(t):
    r = Rysunek(1000, 520)
    r.pole(20, 30, 470, 280, "ram", None, grupa=True, tytul=t["ram_t"])
    r.pole(40, 75, 430, 70, "ram", t["ram_l"], rozmiar=14)
    r.pole(40, 160, 430, 130, "ram", t["potok"], rozmiar=14, mono=True)
    r.pole(510, 30, 470, 280, "stary", None, grupa=True, tytul=t["stary_t"])
    r.pole(530, 75, 430, 215, "stary", t["stary_l"], rozmiar=15)
    r.pole(20, 350, 960, 55, "jadro", t["jadro"], rozmiar=15)
    r.pole(400, 445, 200, 55, "karta", t["karta2"], gruby=True)
    r.strzalka(255, 310, 255, 348)
    r.strzalka(500, 405, 500, 443)
    return r


def sprawdz(svg_plik, r):
    """Prawdziwe wymiary napisow z Inkscape: tekst w polu, napisy poza polami."""
    wynik = subprocess.run(["inkscape", "--query-all", svg_plik], capture_output=True, text=True,
                           check=True).stdout
    bb = {}
    for linia in wynik.splitlines():
        cz = linia.split(",")
        if len(cz) == 5:
            bb[cz[0]] = tuple(float(v) for v in cz[1:])
    bledy = []
    margines = 4
    for tid, pid in r.teksty:
        tx, ty, tw, th = bb[tid]
        if tx < 0 or ty < 0 or tx + tw > r.szer or ty + th > r.wys:
            bledy.append(f"{tid} poza obrazkiem")
        if pid:
            px, py, pw, ph = r.pola[pid]
            if tx < px + margines or tx + tw > px + pw - margines or ty < py + 2 or ty + th > py + ph - 2:
                bledy.append(f"{tid} wychodzi poza {pid}")
            # tekst w polu nie moze tez wchodzic na inne pole lezace w tej grupie
            for qid, (qx, qy, qw, qh) in r.pola.items():
                if qid == pid or qid in r.grupy:
                    continue
                if tx < qx + qw and tx + tw > qx and ty < qy + qh and ty + th > qy:
                    bledy.append(f"{tid} wchodzi na {qid}")
        else:
            for qid, (qx, qy, qw, qh) in r.pola.items():
                if qid in r.grupy:
                    continue
                if tx < qx + qw and tx + tw > qx and ty < qy + qh and ty + th > qy:
                    bledy.append(f"napis {tid} wchodzi na {qid}")
    return bledy


def main():
    wszystkie_bledy = []
    for jezyk, t in T.items():
        dopisek = "" if jezyk == "en" else "-pl"
        for nazwa, funkcja in (("przeglad", przeglad), ("kroki", kroki), ("zapis", zapis)):
            r = funkcja(t)
            svg = os.path.join(TU, f"diagram-{nazwa}{dopisek}.svg")
            with open(svg, "w", encoding="utf-8") as f:
                f.write(r.svg())
            bledy = sprawdz(svg, r)
            if bledy:
                wszystkie_bledy += [f"{os.path.basename(svg)}: {b}" for b in bledy]
                continue
            subprocess.run(["inkscape", svg, "--export-type=png", f"--export-width={r.szer * 2}",
                            "--export-filename", svg[:-4] + ".png"], check=True,
                           capture_output=True)
            print("OK", os.path.basename(svg), "+ png")
    if wszystkie_bledy:
        print("\n".join(wszystkie_bledy), file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
