#!/usr/bin/env python3
"""CO: wirtualna klawiatura (uinput) do naciskania klawiszy w programach bez X.
Uzycie (root): klawisz.py KOD [KOD ...]  (kody z linux/input-event-codes.h,
np. 28 = Enter, 103 = gora, 108 = dol, 105 = lewo, 106 = prawo, 45 = X, 44 = Z).
Kod z przyrostkiem :N trzyma klawisz N sekund, np. 106:2."""
import fcntl, os, struct, sys, time

UI_SET_EVBIT, UI_SET_KEYBIT = 0x40045564, 0x40045565
UI_DEV_CREATE, UI_DEV_DESTROY = 0x5501, 0x5502
EV_SYN, EV_KEY = 0, 1

fd = os.open("/dev/uinput", os.O_WRONLY | os.O_NONBLOCK)
fcntl.ioctl(fd, UI_SET_EVBIT, EV_KEY)
for k in range(1, 256):
    fcntl.ioctl(fd, UI_SET_KEYBIT, k)
# struct uinput_user_dev: nazwa[80], id (4 x u16), ff_effects_max, absmax/min/fuzz/flat[64]
dev = struct.pack("80sHHHHi", b"wirtualna-klawiatura", 3, 1, 1, 1, 0) + b"\0" * (4 * 64 * 4)
os.write(fd, dev)
fcntl.ioctl(fd, UI_DEV_CREATE)
time.sleep(2)  # DLACZEGO: program (udev) musi zauwazyc nowe urzadzenie

def zdarzenie(typ, kod, wart):
    t = time.time()
    os.write(fd, struct.pack("llHHi", int(t), int((t % 1) * 1e6), typ, kod, wart))

for arg in sys.argv[1:]:
    kod, _, czas = arg.partition(":")
    zdarzenie(EV_KEY, int(kod), 1); zdarzenie(EV_SYN, 0, 0)
    time.sleep(float(czas) if czas else 0.15)
    zdarzenie(EV_KEY, int(kod), 0); zdarzenie(EV_SYN, 0, 0)
    time.sleep(0.8)
time.sleep(0.5)
fcntl.ioctl(fd, UI_DEV_DESTROY)
