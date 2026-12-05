#!/bin/bash
# Ekranis Solo for A20: kiosk na jeden ekran na Banana Pro (Armbian minimal, Debian 13).
# Uruchamiany w chroot oficjalnego obrazu przez przerob-obraz.sh --ekranis-solo.
# Pakiet Ekranis Solo (osobne repozytorium) jest tu widoczny w /tmp/overlay/ekranis-solo/.
#
# CO: instalacja Ekranis Solo z przegladarka cog, konto admin/ekranis z wymuszona
#     zmiana hasla, NetworkManager (Wi-Fi przez nmtui), nazwa ekranis-solo.local.

set -euo pipefail
SRC=/tmp/overlay/ekranis-solo
export DEBIAN_FRONTEND=noninteractive

# CO: Ekranis Solo: odtwarzacz (mpv), strona WWW (cog), panel WWW na porcie 80.
# DLACZEGO cog: WPE WebKit dziala z OpenGL ES 2.0, czyli z karta graficzna A20
# (Mali-400, sterownik lima). Chromium wymaga ES 3.0 i na A20 rysuje wszystko
# procesorem (sprawdzone na plytce 2026-12-05).
# DLACZEGO cog jawnie: Armbian nie instaluje pakietow z "Recommends".
apt-get update -qq
apt-get install -y -q --no-install-recommends cog "${SRC}"/ekranis-solo_*_all.deb

# CO: link "Kod zrodlowy" w stopce panelu (AGPL) prowadzi do opisu obrazu,
# gdzie jest archiwum zrodel dolaczone do wydania.
install -d /etc/systemd/system/ekranis-solo-panel.service.d
cat > /etc/systemd/system/ekranis-solo-panel.service.d/zrodlo.conf <<- 'EOF'
	[Service]
	Environment=EKRANIS_SOLO_ZRODLO=https://github.com/cyryllo/banana-a20/tree/master/ekranis-solo-a20
EOF

apt-get install -y -q --no-install-recommends network-manager sudo > /dev/null

# CO: konto admin/ekranis do SSH, zmiana hasla przy pierwszym logowaniu;
# root bez logowania haslem, bez kreatora Armbiana (jak w Arkada20 i Bosman20).
# DLACZEGO bez kreatora: kiosk ma od razu po starcie pokazywac ekran z adresem
# panelu, a kreator zajmowalby ekran pytaniami.
rm -f /root/.not_logged_in_yet
useradd -m -s /bin/bash -G sudo,netdev,video,audio admin
echo "admin:ekranis" | chpasswd
chage -d 0 admin
passwd -l root

# CO: siecia zarzadza NetworkManager (Wi-Fi: sudo nmtui).
# DLACZEGO wylaczone networkd: inaczej dwa programy zarzadzalyby tymi samymi kartami;
# wait-online czekalby przy starcie do 2 minut.
sed -i 's/renderer: networkd/renderer: NetworkManager/' /etc/netplan/*.yaml 2> /dev/null || true
systemctl disable systemd-networkd.service systemd-networkd-wait-online.service 2> /dev/null || true
systemctl enable NetworkManager.service

# CO: nazwa w sieci: panel pod http://ekranis-solo.local.
echo ekranis-solo > /etc/hostname
sed -i 's/^127\.0\.1\.1\s.*/127.0.1.1\tekranis-solo/' /etc/hosts
grep -q '^127\.0\.1\.1' /etc/hosts || printf '127.0.1.1\tekranis-solo\n' >> /etc/hosts

grep -q '"cog"' /etc/ekranis-solo/odtwarzacz.json || { echo "BLAD: Ekranis Solo nie wybral cog" >&2; exit 1; }
echo "ekranis-solo: $(dpkg-query -W -f='${Version}' ekranis-solo), cog $(dpkg-query -W -f='${Version}' cog), mpv $(dpkg-query -W -f='${Version}' mpv)"
