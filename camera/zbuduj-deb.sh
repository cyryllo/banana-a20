#!/bin/bash
# CO: buduje pakiet lemaker-camera_<wersja>_all.deb w katalogu dist/.
# Opiekun pakietu z git config albo ze zmiennych DEBFULLNAME i DEBEMAIL.
# DLACZEGO nakladka jako .dts, a nie .dtbo: kompiluje ja na plytce polecenie
# "lemaker-camera on", wiec mozna w niej cos zmienic (np. obrot obrazu).
set -euo pipefail

cd "$(dirname "$(readlink -f "$0")")"
NAZWA=lemaker-camera
WERSJA=1.0.0
IMIE=${DEBFULLNAME:-$(git config user.name 2>/dev/null || true)}
EMAIL=${DEBEMAIL:-$(git config user.email 2>/dev/null || true)}
[[ -n "${IMIE}" && -n "${EMAIL}" ]] || { echo "BLAD: ustaw DEBFULLNAME i DEBEMAIL (opiekun pakietu)" >&2; exit 1; }
sh -n lemaker-camera

ROBOCZY=$(mktemp -d)
trap 'rm -rf "${ROBOCZY}"' EXIT
R="${ROBOCZY}/${NAZWA}_${WERSJA}_all"

install -Dm755 lemaker-camera "${R}/usr/bin/${NAZWA}"
install -Dm644 bananapro-lemaker-camera.dts "${R}/usr/share/${NAZWA}/bananapro-lemaker-camera.dts"
install -Dm644 README.md "${R}/usr/share/doc/${NAZWA}/README.md"
install -Dm644 README.pl.md "${R}/usr/share/doc/${NAZWA}/README.pl.md"
install -Dm644 pakiet/copyright "${R}/usr/share/doc/${NAZWA}/copyright"

ROZMIAR=$(du -sk "${R}" | cut -f1)
mkdir -p "${R}/DEBIAN"
cat > "${R}/DEBIAN/control" << EOF
Package: ${NAZWA}
Version: ${WERSJA}
Architecture: all
Maintainer: ${IMIE} <${EMAIL}>
Installed-Size: ${ROZMIAR}
Depends: device-tree-compiler, v4l-utils, gstreamer1.0-tools, gstreamer1.0-plugins-base, gstreamer1.0-plugins-good, gstreamer1.0-plugins-bad
Section: video
Priority: optional
Homepage: https://github.com/cyryllo/banana-a20
Description: LeMaker camera (OV5640) on the Banana Pro
 Enables the LeMaker camera module on a Banana Pro with Armbian, takes
 photos and shows a live picture on the LCD or HDMI screen (text console).
 .
 After the installation run "sudo lemaker-camera on" and reboot.
EOF

# DLACZEGO prerm: bez pakietu nakladka zostalaby wlaczona i nie byloby
# polecenia, ktore ja wylacza. Przy aktualizacji pakietu zostaje bez zmian.
cat > "${R}/DEBIAN/prerm" << 'EOF'
#!/bin/sh
set -e
if [ "$1" = remove ] && [ -f /boot/armbianEnv.txt ]; then
	lemaker-camera off
fi
EOF
chmod 755 "${R}/DEBIAN/prerm"

mkdir -p dist
dpkg-deb --root-owner-group --build "${R}" dist/ > /dev/null
echo ">> dist/${NAZWA}_${WERSJA}_all.deb"
