#!/bin/bash
# Przerabia OFICJALNY obraz Armbian dla Banana Pro na nasz system:
# Arkada20 (konsola do gier), Bosman20 (host drukarki 3D), Ekranis Solo for A20
# (kiosk na jeden ekran) albo zwykly obraz z wlaczonym ekranem LeMaker.
#
# CO: rozpakowuje pobrany obraz .img.xz, powieksza go, wchodzi do systemu
#     (chroot z emulacja ARM przez QEMU), aktualizuje system (jadro i pakiety
#     z apt.armbian.com), uruchamia te same skrypty, ktorych
#     uzywa zbuduj-obraz-pr.sh (arkada20/customize-konsola.sh,
#     bosman20/customize-bosman20.sh), zmniejsza obraz z powrotem i zapisuje go
#     pod nazwa projektu.
# DLACZEGO z oficjalnego obrazu, a nie ze zrodel: baza jest dokladnie tym, co
#     Armbian wydal i co przetestowalismy jako opiekun plytki (jadro, U-Boot,
#     pakiety). W opisie wydania podajemy nazwe i sume kontrolna obrazu bazowego.
#
# Potrzebne: docker (konto w grupie docker) albo uruchomienie jako root,
# do tego qemu-user + qemu-user-binfmt (programy ARM w chroot).
#
# Przyklady:
#   ./przerob-obraz.sh --obraz https://dl.armbian.com/bananapipro/archive/Armbian_26.11.3_Bananapipro_trixie_current_6.18.65_minimal.img.xz --konsola --ekran 7
#   ./przerob-obraz.sh --obraz ~/Pobrane/Armbian_..._trixie_current_..._minimal.img.xz --klipper --ekran 7
#   ./przerob-obraz.sh --obraz ~/Pobrane/Armbian_..._trixie_current_..._minimal.img.xz --ekranis-solo ~/Projekty/ekranis-solo --ekran 7
#   ./przerob-obraz.sh --obraz ~/Pobrane/Armbian_..._resolute_current_..._xfce_desktop.img.xz --ekran 7-hdmi

set -euo pipefail

SKRYPT=$(realpath "${BASH_SOURCE[0]}")
REPO=$(dirname "$(dirname "${SKRYPT}")")
KONSOLA_DIR="${REPO}/arkada20"
BOSMAN_DIR="${REPO}/bosman20"
ESOLO_A20_DIR="${REPO}/ekranis-solo-a20"

blad() {
	echo "BLAD: $*" >&2
	exit 1
}

# =============================================================================
# Czesc 2: praca na obrazie, jako root (w kontenerze albo przez sudo).
# Ustawienia przychodza w pliku <praca>/ustawienia z czesci 1.
# =============================================================================
wewnatrz() {
	local PRACA="$1"
	# shellcheck source=/dev/null
	source "${PRACA}/ustawienia"
	local IMG="${PRACA}/obraz.img"
	local ROOT="${PRACA}/rootfs"
	# DLACZEGO globalne (bez local): pulapka EXIT dziala tez po wyjsciu z funkcji
	# (blad -> exit), a wtedy zmienne lokalne juz nie istnieja.
	LOOP=""
	MONTOWANIA=()

	sprzataj() {
		# CO: odmontowanie wszystkiego w odwrotnej kolejnosci i zwolnienie loop.
		# DLACZEGO w pulapce: przy bledzie w polowie nie moze zostac zamontowany
		# obraz ani zajete urzadzenie loop na komputerze.
		local i
		for ((i = ${#MONTOWANIA[@]} - 1; i >= 0; i--)); do
			umount -l "${MONTOWANIA[i]}" 2> /dev/null || true
		done
		MONTOWANIA=()
		[[ -n "${LOOP}" ]] && losetup -d "${LOOP}" 2> /dev/null || true
		LOOP=""
	}
	trap sprzataj EXIT

	# CO: polozenie partycji z systemem (ostatnia partycja obrazu).
	# DLACZEGO tylko MBR: obrazy Armbian dla sunxi maja tablice dos; przy GPT
	# obciecie pliku na koncu zniszczyloby zapasowy naglowek.
	sfdisk -d "${IMG}" | grep -q '^label: dos' || blad "obraz nie ma tablicy partycji MBR (dos)"
	local LINIA NR START
	LINIA=$(sfdisk -d "${IMG}" | grep '^.*obraz\.img[0-9]' | tail -1)
	NR=$(sed -E 's/^.*obraz\.img([0-9]+) .*/\1/' <<< "${LINIA}")
	START=$(sed -E 's/.*start= *([0-9]+).*/\1/' <<< "${LINIA}")
	echo ">> Partycja ${NR}, poczatek ${START}"

	# CO: powiekszenie pliku i partycji o MIEJSCE MB na instalowane pakiety.
	# DLACZEGO: oficjalny obraz ma system przyciety prawie na styk, a Arkada20
	# i Bosman20 dokladaja kilkaset MB do ponad 1 GB. Bosman20 z aktualizacja
	# systemu nie miescil sie w 3 GB (pobrane pakiety apt + kompilacja), stad 5 GB.
	truncate -s "+${MIEJSCE}M" "${IMG}"
	echo ", +" | sfdisk -q -N "${NR}" --no-reread --no-tell-kernel "${IMG}"

	# DLACZEGO loop z przesunieciem zamiast losetup -P: w kontenerze nie
	# powstaja wezly /dev/loopNp1 dla partycji.
	LOOP=$(losetup -f --show -o $((START * 512)) "${IMG}")
	e2fsck -fy "${LOOP}" > /dev/null || [[ $? -le 2 ]] || blad "e2fsck zglosil blad systemu plikow"
	resize2fs "${LOOP}" > /dev/null 2>&1 || blad "nie udalo sie powiekszyc systemu plikow"

	mkdir -p "${ROOT}"
	mount "${LOOP}" "${ROOT}"
	MONTOWANIA+=("${ROOT}")

	# CO: kontrola, czy to oficjalny Armbian dla plytki z A20.
	[[ -f "${ROOT}/etc/armbian-release" ]] || blad "to nie jest obraz Armbian (brak /etc/armbian-release)"
	local PLYTKA WERSJA_ARMBIAN WYDANIE JADRO WERSJA_BAZY JADRO_BAZY
	odczytaj_wersje() {
		PLYTKA=$(sed -n 's/^BOARD=//p' "${ROOT}/etc/armbian-release")
		WERSJA_ARMBIAN=$(sed -n 's/^VERSION=//p' "${ROOT}/etc/armbian-release")
		WYDANIE=$(sed -n 's/^VERSION_CODENAME=//p' "${ROOT}/etc/os-release")
		JADRO=$(ls -1 "${ROOT}/lib/modules" | sort -V | tail -1)
	}
	odczytaj_wersje
	WERSJA_BAZY="${WERSJA_ARMBIAN}"
	JADRO_BAZY="${JADRO}"
	echo ">> Armbian ${WERSJA_ARMBIAN}, plytka ${PLYTKA}, ${WYDANIE}, jadro ${JADRO}"
	case "${PLYTKA}" in
		bananapipro | bananapi) ;;
		*) blad "obraz jest dla plytki ${PLYTKA}, a ekrany LeMaker i nasze systemy sa dla Banana Pro/Banana Pi" ;;
	esac
	# DLACZEGO tylko trixie: RetroArch, rdzenie i pakiety Pythona Bosmana20 sa
	# zbudowane dla Debiana 13 (biblioteki, Python 3.13).
	# Ekranis Solo for A20: przegladarka cog (WPE WebKit) jest tylko w Debianie.
	if [[ -n "${PROJEKT}" ]]; then
		[[ "${WYDANIE}" == "trixie" ]] || blad "${PROJEKT} wymaga obrazu Debian trixie, a ten jest ${WYDANIE}"
	fi

	# CO: ekran LeMaker od pierwszego startu (linia overlays= jak w oficjalnym Armbian).
	# DLACZEGO 1080p przy 5" i 7-hdmi: LCD i HDMI dziela zegar PLL3, zegar LCD
	# pasuje tylko do 1080p/720p.
	if [[ "${EKRAN}" != "brak" ]]; then
		local ENV="${ROOT}/boot/armbianEnv.txt"
		[[ -f "${ENV}" ]] || blad "brak /boot/armbianEnv.txt w obrazie"
		sed -i -E 's/(^overlays=.*)\blemaker-lcd[0-9a-z-]*/\1/; s/^overlays= +/overlays=/' "${ENV}"
		if grep -q '^overlays=' "${ENV}"; then
			sed -i -E "s/^overlays=(.*)$/overlays=\1 lemaker-lcd${EKRAN}/; s/^overlays= +/overlays=/" "${ENV}"
		else
			echo "overlays=lemaker-lcd${EKRAN}" >> "${ENV}"
		fi
		if [[ "${EKRAN}" == "5" || "${EKRAN}" == "7-hdmi" ]] && ! grep -q '^extraargs=.*video=HDMI-A-1' "${ENV}"; then
			if grep -q '^extraargs=' "${ENV}"; then
				sed -i 's/^extraargs=.*/& video=HDMI-A-1:1920x1080@60/' "${ENV}"
			else
				echo "extraargs=video=HDMI-A-1:1920x1080@60" >> "${ENV}"
			fi
		fi
		[[ -f "${ROOT}/boot/dtb/overlay/sun7i-a20-lemaker-lcd${EKRAN}.dtbo" ]] ||
			echo "UWAGA: w obrazie nie ma nakladki sun7i-a20-lemaker-lcd${EKRAN}.dtbo" >&2
		echo ">> armbianEnv.txt: $(grep -E '^(overlays|extraargs)=' "${ENV}" | tr '\n' ' ')"
	fi

	if [[ -n "${SKRYPT_CHROOT}" || "${AKTUALIZUJ}" == "yes" || "${DEBY}" == "yes" ]]; then
		# CO: przygotowanie chroot: urzadzenia, proc, sys, pusty /run, DNS.
		local d
		for d in dev dev/pts proc sys run; do
			case "${d}" in
				dev)
					# CO: wlasny, maly /dev dla chroota (tylko podstawowe urzadzenia).
					# DLACZEGO nie --bind /dev: pakiety w chroot (udev) zmieniaja
					# wlasciciela plikow w /dev, a numery grup w obrazie sa inne niz
					# na komputerze (/dev/kvm tracilo grupe kvm, 2026-12-28).
					mount -t tmpfs -o mode=0755,nosuid tmpfs "${ROOT}/dev"
					mkdir "${ROOT}/dev/pts" "${ROOT}/dev/shm"
					chmod 1777 "${ROOT}/dev/shm"
					mknod -m 666 "${ROOT}/dev/null" c 1 3
					mknod -m 666 "${ROOT}/dev/zero" c 1 5
					mknod -m 666 "${ROOT}/dev/full" c 1 7
					mknod -m 666 "${ROOT}/dev/random" c 1 8
					mknod -m 666 "${ROOT}/dev/urandom" c 1 9
					mknod -m 666 "${ROOT}/dev/tty" c 5 0
					ln -s /proc/self/fd "${ROOT}/dev/fd"
					ln -s /proc/self/fd/0 "${ROOT}/dev/stdin"
					ln -s /proc/self/fd/1 "${ROOT}/dev/stdout"
					ln -s /proc/self/fd/2 "${ROOT}/dev/stderr"
					ln -s pts/ptmx "${ROOT}/dev/ptmx"
					;;
				dev/pts) mount -t devpts devpts "${ROOT}/dev/pts" -o gid=5,mode=620,ptmxmode=666 ;;
				proc) mount -t proc proc "${ROOT}/proc" ;;
				sys) mount -t sysfs sysfs "${ROOT}/sys" ;;
				run) mount -t tmpfs tmpfs "${ROOT}/run" ;;
			esac
			MONTOWANIA+=("${ROOT}/${d}")
		done
		# DLACZEGO podmiana resolv.conf: w obrazie to dowiazanie do resolvera
		# systemd, ktory w chroot nie dziala; oryginal wraca na koncu.
		mv "${ROOT}/etc/resolv.conf" "${ROOT}/etc/resolv.conf.przerob-obraz"
		cat /etc/resolv.conf > "${ROOT}/etc/resolv.conf"
		# DLACZEGO policy-rc.d: instalowane pakiety nie moga uruchamiac uslug
		# w chroot (samba, avahi itd. wystartowalyby na komputerze budujacym).
		printf '#!/bin/sh\nexit 101\n' > "${ROOT}/usr/sbin/policy-rc.d"
		chmod 0755 "${ROOT}/usr/sbin/policy-rc.d"
		# DLACZEGO kopia machine-id: kazda plytka ma dostac wlasny identyfikator
		# przy pierwszym starcie, instalacja pakietow nie moze go ustalic na stale.
		cp -a "${ROOT}/etc/machine-id" "${PRACA}/machine-id" 2> /dev/null || true
		local DBUS_ID_BYL=no
		[[ -e "${ROOT}/var/lib/dbus/machine-id" || -L "${ROOT}/var/lib/dbus/machine-id" ]] && DBUS_ID_BYL=yes

		w_chroot() {
			chroot "${ROOT}" /usr/bin/env -i HOME=/root TERM=xterm LANG=C.UTF-8 \
				DEBIAN_FRONTEND=noninteractive \
				PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin "$@"
		}

		if [[ "${AKTUALIZUJ}" == "yes" ]]; then
			# CO: aktualizacja systemu z apt.armbian.com i Debiana, przed instalacja projektu.
			# DLACZEGO: oficjalne obrazy wychodza rzadziej niz pakiety jadra; poprawki
			# dla A20 (bez simpledrm, drugi tor obrazu) sa w apt wczesniej niz w nowym
			# obrazie, a kazdy uzytkownik i tak dostalby je przez "apt upgrade".
			# DLACZEGO hold na U-Boot: zostaje bootloader dokladnie z oficjalnego
			# obrazu (ten, ktory testowalismy jako opiekun), aktualizacja go nie dotyka.
			echo ">> Aktualizuje system w chroot (emulacja ARM, potrwa)"
			local UBOOT
			UBOOT=$(w_chroot dpkg-query -W -f '${Status} ${Package}\n' 'linux-u-boot-*' 2> /dev/null |
				awk '/ installed /{print $NF}' || true)
			[[ -n "${UBOOT}" ]] && w_chroot apt-mark hold ${UBOOT} > /dev/null
			w_chroot apt-get update -q
			w_chroot apt-get -y -q -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold full-upgrade
			w_chroot apt-get -y -q autoremove --purge
			[[ -n "${UBOOT}" ]] && w_chroot apt-mark unhold ${UBOOT} > /dev/null
			odczytaj_wersje
			echo ">> Po aktualizacji: Armbian ${WERSJA_ARMBIAN}, jadro ${JADRO}"
			# CO: kontrola, czy jadro ma poprawke czarnego ekranu przy samym HDMI.
			# DLACZEGO: bez niej obraz z pulpitem i Ekranis Solo na HDMI pokazalyby
			# czarny ekran (simpledrm przejmuje obraz z U-Boota, armbian/build#11555).
			local KONFIG="${ROOT}/boot/config-${JADRO}"
			[[ -f "${KONFIG}" ]] || blad "brak ${KONFIG} po aktualizacji"
			grep -q '^# CONFIG_DRM_SIMPLEDRM is not set' "${KONFIG}" ||
				blad "jadro ${JADRO} ma jeszcze simpledrm (brak poprawki z armbian/build#11557)"
		fi

		# CO: pliki projektu w /tmp/overlay, tak samo jak przy budowaniu przez Armbian.
		rm -rf "${ROOT}/tmp/overlay"
		cp -r "${PRACA}/overlay" "${ROOT}/tmp/overlay"

		if [[ "${DEBY}" == "yes" ]]; then
			# CO: dodatkowe pakiety .deb z --deb (np. lemaker-screen).
			# DLACZEGO --install-recommends: Armbian domyslnie pomija polecane
			# pakiety, a okna naszych narzedzi ich potrzebuja (python3-gi, GTK, pkexec).
			echo ">> Instaluje pakiety: $(cd "${PRACA}/overlay/deb" && ls *.deb | tr '\n' ' ')"
			w_chroot /bin/sh -c 'apt-get install -y -q --install-recommends /tmp/overlay/deb/*.deb'
		fi

		if [[ -n "${SKRYPT_CHROOT}" ]]; then
			echo ">> Uruchamiam ${SKRYPT_CHROOT} w chroot (emulacja ARM, potrwa)"
			w_chroot /bin/bash "${SKRYPT_CHROOT}"
		fi
		w_chroot /usr/bin/apt-get clean

		# CO: sprzatanie po chroot, przywrocenie plikow obrazu.
		rm -rf "${ROOT}/tmp/overlay"
		rm -f "${ROOT}/usr/sbin/policy-rc.d"
		rm -f "${ROOT}/etc/resolv.conf"
		mv "${ROOT}/etc/resolv.conf.przerob-obraz" "${ROOT}/etc/resolv.conf"
		[[ -e "${PRACA}/machine-id" ]] && cp -a "${PRACA}/machine-id" "${ROOT}/etc/machine-id"
		[[ "${DBUS_ID_BYL}" == "no" ]] && rm -f "${ROOT}/var/lib/dbus/machine-id"
		rm -f "${ROOT}/root/.bash_history"
	fi

	# CO: informacja o obrazie bazowym w systemie (do zgloszen bledow i opisu wydania).
	{
		echo "projekt: ${PROJEKT:-armbian-lemaker}"
		echo "przerobiony: $(date -u +%F)"
		echo "obraz bazowy: ${BAZA_NAZWA}"
		echo "sha256 obrazu bazowego: ${BAZA_SHA}"
		echo "armbian w obrazie bazowym: ${WERSJA_BAZY}, jadro ${JADRO_BAZY}"
		echo "armbian po aktualizacji: ${WERSJA_ARMBIAN}, ${WYDANIE}, jadro ${JADRO}"
		echo "ekran: ${EKRAN}"
		[[ "${DEBY}" == "yes" ]] && echo "dodatkowe pakiety: $(cd "${PRACA}/overlay/deb" && ls *.deb | tr '\n' ' ')"
	} > "${ROOT}/etc/armbian-baza-przerobki.txt"

	# CO: dane dla czesci 1 (nazwa pliku wynikowego).
	printf 'WYDANIE=%s\nJADRO=%s\n' "${WYDANIE}" "${JADRO%%-*}" > "${PRACA}/wynik"

	sprzataj
	trap - EXIT

	# CO: zmniejszenie systemu plikow do zajetego miejsca, potem partycji i pliku.
	# DLACZEGO: obraz ma byc maly do pobrania; Armbian przy pierwszym starcie
	# (usluga armbian-resize-filesystem) i tak rozszerza system na cala karte.
	# resize2fs -M zostawia sam kilkaset MB wolnego, to wystarcza na pierwszy start.
	LOOP=$(losetup -f --show -o $((START * 512)) "${IMG}")
	trap sprzataj EXIT
	e2fsck -fy "${LOOP}" > /dev/null || [[ $? -le 2 ]] || blad "e2fsck zglosil blad systemu plikow"
	resize2fs -M "${LOOP}" > /dev/null 2>&1 || blad "nie udalo sie zmniejszyc systemu plikow"
	# DLACZEGO zerofree: w wolnych blokach zostaja resztki usunietych plikow
	# (pobrane pakiety apt itd.), przez ktore .img.xz bylby wiekszy.
	if command -v zerofree > /dev/null; then
		zerofree "${LOOP}"
	else
		echo "UWAGA: brak zerofree, obraz .xz bedzie wiekszy" >&2
	fi
	local BLOK BLOKI
	BLOK=$(dumpe2fs -h "${LOOP}" 2> /dev/null | sed -n 's/^Block size: *//p')
	BLOKI=$(dumpe2fs -h "${LOOP}" 2> /dev/null | sed -n 's/^Block count: *//p')
	sprzataj
	trap - EXIT
	local SEKTORY=$(((BLOKI * BLOK + 511) / 512))
	echo ",${SEKTORY}" | sfdisk -q -N "${NR}" --no-reread --no-tell-kernel "${IMG}"
	truncate -s $(((START + SEKTORY) * 512)) "${IMG}"
	echo ">> Obraz: $((($(stat -c %s "${IMG}") + 1048575) / 1048576)) MB"

	# DLACZEGO: w kontenerze pliki powstaja jako root, a maja nalezec do
	# uzytkownika, ktory uruchomil skrypt.
	chown -R "${WLASCICIEL}" "${PRACA}"
}

if [[ "${1:-}" == "--wewnatrz" ]]; then
	wewnatrz "$2"
	exit 0
fi

# =============================================================================
# Czesc 1: na komputerze, jako zwykly uzytkownik.
# =============================================================================
OBRAZ=""
EKRAN="brak"
KONSOLA="no"
KLIPPER="no"
ESOLO=""
GRY=""
MIEJSCE=5120
XZ="no"
AKTUALIZUJ="yes"
DEBY="no"
PAKIETY=()
WYJSCIE="${HOME}/armbian-przerobki"

pomoc() {
	cat <<- EOF
		Uzycie: $0 --obraz PLIK|URL [opcje]

		  -o, --obraz PLIK|URL  oficjalny obraz Armbian (.img.xz albo .img), plik albo adres
		                        (dl.armbian.com, fi.mirror.armbian.de/incoming/...)
		  -e, --ekran N         ekran od pierwszego startu: brak (domyslnie), 7, 7-hdmi albo 5
		  -g, --konsola         Arkada20 (obraz trixie minimal; najpierw ../arkada20/zbuduj-rdzenie.sh
		                        i ../arkada20/zbuduj-retroarch.sh)
		      --klipper         Bosman20 (obraz trixie minimal; najpierw ../bosman20/zbuduj-pakiety-python.sh)
		      --ekranis-solo DIR  Ekranis Solo for A20 (obraz trixie minimal); DIR = katalog
		                        repozytorium Ekranis Solo (z instaluj.sh)
		      --gry DIR         gry startowe dla Arkada20, DIR/<system>/plik; takiego obrazu nie publikuj
		  -m, --miejsce MB      ile miejsca dodac na czas instalacji (domyslnie ${MIEJSCE})
		  -w, --wyjscie DIR     katalog na pobrane i gotowe obrazy (domyslnie ${WYJSCIE})
		  -x, --xz              spakuj wynik do .img.xz
		      --bez-aktualizacji  nie aktualizuj systemu (zostaje jadro z obrazu bazowego)
		      --deb PLIK        dodatkowy pakiet .deb do zainstalowania (mozna podac kilka razy),
		                        np. ../lemaker-screen/dist/lemaker-screen_*_all.deb
		  -h, --pomoc           ta pomoc
	EOF
}

while [[ $# -gt 0 ]]; do
	case "$1" in
		-o | --obraz) OBRAZ="${2:-}"; shift 2 ;;
		-e | --ekran) EKRAN="${2:-}"; shift 2 ;;
		-g | --konsola) KONSOLA="yes"; shift ;;
		--klipper) KLIPPER="yes"; shift ;;
		--ekranis-solo) ESOLO="${2:-}"; shift 2 ;;
		--gry) GRY="${2:-}"; shift 2 ;;
		-m | --miejsce) MIEJSCE="${2:-}"; shift 2 ;;
		-w | --wyjscie) WYJSCIE="${2:-}"; shift 2 ;;
		-x | --xz) XZ="yes"; shift ;;
		--bez-aktualizacji) AKTUALIZUJ="no"; shift ;;
		--deb) PAKIETY+=("${2:-}"); DEBY="yes"; shift 2 ;;
		-h | --pomoc) pomoc; exit 0 ;;
		*) pomoc; blad "nieznana opcja: $1" ;;
	esac
done

[[ -n "${OBRAZ}" ]] || { pomoc; blad "podaj --obraz"; }
case "${EKRAN}" in
	brak | 7 | 7-hdmi | 5) ;;
	*) blad "nieznany ekran: ${EKRAN} (brak, 7, 7-hdmi albo 5)" ;;
esac
[[ "${MIEJSCE}" =~ ^[0-9]+$ ]] || blad "--miejsce to liczba MB"
SYSTEMY=0
[[ "${KONSOLA}" == "yes" ]] && SYSTEMY=$((SYSTEMY + 1))
[[ "${KLIPPER}" == "yes" ]] && SYSTEMY=$((SYSTEMY + 1))
[[ -n "${ESOLO}" ]] && SYSTEMY=$((SYSTEMY + 1))
[[ ${SYSTEMY} -le 1 ]] || blad "--konsola, --klipper i --ekranis-solo to rozne systemy, wybierz jeden"
[[ -n "${GRY}" && "${KONSOLA}" != "yes" ]] && blad "--gry dziala tylko z --konsola"
for p in xz sha256sum curl; do
	command -v "${p}" > /dev/null || blad "brak programu ${p}"
done
# DLACZEGO binfmt: bez rejestracji qemu-arm programy ARM w chroot sie nie uruchomia.
if [[ ${SYSTEMY} -eq 1 || "${AKTUALIZUJ}" == "yes" || "${DEBY}" == "yes" ]]; then
	[[ -e /proc/sys/fs/binfmt_misc/qemu-arm ]] ||
		blad "brak emulacji ARM (sudo apt install qemu-user qemu-user-binfmt)"
fi

mkdir -p "${WYJSCIE}/pobrane"

# CO: pobranie obrazu (z wznowieniem) i sprawdzenie sumy z pliku .sha Armbiana.
if [[ "${OBRAZ}" =~ ^https?:// ]]; then
	PLIK="${WYJSCIE}/pobrane/$(basename "${OBRAZ}")"
	echo ">> Pobieram ${OBRAZ}"
	curl -fL -C - -o "${PLIK}" "${OBRAZ}" || [[ -s "${PLIK}" ]] || blad "nie udalo sie pobrac obrazu"
	curl -fsSL -o "${PLIK}.sha" "${OBRAZ}.sha" || echo "UWAGA: brak pliku ${OBRAZ}.sha" >&2
	OBRAZ="${PLIK}"
fi
[[ -f "${OBRAZ}" ]] || blad "nie ma pliku ${OBRAZ}"
OBRAZ=$(realpath "${OBRAZ}")
BAZA_NAZWA=$(basename "${OBRAZ}")
echo ">> Licze sume kontrolna ${BAZA_NAZWA}"
BAZA_SHA=$(sha256sum "${OBRAZ}" | awk '{print $1}')
if [[ -f "${OBRAZ}.sha" ]]; then
	[[ "$(awk '{print $1; exit}' "${OBRAZ}.sha")" == "${BAZA_SHA}" ]] ||
		blad "suma kontrolna nie zgadza sie z ${BAZA_NAZWA}.sha (uszkodzony albo niepelny plik)"
	echo ">> Suma zgodna z plikiem .sha Armbiana"
fi

# DLACZEGO po nazwie: oficjalne obrazy maja w nazwie rodzaj (minimal / xfce_desktop),
# a Arkada20 i Bosman20 zajmuja caly ekran bez pulpitu.
if [[ ${SYSTEMY} -eq 1 ]]; then
	[[ "${BAZA_NAZWA}" == *_minimal.img* ]] || blad "Arkada20, Bosman20 i Ekranis Solo potrzebuja obrazu minimal (bez pulpitu)"
fi

PROJEKT=""
SKRYPT_CHROOT=""
PRACA=$(mktemp -d "${WYJSCIE}/praca.XXXXXX")
sprzataj_prace() { rm -rf "${PRACA}"; }
trap sprzataj_prace EXIT

# CO: pliki projektu do /tmp/overlay w obrazie (ten sam uklad co w zbuduj-obraz-pr.sh).
mkdir -p "${PRACA}/overlay"
if [[ "${DEBY}" == "yes" ]]; then
	mkdir -p "${PRACA}/overlay/deb"
	for d in "${PAKIETY[@]}"; do
		[[ -f "${d}" && "${d}" == *.deb ]] || blad "--deb: nie ma pliku .deb ${d}"
		cp "${d}" "${PRACA}/overlay/deb/"
	done
fi
if [[ "${KONSOLA}" == "yes" ]]; then
	PROJEKT="Arkada20"
	compgen -G "${KONSOLA_DIR}/rdzenie/*_libretro.so" > /dev/null ||
		blad "brak rdzeni, uruchom najpierw: ${KONSOLA_DIR}/zbuduj-rdzenie.sh"
	[[ -x "${KONSOLA_DIR}/retroarch-bin/retroarch" ]] ||
		blad "brak RetroArch, uruchom najpierw: ${KONSOLA_DIR}/zbuduj-retroarch.sh"
	K="${PRACA}/overlay/konsola"
	mkdir -p "${K}/rdzenie"
	cp -r "${KONSOLA_DIR}"/autoconfig "${KONSOLA_DIR}"/retroarch-bin "${K}/"
	cp "${KONSOLA_DIR}"/{customize-konsola.sh,retroarch.cfg,retroarch-konsola.service,konsola-reset-dotyku,konsola-listy,konsola-listy.service,konsola-listy.path,avahi-samba.service} "${K}/"
	# CO: ekran startowy (motyw Plymouth i grafiki z logo).
	mkdir -p "${K}/plymouth"
	cp "${KONSOLA_DIR}"/plymouth/arkada20.{plymouth,script} "${KONSOLA_DIR}"/logo/ekran-startowy-*.png "${KONSOLA_DIR}"/logo/piksel-*.png "${K}/plymouth/"
	cp "${KONSOLA_DIR}"/rdzenie/{*_libretro.so,WERSJE.txt} "${K}/rdzenie/"
	if [[ -n "${GRY}" ]]; then
		[[ -d "${GRY}" ]] || blad "nie ma katalogu z grami: ${GRY}"
		mkdir -p "${K}/gry"
		cp -r "${GRY}/." "${K}/gry/"
		echo ">> Gry startowe: $(find "${GRY}" -type f | wc -l) plikow (obrazu z grami nie publikuj)"
	fi
	SKRYPT_CHROOT=/tmp/overlay/konsola/customize-konsola.sh
fi
if [[ "${KLIPPER}" == "yes" ]]; then
	PROJEKT="Bosman20"
	compgen -G "${BOSMAN_DIR}/wheels/*.whl" > /dev/null ||
		blad "brak pakietow Pythona, uruchom najpierw: ${BOSMAN_DIR}/zbuduj-pakiety-python.sh"
	mkdir -p "${PRACA}/overlay/bosman20"
	cp -r "${BOSMAN_DIR}"/{customize-bosman20.sh,instaluj-stos.sh,systemctl-budowanie,wheels} "${PRACA}/overlay/bosman20/"
	SKRYPT_CHROOT=/tmp/overlay/bosman20/customize-bosman20.sh
fi
if [[ -n "${ESOLO}" ]]; then
	PROJEKT="Ekranis-Solo-A20"
	[[ -x "${ESOLO}/pakiet/zbuduj-deb.sh" ]] || blad "w ${ESOLO} nie ma pakiet/zbuduj-deb.sh (repozytorium Ekranis Solo)"
	# CO: pakiet .deb Ekranis Solo zbudowany z podanego katalogu i nasz skrypt dla A20.
	# DLACZEGO pakiet: Ekranis Solo ma wlasne repozytorium i dziala na roznych
	# plytkach; w obrazie jest tak samo jak po "apt install", da sie go zaktualizowac
	# nowa paczka. Tu sa tylko ustawienia obrazu dla Banana Pro.
	mkdir -p "${PRACA}/overlay/ekranis-solo"
	DEB=$("${ESOLO}/pakiet/zbuduj-deb.sh" | tail -1)
	cp "${DEB}" "${PRACA}/overlay/ekranis-solo/"
	cp "${ESOLO_A20_DIR}/customize-ekranis-solo.sh" "${PRACA}/overlay/"
	SKRYPT_CHROOT=/tmp/overlay/customize-ekranis-solo.sh
	echo ">> Ekranis Solo $(cat "${ESOLO}/WERSJA") z ${ESOLO} ($(git -C "${ESOLO}" describe --always --dirty 2> /dev/null || echo bez gita))"
fi

echo ">> Rozpakowuje obraz"
if [[ "${OBRAZ}" == *.xz ]]; then
	xz -dc -T0 "${OBRAZ}" > "${PRACA}/obraz.img"
else
	cp --sparse=always "${OBRAZ}" "${PRACA}/obraz.img"
fi

cat > "${PRACA}/ustawienia" <<- EOF
	EKRAN=$(printf '%q' "${EKRAN}")
	PROJEKT=$(printf '%q' "${PROJEKT}")
	SKRYPT_CHROOT=$(printf '%q' "${SKRYPT_CHROOT}")
	MIEJSCE=$(printf '%q' "${MIEJSCE}")
	AKTUALIZUJ=$(printf '%q' "${AKTUALIZUJ}")
	DEBY=$(printf '%q' "${DEBY}")
	BAZA_NAZWA=$(printf '%q' "${BAZA_NAZWA}")
	BAZA_SHA=$(printf '%q' "${BAZA_SHA}")
	WLASCICIEL=$(id -u):$(id -g)
EOF
cp "${SKRYPT}" "${PRACA}/przerob-obraz.sh"

# CO: czesc 2 jako root: bezposrednio, jesli skrypt dziala jako root, inaczej
# w kontenerze Dockera z dostepem do urzadzen loop.
# DLACZEGO kontener: montowanie obrazu wymaga roota, a konto w grupie docker
# moze to zrobic bez sudo (tak samo buduje obrazy compile.sh Armbiana).
# DLACZEGO chown takze po bledzie: inaczej katalog pracy z plikami roota
# zostalby na dysku i zwykly uzytkownik nie moglby go usunac.
# DLACZEGO --platform linux/amd64: lokalny obraz debian:trixie bywa nadpisany
# wersja ARM po budowaniu pakietow dla plytki.
if [[ ${EUID} -eq 0 ]]; then
	bash "${PRACA}/przerob-obraz.sh" --wewnatrz "${PRACA}"
else
	command -v docker > /dev/null || blad "uruchom jako root albo zainstaluj dockera"
	docker run --rm --privileged --platform linux/amd64 -e DEBIAN_FRONTEND=noninteractive -v /dev:/dev -v "${PRACA}:${PRACA}" debian:trixie \
		bash -c "apt-get update -qq && apt-get install -y -qq fdisk e2fsprogs zerofree > /dev/null && bash '${PRACA}/przerob-obraz.sh' --wewnatrz '${PRACA}'; s=\$?; chown -R $(id -u):$(id -g) '${PRACA}'; exit \$s"
fi

# CO: nazwa wyniku: Arkada20_<data>_bananapipro_trixie_<jadro>.img (jak przy
# zbuduj-obraz-pr.sh), a dla samego ekranu nazwa bazy z dopiskiem lemaker-lcdN.
# shellcheck source=/dev/null
source "${PRACA}/wynik"
if [[ -n "${PROJEKT}" ]]; then
	NAZWA="${PROJEKT}_$(date +%F)_bananapipro_${WYDANIE}_${JADRO}.img"
else
	# DLACZEGO nie nazwa bazy: po aktualizacji jadro i wersja Armbiana sa inne
	# niz w nazwie obrazu bazowego. Rodzaj (minimal, xfce_desktop) bierzemy z niej.
	RODZAJ=$(sed -E 's/.*_[0-9]+\.[0-9]+\.[0-9]+_(.*)\.img(\.xz)?$/\1/' <<< "${BAZA_NAZWA}")
	NAZWA="LeMaker-LCD_$(date +%F)_bananapipro_${WYDANIE}_${JADRO}_${RODZAJ}"
	[[ "${EKRAN}" != "brak" ]] && NAZWA="${NAZWA}_lcd${EKRAN}"
	NAZWA="${NAZWA}.img"
fi
mv "${PRACA}/obraz.img" "${WYJSCIE}/${NAZWA}"
{
	echo "obraz bazowy: ${BAZA_NAZWA}"
	echo "sha256 obrazu bazowego: ${BAZA_SHA}"
	echo "projekt: ${PROJEKT:-brak}, ekran: ${EKRAN}, jadro ${JADRO}, ${WYDANIE}"
} > "${WYJSCIE}/${NAZWA}.baza.txt"
cd "${WYJSCIE}"
if [[ "${XZ}" == "yes" ]]; then
	echo ">> Pakuje do ${NAZWA}.xz"
	xz -T0 -f "${NAZWA}"
	sha256sum "${NAZWA}.xz" > "${NAZWA}.xz.sha"
else
	sha256sum "${NAZWA}" > "${NAZWA}.sha"
fi

echo
echo ">> Gotowe: ${WYJSCIE}/${NAZWA}$([[ "${XZ}" == "yes" ]] && echo .xz)"
cat "${WYJSCIE}/${NAZWA}.baza.txt"
