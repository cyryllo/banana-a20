#!/bin/bash
# Wgrywa nowy obraz systemu na karte SD dzialajacej plytki Banana Pro (A20),
# bez wyjmowania karty. Do testow obrazow Armbiana i naszych systemow.
#
# CO: przez SSH zaklada na plytce maly system plikow w RAM (tmpfs), wrzuca tam
#     statyczny busybox i skrypt odbiornika, a potem wysyla obraz przez siec.
#     Plytka przelacza swoj system na tylko do odczytu, zapisuje obraz na karte,
#     liczy sume kontrolna (tego, co dostala, i tego, co odczyta z karty),
#     odsyla wynik i sama sie restartuje do nowego systemu.
# DLACZEGO z RAM: zapis nadpisuje system, z ktorego plytka wlasnie dziala.
#     Wszystko, co pracuje podczas zapisu (busybox, odbiornik), lezy w tmpfs,
#     wiec nie czyta niczego z karty, ktora wlasnie zmieniamy. Reszta systemu
#     moze sie w tym czasie wysypac i nic to nie szkodzi, bo potem jest restart.
#
# Ryzyko: jesli zapis przerwie sie w polowie (zasilanie, siec), karta nie
# uruchomi systemu i trzeba ja wyjac i nagrac na komputerze.
#
# Potrzebne na komputerze: ssh, curl, xz (dla .xz), zstd (dla .zst), python3.
# Na plytce: dowolny Armbian/Debian z siecia, dostep SSH jako root albo jako
# uzytkownik z sudo bez hasla.
#
# Przyklady:
#   ./wgraj-obraz.sh --plytka 192.168.0.238 --obraz ~/Pobrane/Armbian_26.11.3_Bananapipro_trixie_current_6.18.65_minimal.img.xz
#   ./wgraj-obraz.sh --plytka 192.168.0.238 --obraz /mnt/nas/obrazy/        # najnowszy obraz w katalogu
#   ./wgraj-obraz.sh --plytka 192.168.0.238 --obraz https://fi.mirror.armbian.de/incoming/igorpecovnik/bananapipro/archive/....img.xz
#
# Stale ustawienia mozna wpisac do ~/.config/wgraj-obraz.conf, np.:
#   PLYTKA=192.168.0.238
#   OBRAZ=/mnt/nas/obrazy/
#   KLUCZ=~/.ssh/banana-pro-test

set -euo pipefail

blad() {
	echo "BLAD: $*" >&2
	exit 1
}

pomoc() {
	cat << 'EOF'
Uzycie: wgraj-obraz.sh --plytka ADRES --obraz PLIK|KATALOG|URL [opcje]

  --plytka ADRES       adres IP albo nazwa plytki (SSH)
  --obraz CO           plik .img / .img.xz / .img.zst / .img.gz,
                       katalog (bierze najnowszy obraz) albo adres http(s)
  --uzytkownik NAZWA   konto SSH na plytce (domyslnie root)
  --klucz PLIK         klucz SSH (domyslnie ~/.ssh/banana-pro-test, jesli jest)
  --port N             port odbiornika na plytce (domyslnie 5555)
  --urzadzenie DEV     karta na plytce (domyslnie wykrywana: dysk z systemem)
  --bez-sprawdzania    nie odczytuj karty po zapisie (szybciej, mniej pewnie)
  --tak                bez pytania o potwierdzenie
  --pomoc              ta pomoc

Po udanym zapisie plytka sama sie restartuje. Swiezy obraz Armbiana:
logowanie root / 1234 i kreator pierwszego logowania.
EOF
}

# ---------------------------------------------------------------------------
# Ustawienia
# ---------------------------------------------------------------------------
PLYTKA=""
OBRAZ=""
UZYTKOWNIK="root"
KLUCZ=""
PORT=5555
URZADZENIE=""
SPRAWDZ=1
TAK=0

KONF="${XDG_CONFIG_HOME:-$HOME/.config}/wgraj-obraz.conf"
# shellcheck source=/dev/null
[[ -f "${KONF}" ]] && source "${KONF}"

while [[ $# -gt 0 ]]; do
	case "$1" in
		--plytka) PLYTKA="${2:?}"; shift 2 ;;
		--obraz) OBRAZ="${2:?}"; shift 2 ;;
		--uzytkownik) UZYTKOWNIK="${2:?}"; shift 2 ;;
		--klucz) KLUCZ="${2:?}"; shift 2 ;;
		--port) PORT="${2:?}"; shift 2 ;;
		--urzadzenie) URZADZENIE="${2:?}"; shift 2 ;;
		--bez-sprawdzania) SPRAWDZ=0; shift ;;
		--tak) TAK=1; shift ;;
		--pomoc | -h | --help) pomoc; exit 0 ;;
		*) blad "nieznana opcja: $1 (zobacz --pomoc)" ;;
	esac
done

[[ -n "${PLYTKA}" ]] || blad "podaj --plytka ADRES"
[[ -n "${OBRAZ}" ]] || blad "podaj --obraz PLIK|KATALOG|URL"
[[ "${PORT}" =~ ^[0-9]+$ ]] || blad "zly port: ${PORT}"
if [[ -n "${URZADZENIE}" && ! "${URZADZENIE}" =~ ^/dev/mmcblk[0-9]+$ ]]; then
	blad "--urzadzenie musi byc karta SD w postaci /dev/mmcblkN"
fi
KLUCZ="${KLUCZ/#\~/$HOME}"
if [[ -z "${KLUCZ}" && -f "$HOME/.ssh/banana-pro-test" ]]; then
	KLUCZ="$HOME/.ssh/banana-pro-test"
fi

PAMIEC="${XDG_CACHE_HOME:-$HOME/.cache}/wgraj-obraz"
mkdir -p "${PAMIEC}"

# CO: osobny plik znanych kluczy SSH tylko dla plytki testowej.
# DLACZEGO: po kazdym wgraniu plytka ma nowy klucz SSH. Wpis kasujemy po
#     udanym zapisie, wiec nastepne polaczenie nie konczy sie ostrzezeniem
#     o zmianie klucza, a glowny ~/.ssh/known_hosts zostaje nietkniety.
ZNANE="${PAMIEC}/known_hosts"
SSH_OPCJE=(-o BatchMode=yes -o ConnectTimeout=10 -o "UserKnownHostsFile=${ZNANE}" -o StrictHostKeyChecking=accept-new)
[[ -n "${KLUCZ}" ]] && SSH_OPCJE+=(-i "${KLUCZ}")

na_plytce() {
	ssh "${SSH_OPCJE[@]}" "${UZYTKOWNIK}@${PLYTKA}" "$@"
}

SUDO=""
[[ "${UZYTKOWNIK}" == "root" ]] || SUDO="sudo -n"

# ---------------------------------------------------------------------------
# Obraz: plik, katalog albo adres
# ---------------------------------------------------------------------------
if [[ "${OBRAZ}" =~ ^https?:// ]]; then
	# CO: pobranie do pamieci podrecznej (z wznawianiem), razem z suma .sha.
	# DLACZEGO nie strumieniem prosto na plytke: przy przerwanym pobieraniu
	#     karta zostalaby w polowie zapisana. Najpierw caly plik, potem zapis.
	NAZWA=$(basename "${OBRAZ%%\?*}")
	echo "Pobieranie ${NAZWA} ..."
	curl -fL --retry 3 -C - -o "${PAMIEC}/${NAZWA}" "${OBRAZ}" || blad "nie udalo sie pobrac ${OBRAZ}"
	curl -fsL -o "${PAMIEC}/${NAZWA}.sha" "${OBRAZ}.sha" 2> /dev/null || rm -f "${PAMIEC}/${NAZWA}.sha"
	PLIK="${PAMIEC}/${NAZWA}"
elif [[ -d "${OBRAZ}" ]]; then
	PLIK=$(find "${OBRAZ}" -maxdepth 1 -type f \( -name '*.img' -o -name '*.img.xz' -o -name '*.img.zst' -o -name '*.img.gz' \) \
		-printf '%T@ %p\n' | sort -n | tail -1 | cut -d' ' -f2-)
	[[ -n "${PLIK}" ]] || blad "brak obrazow (*.img, *.img.xz, *.img.zst, *.img.gz) w ${OBRAZ}"
	echo "Najnowszy obraz w katalogu: $(basename "${PLIK}")"
else
	PLIK="${OBRAZ/#\~/$HOME}"
fi
[[ -f "${PLIK}" ]] || blad "nie ma pliku ${PLIK}"

# CO: sprawdzenie sumy z pliku .sha / .sha256 obok obrazu (Armbian je publikuje).
for s in "${PLIK}.sha" "${PLIK}.sha256"; do
	[[ -f "${s}" ]] || continue
	echo "Sprawdzanie sumy kontrolnej z $(basename "${s}") ..."
	OCZEKIWANA=$(awk '{print tolower($1); exit}' "${s}")
	MAMY=$(sha256sum "${PLIK}" | cut -d' ' -f1)
	[[ "${OCZEKIWANA}" == "${MAMY}" ]] || blad "suma kontrolna pliku sie nie zgadza (plik uszkodzony albo niepelny)"
	echo "  zgodna"
	break
done

# CO: jak rozpakowac i ile bajtow bedzie mial obraz po rozpakowaniu.
case "${PLIK}" in
	*.xz)
		ROZPAKUJ=(xz -dc -T0)
		ROZMIAR=$(xz --robot -l "${PLIK}" | awk '$1 == "totals" {print $5}')
		;;
	*.zst)
		ROZPAKUJ=(zstd -dc)
		ROZMIAR=$(zstd -lv "${PLIK}" 2> /dev/null | sed -n 's/.*Decompressed Size:.*(\([0-9]*\) B).*/\1/p' | head -1)
		;;
	*.gz)
		ROZPAKUJ=(gzip -dc)
		ROZMIAR=""  # gzip nie zna rozmiaru powyzej 4 GB, sprawdzimy po zapisie
		;;
	*)
		ROZPAKUJ=(cat)
		ROZMIAR=$(stat -c %s "${PLIK}")
		;;
esac

# ---------------------------------------------------------------------------
# Statyczny busybox dla ARM (armhf) z Debiana, raz na zawsze w pamieci podrecznej
# ---------------------------------------------------------------------------
BUSYBOX="${PAMIEC}/busybox-armhf"
if [[ ! -x "${BUSYBOX}" ]]; then
	# DLACZEGO statyczny: dynamiczny czytalby biblioteki (libc) z karty, ktora
	#     wlasnie nadpisujemy. DLACZEGO z indeksu Debiana: numer wersji pakietu
	#     sie zmienia, a indeks podaje aktualna nazwe pliku i jego sume.
	echo "Pobieranie busybox-static (armhf) z Debiana ..."
	TMP=$(mktemp -d)
	trap 'rm -rf "${TMP}"' EXIT
	LUSTRO="https://deb.debian.org/debian"
	curl -fsSL -o "${TMP}/Packages.xz" "${LUSTRO}/dists/trixie/main/binary-armhf/Packages.xz" ||
		blad "nie udalo sie pobrac indeksu pakietow Debiana"
	read -r SCIEZKA SUMA < <(xz -dc "${TMP}/Packages.xz" | awk '
		/^Package: busybox-static$/ {p = 1}
		p && /^Filename:/ {f = $2}
		p && /^SHA256:/ {s = $2}
		p && /^$/ {print f, s; exit}')
	[[ -n "${SCIEZKA:-}" ]] || blad "nie znaleziono busybox-static w indeksie Debiana"
	curl -fsSL -o "${TMP}/bb.deb" "${LUSTRO}/${SCIEZKA}" || blad "nie udalo sie pobrac ${SCIEZKA}"
	[[ "$(sha256sum "${TMP}/bb.deb" | cut -d' ' -f1)" == "${SUMA}" ]] || blad "zla suma pakietu busybox-static"
	dpkg-deb -x "${TMP}/bb.deb" "${TMP}/x"
	install -m 755 "${TMP}/x/usr/bin/busybox" "${BUSYBOX}"
	echo "  $(basename "${SCIEZKA}")"
fi

# ---------------------------------------------------------------------------
# Rozpoznanie plytki
# ---------------------------------------------------------------------------
echo "Laczenie z ${UZYTKOWNIK}@${PLYTKA} ..."
INFO=$(na_plytce "${SUDO} sh -s" << 'ZDALNIE'
set -e
[ "$(id -u)" = 0 ] || { echo "BLAD=brak uprawnien root (sudo bez hasla)"; exit 0; }
echo "MODEL=$(tr -d '\000' < /proc/device-tree/model 2>/dev/null)"
echo "ARCH=$(uname -m)"
ROOTSRC=$(findmnt -n -o SOURCE /)
echo "ROOTSRC=${ROOTSRC}"
echo "DEV=/dev/$(lsblk -no PKNAME "${ROOTSRC}" 2>/dev/null | head -1)"
ZDALNIE
) || blad "nie udalo sie polaczyc przez SSH z ${UZYTKOWNIK}@${PLYTKA}"

wartosc() { sed -n "s/^$1=//p" <<< "${INFO}" | head -1; }
[[ -z "$(wartosc BLAD)" ]] || blad "$(wartosc BLAD)"
MODEL=$(wartosc MODEL)
ARCH=$(wartosc ARCH)
[[ "${ARCH}" == armv7l ]] || blad "plytka to ${ARCH}, skrypt jest dla A20 (armv7l)"
[[ -n "${URZADZENIE}" ]] || URZADZENIE=$(wartosc DEV)
[[ "${URZADZENIE}" =~ ^/dev/mmcblk[0-9]+$ ]] ||
	blad "system plytki nie jest na karcie SD (${URZADZENIE}), podaj --urzadzenie /dev/mmcblkN"

ROZMIAR_KARTY=$(na_plytce "${SUDO} blockdev --getsize64 ${URZADZENIE}") || blad "nie znam rozmiaru ${URZADZENIE}"
if [[ -n "${ROZMIAR}" ]] && ((ROZMIAR > ROZMIAR_KARTY)); then
	blad "obraz ($((ROZMIAR / 1048576)) MiB) jest wiekszy niz karta ($((ROZMIAR_KARTY / 1048576)) MiB)"
fi

if [[ -n "${ROZMIAR}" ]]; then
	OPIS_ROZMIARU="$((ROZMIAR / 1048576)) MiB po rozpakowaniu"
else
	OPIS_ROZMIARU="nieznany (sprawdzimy po zapisie)"
fi
cat << EOF

  Plytka:     ${PLYTKA} (${MODEL:-nieznany model})
  Karta:      ${URZADZENIE}, $((ROZMIAR_KARTY / 1048576)) MiB (system teraz z $(wartosc ROOTSRC))
  Obraz:      ${PLIK}
  Rozmiar:    ${OPIS_ROZMIARU}
  Sprawdzenie odczytem po zapisie: $([[ ${SPRAWDZ} == 1 ]] && echo tak || echo nie)

  Cala zawartosc karty ${URZADZENIE} na plytce zostanie zastapiona obrazem,
  a plytka uruchomi sie ponownie.

EOF
if [[ ${TAK} != 1 ]]; then
	read -r -p "Wpisz TAK, zeby kontynuowac: " ODP
	[[ "${ODP}" == "TAK" ]] || blad "przerwano"
fi

PORT_POTW=$((PORT + 1))

# ---------------------------------------------------------------------------
# Przygotowanie plytki: tmpfs, busybox, odbiornik
# ---------------------------------------------------------------------------
PACZKA=$(mktemp -d)
trap 'rm -rf "${PACZKA}" "${TMP:-}"' EXIT
cp "${BUSYBOX}" "${PACZKA}/busybox"

# CO: odbiornik uruchamiany przez "busybox nc -l -e" po polaczeniu komputera.
#     stdin = dane obrazu z sieci, stdout = odpowiedz do komputera.
cat > "${PACZKA}/odbior.sh" << EOF
#!/run/wgraj/busybox sh
BB=/run/wgraj/busybox
W=/run/wgraj
DEV=${URZADZENIE}
SPRAWDZ=${SPRAWDZ}
exec 2>> \$W/odbior.log

# CO: zamrozenie wszystkich programow starego systemu (cgroup freezer),
#     poza naszym odbiornikiem, ktory dziala w osobnym wgraj.slice.
# DLACZEGO: programy, ktore dalej czytaja pliki z karty w trakcie zapisu,
#     trafiaja na dane nowego obrazu. Obsluga ext4 uznaje to za blad i
#     zapisuje na karte swoj stary naglowek (superblok), na wierzch nowego
#     obrazu, nawet gdy system plikow jest tylko do odczytu. Tak zepsul sie
#     pierwszy test (2026-12-14). Zamrozone programy niczego nie czytaja.
for g in /sys/fs/cgroup/system.slice /sys/fs/cgroup/user.slice /sys/fs/cgroup/machine.slice; do
	[ -e "\$g/cgroup.freeze" ] && echo 1 > "\$g/cgroup.freeze"
done

# CO: wszystkie systemy plikow tylko do odczytu (sysrq "u").
# DLACZEGO: inaczej stary system moglby po zapisie dopisac na karte swoje
#     zalegle dane (dziennik, logi) i uszkodzic nowy obraz.
\$BB sync
echo u > /proc/sysrq-trigger
\$BB sleep 2

# CO: zapis na karte, a rownoczesnie suma kontrolna i liczba bajtow tego,
#     co przyszlo z sieci (tee rozdziela strumien na trzy).
# DLACZEGO osobne liczenie bajtow: busybox dd nie wypisuje ich liczby.
\$BB rm -f \$W/fifo \$W/fifo2
\$BB mkfifo \$W/fifo \$W/fifo2
\$BB sha256sum < \$W/fifo > \$W/suma &
\$BB wc -c < \$W/fifo2 > \$W/bajty &
\$BB tee \$W/fifo \$W/fifo2 | \$BB dd of="\$DEV" bs=4M iflag=fullblock conv=notrunc,fsync 2> \$W/dd.log
KOD=\$?
wait
SUMA=\$(\$BB cut -d' ' -f1 < \$W/suma)
BAJTY=\$(\$BB tr -dc 0-9 < \$W/bajty)

# CO: odczyt z karty i druga suma.
# DLACZEGO drop_caches: bez tego odczyt przyszedlby z pamieci podrecznej,
#     a nie z karty, i nie wykrylby wadliwej karty.
ODCZYT=-
if [ "\$KOD" = 0 ] && [ "\$SPRAWDZ" = 1 ] && [ -n "\$BAJTY" ]; then
	echo 3 > /proc/sys/vm/drop_caches
	ODCZYT=\$(\$BB head -c "\$BAJTY" "\$DEV" | \$BB sha256sum | \$BB cut -d' ' -f1)
fi
echo "WYNIK kod=\$KOD bajty=\${BAJTY:-0} suma=\${SUMA:--} odczyt=\$ODCZYT"
exec >&- <&-

# CO: restart do nowego systemu dopiero, gdy komputer potwierdzi, ze wszystko
#     sie zgadza (drugie polaczenie na porcie o 1 wiekszym, slowo RESTART).
# DLACZEGO potwierdzenie: tylko komputer wie, czy rozpakowanie obrazu skonczylo
#     sie bez bledu i czy sumy sie zgadzaja. Bez potwierdzenia plytka zostaje
#     wlaczona (system tylko do odczytu), mozna sprobowac jeszcze raz.
# DLACZEGO sysrq "b": zwykly reboot uruchamia programy z karty, a tam jest
#     juz nowy obraz. Systemy plikow sa tylko do odczytu, wiec nic nie ginie.
# DLACZEGO bez sync: dane sa juz na karcie (dd conv=fsync), a sync przed
#     restartem w pierwszym tescie najpewniej sie zawiesil i plytka zostala
#     ze starym systemem. Na zapas wlaczamy sprzetowy watchdog i nie
#     odswiezamy go: jesli restart przez sysrq nie zadziala, watchdog
#     zresetuje plytke po kilkunastu sekundach.
ODP=\$(\$BB timeout 120 \$BB nc -l -p ${PORT_POTW} < /dev/null)
if [ "\$ODP" = RESTART ]; then
	[ -e /dev/watchdog ] && exec 3> /dev/watchdog
	echo b > /proc/sysrq-trigger
	\$BB sleep 60
fi

# CO: bez potwierdzenia odmrazamy stary system, zeby dalo sie wejsc przez SSH
#     i sprobowac jeszcze raz (karta jest wtedy i tak do ponownego zapisu).
for g in /sys/fs/cgroup/system.slice /sys/fs/cgroup/user.slice /sys/fs/cgroup/machine.slice; do
	[ -e "\$g/cgroup.freeze" ] && echo 0 > "\$g/cgroup.freeze"
done
EOF

cat > "${PACZKA}/przygotuj.sh" << EOF
set -e
W=/run/wgraj
chmod 755 \$W/busybox \$W/odbior.sh

# CO: wylaczenie sprzetowego watchdoga, jesli pilnuje go systemd.
# DLACZEGO: podczas zapisu systemd moze sie zawiesic (jego pliki na karcie
#     sa nadpisywane), a wtedy watchdog zrestartowalby plytke w polowie
#     zapisu i karta bylaby do wyjecia.
WD=\$(systemctl show -p RuntimeWatchdogUSec --value 2>/dev/null || echo 0)
if [ -n "\$WD" ] && [ "\$WD" != 0 ]; then
	busctl set-property org.freedesktop.systemd1 /org/freedesktop/systemd1 \\
		org.freedesktop.systemd1.Manager RuntimeWatchdogUSec t 0
	sleep 1
fi
for s in /sys/class/watchdog/watchdog*/state; do
	[ -e "\$s" ] || continue
	if [ "\$(cat "\$s")" = active ]; then
		echo "BLAD: watchdog \$s jest wlaczony i trzyma go inny program, przerywam" >&2
		exit 1
	fi
done

# CO: wylaczenie wymiany (swap) na dyskach, zram zostaje.
# DLACZEGO: jadro mogloby zapisac strony pamieci na partycje wymiany na karcie
#     po tym, jak zapiszemy tam nowy obraz.
while read -r NAZWA RESZTA; do
	case "\$NAZWA" in
		Filename | /dev/zram*) ;;
		*) swapoff "\$NAZWA" ;;
	esac
done < /proc/swaps

# CO: odbiornik jako osobna usluga systemd.
# DLACZEGO systemd-run: proces nie moze zginac razem z sesja SSH.
# DLACZEGO --slice=wgraj: odbiornik musi byc poza system.slice i user.slice,
#     ktore zamrazamy na czas zapisu.
systemctl stop wgraj-obraz.service 2>/dev/null || true
systemctl reset-failed wgraj-obraz.service 2>/dev/null || true
systemd-run --quiet --unit=wgraj-obraz --slice=wgraj \$W/busybox nc -l -p ${PORT} -e \$W/odbior.sh
echo GOTOWE
EOF

echo "Przygotowanie plytki ..."
tar -C "${PACZKA}" -cf - busybox odbior.sh przygotuj.sh |
	na_plytce "${SUDO} sh -c 'set -e; mkdir -p /run/wgraj; mountpoint -q /run/wgraj || mount -t tmpfs -o size=32m,mode=700 tmpfs /run/wgraj; tar -x -C /run/wgraj; sh /run/wgraj/przygotuj.sh'" |
	grep GOTOWE > /dev/null || blad "przygotowanie plytki nie powiodlo sie (plytka nic jeszcze nie zapisala)"

# ---------------------------------------------------------------------------
# Wysylka obrazu i wynik
# ---------------------------------------------------------------------------
echo "Wysylanie obrazu ..."
IFS= read -r -d '' WYSYLKA << 'PYTHON' || true
# CO: wysyla obraz do odbiornika, liczy wlasna sume i porownuje z odpowiedzia.
# DLACZEGO Python: trzeba zamknac polaczenie tylko w strone plytki (shutdown),
#     zeby dd na plytce dostal koniec danych, a potem odebrac wynik tym samym
#     polaczeniem. Zwykly bash /dev/tcp tego nie potrafi.
import hashlib, socket, subprocess, sys, time

host, port, port_potw, rozmiar = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
rozpakuj = subprocess.Popen(sys.argv[5:], stdout=subprocess.PIPE)
sock = None
for _ in range(30):
    try:
        sock = socket.create_connection((host, port), timeout=5)
        break
    except OSError:
        time.sleep(1)
if sock is None:
    print("BLAD: odbiornik na plytce nie odpowiada", file=sys.stderr)
    rozpakuj.kill()
    sys.exit(2)
sock.settimeout(None)

suma = hashlib.sha256()
wyslane = 0
start = ostatni = time.monotonic()
wejscie = rozpakuj.stdout
while True:
    kawalek = wejscie.read(1 << 20)
    if not kawalek:
        break
    sock.sendall(kawalek)
    suma.update(kawalek)
    wyslane += len(kawalek)
    teraz = time.monotonic()
    if teraz - ostatni >= 1:
        ostatni = teraz
        mb = wyslane / 1048576
        tempo = mb / (teraz - start)
        cel = f" / {rozmiar / 1048576:.0f}" if rozmiar else ""
        print(f"\r  {mb:.0f}{cel} MiB, {tempo:.1f} MiB/s   ", end="", file=sys.stderr, flush=True)
print(f"\r  wyslano {wyslane / 1048576:.0f} MiB w {time.monotonic() - start:.0f} s          ", file=sys.stderr)

kod_rozpakowania = rozpakuj.wait()
sock.shutdown(socket.SHUT_WR)
print("Czekanie na koniec zapisu i sprawdzenie karty (moze potrwac kilka minut) ...", file=sys.stderr)
odpowiedz = b""
while True:
    dane = sock.recv(4096)
    if not dane:
        break
    odpowiedz += dane
sock.close()

wynik = {}
for linia in odpowiedz.decode(errors="replace").splitlines():
    if linia.startswith("WYNIK "):
        wynik = dict(p.split("=", 1) for p in linia.split()[1:])
if not wynik:
    print("BLAD: plytka nie odeslala wyniku (stan karty nieznany)", file=sys.stderr)
    sys.exit(1)

nasza = suma.hexdigest()
bledy = []
if kod_rozpakowania != 0:
    bledy.append(f"rozpakowanie obrazu na komputerze nie powiodlo sie (kod {kod_rozpakowania})")
if wynik.get("kod") != "0":
    bledy.append(f"dd na plytce zakonczyl sie kodem {wynik.get('kod')}")
if wynik.get("bajty") != str(wyslane):
    bledy.append(f"plytka zapisala {wynik.get('bajty')} bajtow, wyslano {wyslane}")
if wynik.get("suma") != nasza:
    bledy.append("suma odebranych danych sie nie zgadza")
if wynik.get("odczyt") not in ("-", nasza):
    bledy.append("suma odczytana z karty sie nie zgadza (wadliwa karta?)")
if bledy:
    for b in bledy:
        print("BLAD: " + b, file=sys.stderr)
    sys.exit(1)
print(f"  sha256 {nasza}", file=sys.stderr)

# CO: potwierdzenie dla plytki, ze moze sie zrestartowac.
for _ in range(30):
    try:
        with socket.create_connection((host, port_potw), timeout=5) as potw:
            potw.sendall(b"RESTART")
        break
    except OSError:
        time.sleep(1)
else:
    print("UWAGA: plytka nie odebrala potwierdzenia, zrestartuj ja recznie", file=sys.stderr)
print("  suma odebranych danych zgodna" + (", odczyt z karty zgodny" if wynik.get("odczyt") != "-" else ""), file=sys.stderr)
PYTHON
set +e
python3 -c "${WYSYLKA}" "${PLYTKA}" "${PORT}" "${PORT_POTW}" "${ROZMIAR:-0}" "${ROZPAKUJ[@]}" "${PLIK}"
WYNIK=$?
set -e

if [[ ${WYNIK} == 2 ]]; then
	blad "odbiornik nie odpowiada, karta nie zostala zmieniona (usluga wgraj-obraz na plytce: systemctl stop wgraj-obraz)"
elif [[ ${WYNIK} != 0 ]]; then
	cat >&2 << EOF

Zapis NIE powiodl sie, plytka NIE zostala zrestartowana.
Mozna sprobowac jeszcze raz, jesli SSH dalej dziala. Jesli nie, karte trzeba
wyjac i nagrac na komputerze.
EOF
	exit 1
fi

# CO: sprawdzenie, czy plytka naprawde sie zrestartowala: przez chwile
#     musi przestac odpowiadac na ping.
# DLACZEGO ping, a nie SSH: port SSH odpowiada nawet przy zamrozonym sshd
#     (polaczenie przyjmuje jadro), a ping tylko dziala do restartu.
echo "Sprawdzanie restartu plytki ..."
CISZA=0
for _ in $(seq 1 40); do
	if ping -c 1 -W 1 "${PLYTKA}" > /dev/null 2>&1; then
		CISZA=0
		sleep 1
	else
		CISZA=$((CISZA + 1))
		((CISZA >= 3)) && break
	fi
done
if ((CISZA < 3)); then
	cat >&2 << EOF

UWAGA: plytka dalej odpowiada, wyglada na to, ze sie nie zrestartowala.
Obraz jest na karcie i sprawdzony. Wylacz i wlacz zasilanie plytki.
EOF
fi

ssh-keygen -R "${PLYTKA}" -f "${ZNANE}" > /dev/null 2>&1 || true
cat << EOF

Gotowe. Plytka uruchamia sie z nowego obrazu.
Pierwszy start Armbiana trwa kilka minut (powiekszanie partycji).
Adres IP moze byc inny niz wczesniej (nowy system, nowy identyfikator DHCP).
Swiezy Armbian: ssh root@${PLYTKA}, haslo 1234, potem kreator.
EOF
