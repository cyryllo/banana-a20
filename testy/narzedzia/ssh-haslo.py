#!/usr/bin/env python3
"""CO: logowanie SSH na plytke testowa z haslem, bez klucza (np. swiezy obraz
z kontem z wymuszona zmiana hasla). Odpowiada na pytanie o haslo, wymuszona
zmiane hasla i haslo sudo, potem wykonuje polecenie.
Uzycie: HASLO_LOGOWANIA=... ssh-haslo.py UZYTKOWNIK@ADRES STARE NOWE "POLECENIE"
DLACZEGO pseudoterminal: ssh i passwd pytaja o haslo tylko przez terminal."""
import os, pty, re, select, sys, time

host, stare, nowe, polecenie = sys.argv[1:5]
argv = ["ssh", "-tt", "-o", "StrictHostKeyChecking=no", "-o", "UserKnownHostsFile=/dev/null",
        "-o", "PreferredAuthentications=password,keyboard-interactive",
        "-o", "PubkeyAuthentication=no", host, polecenie]
pid, fd = pty.fork()
if pid == 0:
    os.execvp("ssh", argv)
bufor, koniec = b"", time.time() + 90
while time.time() < koniec:
    r, _, _ = select.select([fd], [], [], 1)
    if not r:
        continue
    try:
        d = os.read(fd, 4096)
    except OSError:
        break
    if not d:
        break
    sys.stdout.write(d.decode(errors="replace")); sys.stdout.flush()
    bufor += d.lower()
    t = bufor.rstrip()
    odp = None
    if t.endswith(b"current password:"):
        odp = stare
    elif t.endswith(b"new password:"):
        odp = nowe
    elif re.search(rb"\[sudo\] password for [^:]*:$", t):
        odp = nowe
    elif t.endswith(b"password:"):
        odp = os.environ.get("HASLO_LOGOWANIA", stare)
    if odp is not None:
        os.write(fd, (odp + "\n").encode())
        bufor = b""
os.waitpid(pid, 0)
