#!/bin/bash
# netflash: wgrywa nowy obraz systemu na karte SD dzialajacej plytki ARM
# (Banana Pro, plytki 64-bitowe), bez wyjmowania karty. Do testow obrazow
# Armbiana i naszych systemow. Opcje i komunikaty po angielsku.
#
# CO: przez SSH zaklada na plytce maly system plikow w RAM (tmpfs), wrzuca tam
#     statyczny busybox i skrypt odbiornika, a potem wysyla obraz przez siec.
#     Plytka zamraza programy starego systemu, przelacza systemy plikow na
#     tylko do odczytu, zapisuje obraz na karte, liczy sume kontrolna (tego,
#     co dostala, i tego, co odczyta z karty), odsyla wynik i po potwierdzeniu
#     z komputera sama sie restartuje do nowego systemu.
# DLACZEGO z RAM: zapis nadpisuje system, z ktorego plytka wlasnie dziala.
#     Wszystko, co pracuje podczas zapisu (busybox, odbiornik), lezy w tmpfs,
#     wiec nie czyta niczego z karty, ktora wlasnie zmieniamy.
#
# Ryzyko: jesli zapis przerwie sie w polowie (zasilanie, siec), karta nie
# uruchomi systemu i trzeba ja wyjac i nagrac na komputerze.
#
# Potrzebne na komputerze: ssh, curl, python3, xz (dla .xz), zstd (dla .zst).
# Na plytce: Armbian/Debian z systemd i siecia po kablu, SSH jako root albo
# jako uzytkownik z sudo, system uruchomiony z karty SD albo eMMC.
#
# Przyklady:
#   ./netflash.sh --board 192.168.0.182 --image ~/Downloads/Armbian_26.11.3_Bananapipro_trixie_current_6.18.65_minimal.img.xz
#   ./netflash.sh --board 192.168.0.182 --image /mnt/nas/images/        # najnowszy obraz w katalogu
#   ./netflash.sh --board 192.168.0.182 --image https://fi.mirror.armbian.de/incoming/igorpecovnik/bananapipro/archive/....img.xz
#
# Stale ustawienia mozna wpisac do ~/.config/netflash.conf, np.:
#   BOARD=192.168.0.182
#   IMAGE=/mnt/nas/images/
#   SSH_KEY=~/.ssh/banana-pro-test

set -euo pipefail

blad() {
	echo "ERROR: $*" >&2
	exit 1
}

pomoc() {
	cat << 'EOF'
Usage: netflash.sh --board ADDRESS --image FILE|FOLDER|URL [options]

Writes a new system image to the SD card (or eMMC) of a running ARM board
over the network, then restarts the board into it.

  --board ADDRESS     IP address or name of the board (SSH)
  --image WHAT        .img / .img.xz / .img.zst / .img.gz file,
                      a folder (the newest image in it) or an http(s) address
  --user NAME         SSH account on the board (default: root);
                      another account needs sudo
  --key FILE          SSH key (default: ~/.ssh/banana-pro-test if it exists)
  --port N            receiver port on the board (default: 5555, N+1 is
                      used for the restart confirmation)
  --device DEV        the card on the board (default: the disk the running
                      system is on, must be /dev/mmcblkN)
  --no-verify         do not read the card back after writing
  --yes               do not ask for confirmation
  --info              only show the board (no image needed), change nothing
  --machine           extra lines for other programs: "@netflash KEY=VALUE ..."
  --help              this help

Settings can also be put in ~/.config/netflash.conf
(BOARD=, IMAGE=, SSH_USER=, SSH_KEY=, PORT=).

Logging in with a password instead of a key: put it in the environment
variable NETFLASH_PASSWORD (also used for sudo).

After a successful write the board restarts by itself. A fresh Armbian
image: log in as root / 1234, then the first-login wizard.
EOF
}

# ---------------------------------------------------------------------------
# Ustawienia
# ---------------------------------------------------------------------------
BOARD=""
IMAGE=""
SSH_USER="root"
SSH_KEY=""
PORT=5555
DEVICE=""
VERIFY=1
YES=0
INFO_TYLKO=0
MASZYNOWO=0

KONF="${XDG_CONFIG_HOME:-$HOME/.config}/netflash.conf"
# shellcheck source=/dev/null
[[ -f "${KONF}" ]] && source "${KONF}"

while [[ $# -gt 0 ]]; do
	case "$1" in
		--board) BOARD="${2:?}"; shift 2 ;;
		--image) IMAGE="${2:?}"; shift 2 ;;
		--user) SSH_USER="${2:?}"; shift 2 ;;
		--key) SSH_KEY="${2:?}"; shift 2 ;;
		--port) PORT="${2:?}"; shift 2 ;;
		--device) DEVICE="${2:?}"; shift 2 ;;
		--no-verify) VERIFY=0; shift ;;
		--yes) YES=1; shift ;;
		--info) INFO_TYLKO=1; shift ;;
		--machine) MASZYNOWO=1; shift ;;
		--help | -h) pomoc; exit 0 ;;
		*) blad "unknown option: $1 (see --help)" ;;
	esac
done

[[ -n "${BOARD}" ]] || blad "give --board ADDRESS"
[[ -n "${IMAGE}" || ${INFO_TYLKO} == 1 ]] || blad "give --image FILE|FOLDER|URL"
[[ "${PORT}" =~ ^[0-9]+$ ]] || blad "bad port: ${PORT}"
if [[ -n "${DEVICE}" && ! "${DEVICE}" =~ ^/dev/mmcblk[0-9]+$ ]]; then
	blad "--device must be an SD card or eMMC, /dev/mmcblkN"
fi

# CO: linia dla programu z okienkiem (--machine), np. "@netflash stage=send percent=12".
# DLACZEGO osobne linie: zwykle komunikaty moga sie zmieniac, a program ma
#     czytac tylko te, ktore zaczynaja sie od @netflash.
# DLACZEGO "stop=": od poczatku zapisu przerwanie psuje karte, wiec program
#     musi wiedziec, kiedy zablokowac przycisk Stop.
maszyna() { [[ ${MASZYNOWO} == 0 ]] || echo "@netflash $*"; }
SSH_KEY="${SSH_KEY/#\~/$HOME}"
if [[ -z "${SSH_KEY}" && -f "$HOME/.ssh/banana-pro-test" ]]; then
	SSH_KEY="$HOME/.ssh/banana-pro-test"
fi

PAMIEC="${XDG_CACHE_HOME:-$HOME/.cache}/netflash"
mkdir -p "${PAMIEC}"

# CO: osobny plik znanych kluczy SSH tylko dla plytek testowych.
# DLACZEGO: po kazdym wgraniu plytka ma nowy klucz SSH. Wpis kasujemy po
#     udanym zapisie, wiec nastepne polaczenie nie konczy sie ostrzezeniem
#     o zmianie klucza, a glowny ~/.ssh/known_hosts zostaje nietkniety.
ZNANE="${PAMIEC}/known_hosts"
SSH_OPCJE=(-o ConnectTimeout=10 -o "UserKnownHostsFile=${ZNANE}" -o StrictHostKeyChecking=accept-new)
[[ -n "${SSH_KEY}" ]] && SSH_OPCJE+=(-i "${SSH_KEY}")

# CO: katalog roboczy na komputerze, kasowany na koncu.
ROBOCZY=$(mktemp -d)
trap 'rm -rf "${ROBOCZY}"' EXIT

# CO: logowanie haslem ze zmiennej NETFLASH_PASSWORD albo tylko kluczem.
# DLACZEGO zmienna i SSH_ASKPASS: haslo podane jako opcja byloby widoczne na
#     liscie procesow. ssh pyta o nie maly skrypt, ktory czyta je ze srodowiska.
if [[ -n "${NETFLASH_PASSWORD:-}" ]]; then
	export NETFLASH_PASSWORD
	printf '#!/bin/sh\nprintf "%%s\\n" "$NETFLASH_PASSWORD"\n' > "${ROBOCZY}/askpass"
	chmod 700 "${ROBOCZY}/askpass"
	export SSH_ASKPASS="${ROBOCZY}/askpass" SSH_ASKPASS_REQUIRE=force
	SSH_OPCJE+=(-o NumberOfPasswordPrompts=1)
else
	SSH_OPCJE+=(-o BatchMode=yes)
fi

na_plytce() {
	ssh "${SSH_OPCJE[@]}" "${SSH_USER}@${BOARD}" "$@"
}

# CO: polecenie jako root na plytce, standardowe wejscie trafia do polecenia.
# DLACZEGO haslo sudo pierwsza linia wejscia: "sudo -S" czyta tylko te linie,
#     reszta (skrypt, archiwum) idzie dalej. Dodajemy ja tylko wtedy, gdy sudo
#     naprawde pyta (SUDO_HASLO), inaczej trafilaby do polecenia.
SUDO=""
SUDO_HASLO=0
jako_root() {
	if [[ ${SUDO_HASLO} == 1 ]]; then
		{ printf '%s\n' "${NETFLASH_PASSWORD}"; cat; } | na_plytce "${SUDO} $*"
	else
		na_plytce "${SUDO} $*"
	fi
}

# ---------------------------------------------------------------------------
# Obraz: plik, katalog albo adres
# ---------------------------------------------------------------------------
przygotuj_obraz() {
	if [[ "${IMAGE}" =~ ^https?:// ]]; then
		# CO: pobranie do pamieci podrecznej (z wznawianiem), razem z suma .sha.
		# DLACZEGO nie strumieniem prosto na plytke: przy przerwanym pobieraniu
		#     karta zostalaby w polowie zapisana. Najpierw caly plik, potem zapis.
		NAZWA=$(basename "${IMAGE%%\?*}")
		echo "Downloading ${NAZWA} ..."
		curl -fL --retry 3 -C - -o "${PAMIEC}/${NAZWA}" "${IMAGE}" || blad "could not download ${IMAGE}"
		curl -fsL -o "${PAMIEC}/${NAZWA}.sha" "${IMAGE}.sha" 2> /dev/null || rm -f "${PAMIEC}/${NAZWA}.sha"
		PLIK="${PAMIEC}/${NAZWA}"
	elif [[ -d "${IMAGE}" ]]; then
		PLIK=$(find "${IMAGE}" -maxdepth 1 -type f \( -name '*.img' -o -name '*.img.xz' -o -name '*.img.zst' -o -name '*.img.gz' \) \
			-printf '%T@ %p\n' | sort -n | tail -1 | cut -d' ' -f2-)
		[[ -n "${PLIK}" ]] || blad "no images (*.img, *.img.xz, *.img.zst, *.img.gz) in ${IMAGE}"
		echo "Newest image in the folder: $(basename "${PLIK}")"
	else
		PLIK="${IMAGE/#\~/$HOME}"
	fi
	[[ -f "${PLIK}" ]] || blad "no such file: ${PLIK}"

	# CO: sprawdzenie sumy z pliku .sha / .sha256 obok obrazu (Armbian je publikuje).
	for s in "${PLIK}.sha" "${PLIK}.sha256"; do
		[[ -f "${s}" ]] || continue
		echo "Checking the checksum from $(basename "${s}") ..."
		OCZEKIWANA=$(awk '{print tolower($1); exit}' "${s}")
		MAMY=$(sha256sum "${PLIK}" | cut -d' ' -f1)
		[[ "${OCZEKIWANA}" == "${MAMY}" ]] || blad "the checksum of the file does not match (damaged or incomplete file)"
		echo "  OK"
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
}
ROZMIAR=""
PLIK=""
if [[ ${INFO_TYLKO} == 0 ]]; then
	maszyna stage=image stop=yes
	przygotuj_obraz
fi

# ---------------------------------------------------------------------------
# Rozpoznanie plytki
# ---------------------------------------------------------------------------
echo "Connecting to ${SSH_USER}@${BOARD} ..."
# CO: zmieniony klucz SSH plytki -> usuniecie starego wpisu i dalej.
# DLACZEGO: system na plytce mogl zostac wymieniony inaczej niz przez netflash
#     (karta nagrana w czytniku, inna plytka pod tym samym adresem). Plik
#     ${ZNANE} sluzy tylko plytkom testowym, glowny ~/.ssh/known_hosts nie jest ruszany.
# DLACZEGO wynik do zmiennej: przy pipefail "ssh | grep -q" zwraca blad ssh (255).
TEST_SSH=$(ssh "${SSH_OPCJE[@]}" "${SSH_USER}@${BOARD}" true 2>&1 || true)
if grep -q 'REMOTE HOST IDENTIFICATION HAS CHANGED' <<< "${TEST_SSH}"; then
	ssh-keygen -R "${BOARD}" -f "${ZNANE}" > /dev/null 2>&1 || true
	echo "  The board has a new SSH key (new system on the card), the old entry was removed."
fi
if [[ "${SSH_USER}" != root ]]; then
	SUDO="sudo -n"
	if [[ -n "${NETFLASH_PASSWORD:-}" ]] && ! na_plytce "sudo -n true" > /dev/null 2>&1; then
		SUDO="sudo -k -S -p ''"
		SUDO_HASLO=1
	fi
fi
KLIENT=$(na_plytce 'echo "$SSH_CLIENT"' 2> /dev/null) || blad "could not log in over SSH as ${SSH_USER}@${BOARD}"
INFO=$(jako_root "env KLIENT=${KLIENT%% *} sh -s" << 'ZDALNIE'
set -e
[ "$(id -u)" = 0 ] || { echo "BLAD=no root rights"; exit 0; }
echo "MODEL=$(tr -d '\000' < /proc/device-tree/model 2>/dev/null)"
echo "ARCH=$(uname -m)"
ROOTSRC=$(findmnt -n -o SOURCE /)
echo "ROOTSRC=${ROOTSRC}"
DEV=/dev/$(lsblk -no PKNAME "${ROOTSRC%%\[*}" 2>/dev/null | head -1)
echo "DEV=${DEV}"
echo "SIZE=$(blockdev --getsize64 "${DEV}" 2>/dev/null)"
echo "SYSTEM=$(. /etc/os-release; echo "${PRETTY_NAME}")"
[ ! -r /etc/armbian-release ] || echo "BOARDID=$(. /etc/armbian-release; echo "${BOARD}")"
# CO: karta sieciowa, przez ktora przyszlo to polaczenie SSH.
IP=${KLIENT%% *}
IFC=$(ip -o route get "${IP}" 2>/dev/null | sed -n 's/.* dev \([^ ]*\).*/\1/p')
[ ! -e "/sys/class/net/${IFC:-brak}/wireless" ] || echo "WIFI=${IFC}"
for t in systemd-run findmnt mountpoint tar; do
	command -v $t > /dev/null || echo "BLAD=$t is missing on the board"
done
[ -w /proc/sysrq-trigger ] || echo "BLAD=the kernel of the board has no sysrq"
[ -e /sys/fs/cgroup/system.slice/cgroup.freeze ] || echo "BLAD=the system of the board is too old (cgroup v2 needed)"
ZDALNIE
) || blad "could not log in over SSH as ${SSH_USER}@${BOARD}, or no root rights there"

wartosc() { sed -n "s/^$1=//p" <<< "${INFO}" | head -1; }
[[ -z "$(wartosc BLAD)" ]] || blad "$(wartosc BLAD)"
MODEL=$(wartosc MODEL)
ARCH=$(wartosc ARCH)
# DLACZEGO nie armv6l (Raspberry Pi 1 i Zero): busybox z Debiana armhf wymaga armv7.
case "${ARCH}" in
	armv7l) ARCH_DEB=armhf ;;
	aarch64) ARCH_DEB=arm64 ;;
	*) blad "the board is ${ARCH}, only armv7l and aarch64 are supported" ;;
esac
[[ -n "${DEVICE}" ]] || DEVICE=$(wartosc DEV)
[[ "${DEVICE}" =~ ^/dev/mmcblk[0-9]+$ ]] ||
	blad "the board's system is not on an SD card or eMMC (${DEVICE}), give --device /dev/mmcblkN"

ROZMIAR_KARTY=$(jako_root "blockdev --getsize64 ${DEVICE}" < /dev/null) || blad "cannot read the size of ${DEVICE}"
maszyna "arch=${ARCH}"
maszyna "device=${DEVICE}"
maszyna "size=${ROZMIAR_KARTY}"
maszyna "model=${MODEL}"
maszyna "system=$(wartosc SYSTEM)"
maszyna "board=$(wartosc BOARDID)"
if [[ ${INFO_TYLKO} == 1 ]]; then
	cat << EOF

  Board:      ${BOARD} (${MODEL:-unknown model}, ${ARCH})
  System:     $(wartosc SYSTEM)
  Card:       ${DEVICE}, $((ROZMIAR_KARTY / 1048576)) MiB (system now on $(wartosc ROOTSRC))
  Network:    $([[ -n "$(wartosc WIFI)" ]] && echo "Wi-Fi (netflash needs a cable)" || echo cable)
EOF
	maszyna "network=$([[ -n "$(wartosc WIFI)" ]] && echo wifi || echo cable)"
	exit 0
fi
# DLACZEGO nie przez Wi-Fi: na czas zapisu programy na plytce sa zamrozone,
#     takze ten, ktory odnawia klucze Wi-Fi. Zerwane polaczenie w polowie zapisu
#     oznacza karte do nagrania w czytniku.
[[ -z "$(wartosc WIFI)" ]] || blad "the board is connected over Wi-Fi ($(wartosc WIFI)), connect it with a cable"
if [[ -n "${ROZMIAR}" ]] && ((ROZMIAR > ROZMIAR_KARTY)); then
	blad "the image ($((ROZMIAR / 1048576)) MiB) is bigger than the card ($((ROZMIAR_KARTY / 1048576)) MiB)"
fi

if [[ -n "${ROZMIAR}" ]]; then
	OPIS_ROZMIARU="$((ROZMIAR / 1048576)) MiB unpacked"
else
	OPIS_ROZMIARU="unknown (checked after writing)"
fi
# CO: ostrzezenie, gdy nazwa obrazu nie zawiera nazwy plytki.
# DLACZEGO tylko ostrzezenie: niektore obrazy pasuja do kilku plytek (obraz
#     Banana Pro dziala na Banana Pi), a nazwa pliku moze byc dowolna.
OSTRZEZENIE=""
ID=$(wartosc BOARDID)
NAZWA_OBRAZU=$(basename "${PLIK}")
if [[ -n "${ID}" && "${NAZWA_OBRAZU,,}" != *"_${ID,,}_"* ]]; then
	OSTRZEZENIE="
  WARNING: the image name does not contain the name of this board (${ID}).
  An image made for another board will not start.
"
	maszyna "warning=other-board"
fi
cat << EOF

  Board:      ${BOARD} (${MODEL:-unknown model})
  Card:       ${DEVICE}, $((ROZMIAR_KARTY / 1048576)) MiB (system now on $(wartosc ROOTSRC))
  Image:      ${PLIK}
  Size:       ${OPIS_ROZMIARU}
  Read back after writing: $([[ ${VERIFY} == 1 ]] && echo yes || echo no)
${OSTRZEZENIE}
  Everything on the card ${DEVICE} of the board will be replaced by the image,
  and the board will restart.

EOF
if [[ ${YES} != 1 ]]; then
	read -r -p "Type YES to continue: " ODP
	[[ "${ODP}" == "YES" ]] || blad "stopped"
fi

# ---------------------------------------------------------------------------
# Statyczny busybox z Debiana dla procesora plytki, raz na zawsze w pamieci podrecznej
# ---------------------------------------------------------------------------
BUSYBOX="${PAMIEC}/busybox-${ARCH_DEB}"
if [[ ! -x "${BUSYBOX}" ]]; then
	# DLACZEGO statyczny: dynamiczny czytalby biblioteki (libc) z karty, ktora
	#     wlasnie nadpisujemy. DLACZEGO z indeksu Debiana: numer wersji pakietu
	#     sie zmienia, a indeks podaje aktualna nazwe pliku i jego sume.
	echo "Downloading busybox-static (${ARCH_DEB}) from Debian ..."
	TMP="${ROBOCZY}/busybox"
	mkdir "${TMP}"
	LUSTRO="https://deb.debian.org/debian"
	curl -fsSL -o "${TMP}/Packages.xz" "${LUSTRO}/dists/trixie/main/binary-${ARCH_DEB}/Packages.xz" ||
		blad "could not download the Debian package index"
	read -r SCIEZKA SUMA < <(xz -dc "${TMP}/Packages.xz" | awk '
		/^Package: busybox-static$/ {p = 1}
		p && /^Filename:/ {f = $2}
		p && /^SHA256:/ {s = $2}
		p && /^$/ {print f, s; exit}')
	[[ -n "${SCIEZKA:-}" ]] || blad "busybox-static not found in the Debian package index"
	curl -fsSL -o "${TMP}/bb.deb" "${LUSTRO}/${SCIEZKA}" || blad "could not download ${SCIEZKA}"
	[[ "$(sha256sum "${TMP}/bb.deb" | cut -d' ' -f1)" == "${SUMA}" ]] || blad "wrong checksum of busybox-static"
	dpkg-deb -x "${TMP}/bb.deb" "${TMP}/x"
	install -m 755 "${TMP}/x/usr/bin/busybox" "${BUSYBOX}"
	echo "  $(basename "${SCIEZKA}")"
fi

PORT_POTW=$((PORT + 1))

# ---------------------------------------------------------------------------
# Przygotowanie plytki: tmpfs, busybox, odbiornik
# ---------------------------------------------------------------------------
PACZKA="${ROBOCZY}/paczka"
mkdir "${PACZKA}"
cp "${BUSYBOX}" "${PACZKA}/busybox"

# CO: odbiornik uruchamiany przez "busybox nc -l -e" po polaczeniu komputera.
#     stdin = dane obrazu z sieci, stdout = odpowiedz do komputera.
cat > "${PACZKA}/receiver.sh" << EOF
#!/run/netflash/busybox sh
BB=/run/netflash/busybox
W=/run/netflash
DEV=${DEVICE}
VERIFY=${VERIFY}
exec 2>> \$W/receiver.log

# CO: zamrozenie wszystkich programow starego systemu (cgroup freezer),
#     poza naszym odbiornikiem, ktory dziala w osobnym netflash.slice.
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

# CO: partycje starego systemu tylko do odczytu na poziomie urzadzenia.
# DLACZEGO: obsluga ext4 w jadrze (watek jadra, nie da sie go zamrozic) widzi pod
#     soba nagle inny system plikow i zapisuje na karte informacje o bledzie
#     (superblok, metadane), takze przy montowaniu tylko do odczytu. Tak dwa
#     razy zepsul sie poprawnie zapisany i sprawdzony obraz (2026-12-19, bloki
#     4 KiB nr 1024 i 132096). ext4 nie zapisuje bledu, gdy jego urzadzenie jest
#     tylko do odczytu. dd pisze na cala karte (\$DEV), ktorej to nie blokuje.
for P in "\$DEV"p*; do
	[ -b "\$P" ] && \$BB blockdev --setro "\$P"
done

# CO: zapis na karte, a rownoczesnie suma kontrolna i liczba bajtow tego,
#     co przyszlo z sieci (tee rozdziela strumien na trzy).
# DLACZEGO osobne liczenie bajtow: busybox dd nie wypisuje ich liczby.
\$BB rm -f \$W/fifo \$W/fifo2
\$BB mkfifo \$W/fifo \$W/fifo2
\$BB sha256sum < \$W/fifo > \$W/sum &
\$BB wc -c < \$W/fifo2 > \$W/bytes &
\$BB tee \$W/fifo \$W/fifo2 | \$BB dd of="\$DEV" bs=4M iflag=fullblock conv=notrunc,fsync 2> \$W/dd.log
KOD=\$?
wait
SUMA=\$(\$BB cut -d' ' -f1 < \$W/sum)
BAJTY=\$(\$BB tr -dc 0-9 < \$W/bytes)

# CO: poprawka liczby bajtow dla obrazow powyzej 4 GB.
# DLACZEGO: busybox wc -c na 32-bitowym ARM liczy modulo 2^32 (obraz 5 GB dal
#     755 MB i falszywy blad odczytu). dd podaje liczbe pelnych blokow 4 MiB,
#     wiec wiadomo, w ktorym przedziale 4 MiB lezy wynik; brakujace
#     wielokrotnosci 2^32 dodajemy (arytmetyka powloki jest 64-bitowa).
PELNE=\$(\$BB sed -n 's/^\([0-9]*\)+[0-9]* records in\$/\1/p' \$W/dd.log | \$BB head -n 1)
if [ -n "\$BAJTY" ] && [ -n "\$PELNE" ]; then
	DOLNA=\$((PELNE * 4194304))
	# DLACZEGO warunek: na 64-bitowej plytce wynik jest od razu dobry.
	if [ "\$BAJTY" -lt "\$DOLNA" ]; then
		BAJTY=\$((BAJTY + (DOLNA / 4294967296) * 4294967296))
		[ "\$BAJTY" -lt "\$DOLNA" ] && BAJTY=\$((BAJTY + 4294967296))
	fi
fi

# CO: odczyt z karty i druga suma.
# DLACZEGO drop_caches: bez tego odczyt przyszedlby z pamieci podrecznej,
#     a nie z karty, i nie wykrylby wadliwej karty.
ODCZYT=-
if [ "\$KOD" = 0 ] && [ "\$VERIFY" = 1 ] && [ -n "\$BAJTY" ] && [ -n "\$PELNE" ]; then
	echo 3 > /proc/sys/vm/drop_caches
	# DLACZEGO dd zamiast samego head -c: busybox head nie przyjmuje liczb
	#     powyzej 4 GB. Pelne bloki 4 MiB czyta dd, reszte (ponizej 4 MiB) head.
	RESZTA=\$((BAJTY - PELNE * 4194304))
	ODCZYT=\$( { \$BB dd if="\$DEV" bs=4M count="\$PELNE" 2> /dev/null
		\$BB dd if="\$DEV" bs=4M skip="\$PELNE" count=1 2> /dev/null | \$BB head -c "\$RESZTA"; } |
		\$BB sha256sum | \$BB cut -d' ' -f1)
fi
# CO: odlaczenie karty od starego systemu (odpiecie sterownika mmcblk).
# DLACZEGO: nawet z partycjami tylko do odczytu jadro moze jeszcze zapisac na
#     karte naglowek dziennika ext4 (jbd2 nie sprawdza trybu tylko do odczytu,
#     a warstwa blokowa tylko ostrzega). Po odpieciu karty kazdy taki zapis konczy
#     sie bledem w pamieci, a nowy obraz zostaje nietkniety. Restart (sysrq,
#     watchdog) dziala z RAM, a U-Boot po resecie wykrywa karte od nowa.
HOST=\$(\$BB readlink -f /sys/block/\${DEV##*/}/device/../../..)
odepnij_karte() {
	KARTA=\$(\$BB basename "\$(\$BB readlink -f /sys/block/\${DEV##*/}/device)")
	[ -n "\$KARTA" ] && [ -e /sys/bus/mmc/drivers/mmcblk/unbind ] &&
		echo "\$KARTA" > /sys/bus/mmc/drivers/mmcblk/unbind 2> /dev/null
}
# DLACZEGO nie zawsze od razu: gdy odczyt z karty sie nie zgadza, karta jest
#     jeszcze potrzebna do naprawy (polecenia SUMS, READ i WRITE nizej).
if [ "\$ODCZYT" = - ] || [ "\$ODCZYT" = "\$SUMA" ]; then odepnij_karte; fi
echo "RESULT code=\$KOD bytes=\${BAJTY:-0} sum=\${SUMA:--} readback=\$ODCZYT"
exec >&- <&-

# CO: restart do nowego systemu dopiero, gdy komputer potwierdzi, ze wszystko
#     sie zgadza (drugie polaczenie na porcie o 1 wiekszym, slowo RESTART).
# DLACZEGO potwierdzenie: tylko komputer wie, czy rozpakowanie obrazu skonczylo
#     sie bez bledu i czy sumy sie zgadzaja.
# DLACZEGO sysrq "b": zwykly reboot uruchamia programy z karty, a tam jest
#     juz nowy obraz. Systemy plikow sa tylko do odczytu, wiec nic nie ginie.
# DLACZEGO bez sync: dane sa juz na karcie (dd conv=fsync), a sync przed
#     restartem w pierwszym tescie najpewniej sie zawiesil i plytka zostala
#     ze starym systemem. Na zapas wlaczamy sprzetowy watchdog i nie
#     odswiezamy go: jesli restart przez sysrq nie zadziala, watchdog
#     zresetuje plytke po kilkunastu sekundach.
# DLACZEGO w petli: puste polaczenie (np. sprawdzanie portu) nie moze zuzyc
#     jedynej szansy na potwierdzenie, a przy naprawie polecen jest wiele.
#     Czekamy do 10 minut od ostatniego polecenia (command.sh zapisuje jego czas).
\$BB date +%s > \$W/last
while [ ! -e \$W/restart ]; do
	\$BB timeout 300 \$BB nc -l -p ${PORT_POTW} -e \$W/command.sh
	[ \$((\$(\$BB date +%s) - \$(\$BB cat \$W/last))) -ge 600 ] && break
done
if [ -e \$W/restart ]; then
	odepnij_karte
	# CO: na 64-bitowych plytkach odpiecie takze kontrolera karty.
	# DLACZEGO: szybkie karty (UHS) pracuja z napieciem 1,8 V, a po restarcie
	#     plytka zaczyna od 3,3 V i moze karty nie zobaczyc. Odpiecie
	#     kontrolera wylacza karcie zasilanie. A20 nie uzywa trybu 1,8 V.
	# DLACZEGO w tle: gdyby sie zawiesilo, restart i tak nastapi.
	if [ "${ARCH}" = aarch64 ] && [ -e "\$HOST/driver/unbind" ]; then
		( echo "\${HOST##*/}" > "\$HOST/driver/unbind" ) 2> /dev/null &
		\$BB sleep 3
	fi
	[ -e /dev/watchdog ] && exec 3> /dev/watchdog
	echo b > /proc/sysrq-trigger
	\$BB sleep 60
fi

# CO: bez potwierdzenia stary system zostaje zamrozony.
# DLACZEGO nie odmrazamy: po rozpoczeciu zapisu starego systemu na karcie juz
#     nie ma. Odmrozony nie dziala (SSH sie rozlacza), a jego obsluga ext4
#     zapisuje na karte stary superblok i psuje nowy obraz, takze poprawnie
#     zapisany (2026-12-19). Plytke trzeba wtedy wylaczyc i wlaczyc.
EOF

# CO: polecenia z komputera po zapisie, jedno na polaczenie:
#     SUMS OD ILE   sumy kontrolne kawalkow karty po 4 MiB
#     TAIL NR ILE   suma ostatniego, niepelnego kawalka (ILE bajtow)
#     READ NR       zawartosc kawalka (komputer pokazuje, ktore bloki sa zle)
#     WRITE NR      nowa zawartosc kawalka, zapisywana na karte
#     RESTART       wszystko sie zgadza, mozna uruchomic nowy system
# DLACZEGO: gdy odczyt z karty nie zgadza sie z obrazem, wystarczy poprawic zle
#     kawalki, bez wyjmowania karty i wgrywania calosci od nowa.
cat > "${PACZKA}/command.sh" << EOF
#!/run/netflash/busybox sh
BB=/run/netflash/busybox
W=/run/netflash
DEV=${DEVICE}
exec 2>> \$W/receiver.log
read -r CMD A B || exit 0
\$BB date +%s > \$W/last
case "\$CMD" in
	SUMS)
		echo 3 > /proc/sys/vm/drop_caches
		I=\$A
		while [ "\$I" -lt \$((A + B)) ]; do
			S=\$(\$BB dd if="\$DEV" bs=4M skip="\$I" count=1 2> /dev/null | \$BB sha256sum)
			echo "\$I \${S%% *}"
			I=\$((I + 1))
		done
		;;
	TAIL)
		echo 3 > /proc/sys/vm/drop_caches
		S=\$(\$BB dd if="\$DEV" bs=4M skip="\$A" count=1 2> /dev/null | \$BB head -c "\$B" | \$BB sha256sum)
		echo "\$A \${S%% *}"
		;;
	READ) \$BB dd if="\$DEV" bs=4M skip="\$A" count=1 2> /dev/null ;;
	WRITE)
		\$BB dd of="\$DEV" bs=4M seek="\$A" iflag=fullblock conv=notrunc,fsync
		echo "WRITTEN \$?"
		;;
	RESTART) echo 1 > \$W/restart ;;
esac
\$BB date +%s > \$W/last
EOF

cat > "${PACZKA}/prepare.sh" << EOF
set -e
W=/run/netflash
chmod 755 \$W/busybox \$W/receiver.sh \$W/command.sh
rm -f \$W/restart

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
		echo "ERROR: watchdog \$s is active and held by another program, stopping" >&2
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
# DLACZEGO --slice=netflash: odbiornik musi byc poza system.slice i user.slice,
#     ktore zamrazamy na czas zapisu.
systemctl stop netflash.service 2>/dev/null || true
systemctl reset-failed netflash.service 2>/dev/null || true
systemd-run --quiet --unit=netflash --slice=netflash \$W/busybox nc -l -p ${PORT} -e \$W/receiver.sh
echo READY
EOF

echo "Preparing the board ..."
maszyna stage=prepare stop=yes
tar -C "${PACZKA}" -cf - busybox receiver.sh command.sh prepare.sh |
	jako_root "sh -c 'set -e; mkdir -p /run/netflash; mountpoint -q /run/netflash || mount -t tmpfs -o size=32m,mode=700 tmpfs /run/netflash; tar -x -C /run/netflash; sh /run/netflash/prepare.sh'" |
	grep READY > /dev/null || blad "preparing the board failed (nothing was written yet)"

# ---------------------------------------------------------------------------
# Wysylka obrazu i wynik
# ---------------------------------------------------------------------------
echo "Sending the image ..."
maszyna stage=send stop=no percent=0
IFS= read -r -d '' WYSYLKA << 'PYTHON' || true
# CO: wysyla obraz do odbiornika, liczy wlasna sume i porownuje z odpowiedzia.
# DLACZEGO Python: trzeba zamknac polaczenie tylko w strone plytki (shutdown),
#     zeby dd na plytce dostal koniec danych, a potem odebrac wynik tym samym
#     polaczeniem. Zwykly bash /dev/tcp tego nie potrafi.
import hashlib, socket, subprocess, sys, time

host, port, port_potw, rozmiar = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
MASZYNOWO = sys.argv[5] == "1"
ROZPAKUJ = sys.argv[6:]


def maszyna(tekst):
    """CO: linia dla programu z okienkiem (--machine)."""
    if MASZYNOWO:
        print("@netflash " + tekst, flush=True)


rozpakuj = subprocess.Popen(ROZPAKUJ, stdout=subprocess.PIPE)
sock = None
for _ in range(30):
    try:
        sock = socket.create_connection((host, port), timeout=5)
        break
    except OSError:
        time.sleep(1)
if sock is None:
    print("ERROR: the receiver on the board does not answer", file=sys.stderr)
    rozpakuj.kill()
    sys.exit(2)
sock.settimeout(None)

KAWALEK = 4 << 20
suma = hashlib.sha256()
sumy = []           # sumy kolejnych kawalkow po 4 MiB, do ewentualnej naprawy
biezacy = hashlib.sha256()
wyslane = 0
start = ostatni = time.monotonic()
wejscie = rozpakuj.stdout
while True:
    # DLACZEGO read(1 MiB) z bufora: zwraca pelny 1 MiB (poza koncem obrazu),
    #     wiec 4 porcje to dokladnie jeden kawalek 4 MiB.
    kawalek = wejscie.read(1 << 20)
    if not kawalek:
        break
    sock.sendall(kawalek)
    suma.update(kawalek)
    biezacy.update(kawalek)
    wyslane += len(kawalek)
    if wyslane % KAWALEK == 0:
        sumy.append(biezacy.hexdigest())
        biezacy = hashlib.sha256()
    teraz = time.monotonic()
    if teraz - ostatni >= 1:
        ostatni = teraz
        mb = wyslane / 1048576
        tempo = mb / (teraz - start)
        cel = f" / {rozmiar / 1048576:.0f}" if rozmiar else ""
        if MASZYNOWO:
            maszyna(f"stage=send stop=no sent={wyslane}" + (f" percent={wyslane * 100 // rozmiar}" if rozmiar else ""))
        else:
            print(f"\r  {mb:.0f}{cel} MiB, {tempo:.1f} MiB/s   ", end="", file=sys.stderr, flush=True)
print(f"\r  sent {wyslane / 1048576:.0f} MiB in {time.monotonic() - start:.0f} s          ", file=sys.stderr)

RESZTA = wyslane % KAWALEK
if RESZTA:
    sumy.append(biezacy.hexdigest())    # ostatni, niepelny kawalek

kod_rozpakowania = rozpakuj.wait()
sock.shutdown(socket.SHUT_WR)
maszyna("stage=verify stop=no")
print("Waiting for the write to finish and the card to be checked (can take a few minutes) ...", file=sys.stderr)
odpowiedz = b""
while True:
    dane = sock.recv(4096)
    if not dane:
        break
    odpowiedz += dane
sock.close()

wynik = {}
for linia in odpowiedz.decode(errors="replace").splitlines():
    if linia.startswith("RESULT "):
        wynik = dict(p.split("=", 1) for p in linia.split()[1:])
if not wynik:
    print("ERROR: the board sent no result (state of the card unknown)", file=sys.stderr)
    sys.exit(1)

nasza = suma.hexdigest()
bledy = []
if kod_rozpakowania != 0:
    bledy.append(f"unpacking the image on the computer failed (code {kod_rozpakowania})")
if wynik.get("code") != "0":
    bledy.append(f"dd on the board ended with code {wynik.get('code')}")
if wynik.get("bytes") != str(wyslane):
    bledy.append(f"the board wrote {wynik.get('bytes')} bytes, {wyslane} were sent")
if wynik.get("sum") != nasza:
    bledy.append("the checksum of the received data does not match")
if bledy:
    for b in bledy:
        print("ERROR: " + b, file=sys.stderr)
    sys.exit(1)
print(f"  sha256 {nasza}", file=sys.stderr)



def polecenie(tekst, dane=b""):
    """CO: jedno polecenie dla command.sh na plytce, zwraca odpowiedz."""
    for _ in range(30):
        try:
            s = socket.create_connection((host, port_potw), timeout=5)
            break
        except OSError:
            time.sleep(1)
    else:
        raise OSError("the board does not answer")
    with s:
        s.settimeout(240)
        s.sendall(tekst.encode() + b"\n" + dane)
        s.shutdown(socket.SHUT_WR)
        odp = b""
        while True:
            d = s.recv(1 << 16)
            if not d:
                return odp
            odp += d


def zle_kawalki():
    """CO: porownuje cala karte z obrazem, zwraca numery roznych kawalkow."""
    zle, ile = [], len(sumy) - (1 if RESZTA else 0)
    # DLACZEGO po 32: krotkie polaczenia, widac postep i nie dziala limit czasu.
    for od in range(0, ile, 32):
        n = min(32, ile - od)
        odp = dict(l.split() for l in polecenie(f"SUMS {od} {n}").decode().splitlines())
        if len(odp) != n:
            raise OSError("incomplete answer from the board")
        zle += [i for i in range(od, od + n) if odp[str(i)] != sumy[i]]
        print(f"\r  checked {(od + n) * 4} / {ile * 4} MiB, different parts: {len(zle)}   ", end="", file=sys.stderr, flush=True)
    print(file=sys.stderr)
    if RESZTA and polecenie(f"TAIL {ile} {RESZTA}").decode().split() != [str(ile), sumy[ile]]:
        zle.append(ile)
    return zle


def napraw(zle):
    """CO: czyta obraz jeszcze raz i nadpisuje na karcie zle kawalki."""
    zrodlo = subprocess.Popen(ROZPAKUJ, stdout=subprocess.PIPE)
    try:
        for nr in range(max(zle) + 1):
            dobry = zrodlo.stdout.read(KAWALEK)
            if nr not in zle:
                continue
            if hashlib.sha256(dobry).hexdigest() != sumy[nr]:
                raise OSError("the image on the computer changed or cannot be read")
            # CO: numery roznych blokow 4 KiB. DLACZEGO: po nich widac przyczyne
            #     (pojedyncze bloki = dopisal je stary system, dlugie ciagi = karta).
            karta = polecenie(f"READ {nr}")
            bloki = [nr * 1024 + b // 4096 for b in range(0, len(dobry), 4096) if karta[b:b + 4096] != dobry[b:b + 4096]]
            opis = ", ".join(map(str, bloki[:12])) + (", ..." if len(bloki) > 12 else "")
            print(f"  part {nr}: {len(bloki)} different 4 KiB blocks" + (f" ({opis})" if bloki else " (reads correctly now)"), file=sys.stderr)
            odp = polecenie(f"WRITE {nr}", dobry).decode().split()
            if odp != ["WRITTEN", "0"]:
                raise OSError(f"writing part {nr} failed")
    finally:
        zrodlo.kill()
        zrodlo.wait()


# CO: odczyt z karty nie zgadza sie z obrazem: znalezc zle kawalki i je poprawic.
# DLACZEGO po naprawie znowu cala karta: restart tylko wtedy, gdy caly obraz
#     na karcie jest zgodny, a nie tylko poprawione miejsca.
if wynik.get("readback") not in ("-", nasza):
    maszyna("stage=repair stop=no")
    print("The data read back from the card does not match, reading the card again ...", file=sys.stderr)
    try:
        for proba in range(4):
            zle = zle_kawalki()
            if not zle:
                break
            if proba == 3 or len(zle) > 100:
                raise OSError(f"{len(zle)} parts still differ (faulty card?)")
            print(f"Writing {len(zle)} different parts again ...", file=sys.stderr)
            napraw(set(zle))
    except (OSError, ValueError, KeyError) as e:
        print(f"ERROR: the card does not match the image: {e}", file=sys.stderr)
        sys.exit(1)
    if proba == 0:
        print("  the second reading is correct, it was a one-time read error", file=sys.stderr)
    else:
        print("  the card was repaired", file=sys.stderr)

# CO: potwierdzenie dla plytki, ze moze sie zrestartowac.
try:
    polecenie("RESTART")
except OSError:
    print("WARNING: the board did not get the confirmation, restart it by hand", file=sys.stderr)
print("  checksum of the received data OK" + (", the card matches the image" if wynik.get("readback") != "-" else ""), file=sys.stderr)
PYTHON
set +e
python3 -c "${WYSYLKA}" "${BOARD}" "${PORT}" "${PORT_POTW}" "${ROZMIAR:-0}" "${MASZYNOWO}" "${ROZPAKUJ[@]}" "${PLIK}"
WYNIK=$?
set -e

if [[ ${WYNIK} == 2 ]]; then
	blad "the receiver does not answer, the card was not changed (on the board: systemctl stop netflash)"
elif [[ ${WYNIK} != 0 ]]; then
	cat >&2 << EOF

The write FAILED, the board was NOT restarted (its old system stays frozen).
Switch the board off, take the card out and write the image on a computer.
EOF
	exit 1
fi

# CO: sprawdzenie, czy plytka naprawde sie zrestartowala: przez chwile
#     musi przestac odpowiadac na ping.
# DLACZEGO ping, a nie SSH: port SSH odpowiada nawet przy zamrozonym sshd
#     (polaczenie przyjmuje jadro), a ping tylko dziala do restartu.
echo "Checking that the board restarts ..."
maszyna stage=restart stop=yes
CISZA=0
for _ in $(seq 1 40); do
	if ping -c 1 -W 1 "${BOARD}" > /dev/null 2>&1; then
		CISZA=0
		sleep 1
	else
		CISZA=$((CISZA + 1))
		((CISZA >= 3)) && break
	fi
done
if ((CISZA < 3)); then
	maszyna warning=no-restart
	cat >&2 << EOF

WARNING: the board still answers, it seems it did not restart.
The image is on the card and checked. Switch the board off and on.
EOF
fi

ssh-keygen -R "${BOARD}" -f "${ZNANE}" > /dev/null 2>&1 || true
maszyna stage=done stop=yes
cat << EOF

Done. The board is starting the new image.
The first start of Armbian takes a few minutes (the partition is enlarged).
The IP address may change (new system, new DHCP identifier).
Fresh Armbian: ssh root@${BOARD}, password 1234, then the wizard.
EOF
