#!/usr/bin/env python3
"""CO: zrzut ekranu prosto z bufora, ktory wyswietla sterownik obrazu (KMS/DRM).
DLACZEGO: RetroArch i inne programy bez X rysuja przez KMS; zwykle narzedzia do
zrzutow ich nie widza. Jadro pozwala rootowi pobrac aktualna ramke plaszczyzny
glownej (GETFB) i zmapowac ja (MAP_DUMB), bo to bufor "dumb" sterownika sun4i.
Uzycie (root): zrzut-drm.py plik.ppm [/dev/dri/card0]"""
import fcntl, mmap, os, re, struct, sys

def iowr(nr, rozmiar):
    return (3 << 30) | (rozmiar << 16) | (ord("d") << 8) | nr

GETFB = iowr(0xAD, 28)      # struct drm_mode_fb_cmd
MAP_DUMB = iowr(0xB3, 16)   # struct drm_mode_map_dumb

wyjscie = sys.argv[1]
karta = sys.argv[2] if len(sys.argv) > 2 else "/dev/dri/card0"
# CO: numer ramki na plaszczyznie glownej z debugfs (stan atomowy sterownika).
stan = open("/sys/kernel/debug/dri/0/state").read()
fb_id = int(re.search(r"plane\[\d+\]: plane-0\s+crtc=crtc-\d+\s+fb=(\d+)", stan).group(1))
fd = os.open(karta, os.O_RDWR)
buf = bytearray(struct.pack("7I", fb_id, 0, 0, 0, 0, 0, 0))
fcntl.ioctl(fd, GETFB, buf)
_, szer, wys, krok, bpp, glebia, uchwyt = struct.unpack("7I", buf)
m = bytearray(struct.pack("IIQ", uchwyt, 0, 0))
fcntl.ioctl(fd, MAP_DUMB, m)
przes = struct.unpack("IIQ", m)[2]
pam = mmap.mmap(fd, krok * wys, mmap.MAP_SHARED, mmap.PROT_READ, offset=przes)
dane = pam.read(krok * wys)
# CO: XRGB8888 (w pamieci B, G, R, X) -> PPM (R, G, B).
wiersze = []
for y in range(wys):
    w = dane[y * krok:y * krok + szer * 4]
    rgb = bytearray(szer * 3)
    rgb[0::3] = w[2::4]; rgb[1::3] = w[1::4]; rgb[2::3] = w[0::4]
    wiersze.append(bytes(rgb))
with open(wyjscie, "wb") as f:
    f.write(b"P6 %d %d 255\n" % (szer, wys))
    f.write(b"".join(wiersze))
print(f"{wyjscie}: {szer}x{wys}, ramka {fb_id}, {bpp} bpp")
