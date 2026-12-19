[English](README.md) | **Polski**

# Ekranis Solo for A20

Gotowy **obraz kiosku** dla LeMaker Banana Pro (Banana Pi Pro, Allwinner A20) z ekranem LeMaker. Nagraj go na kartę SD, podłącz płytkę do sieci, a pokaże Twoje filmy, zdjęcia albo stronę WWW na pełnym ekranie. Wszystko ustawiasz w panelu WWW na płytce: `http://ekranis-solo.local`.

Obraz to oficjalny **Armbian minimal (Debian 13 trixie)** dla Banana Pi Pro z zainstalowanym pakietem **Ekranis Solo**, zaktualizowany z repozytorium Armbiana (v1.1: Armbian 26.11.9, jądro 6.18.68). Jądro, U-Boot i pakiety systemu pochodzą z Armbiana, więc `apt upgrade` działa normalnie.

> **Ekranis Solo** to wersja na jeden ekran systemu **Ekranis**, który zarządza wieloma ekranami z jednego serwera. Ekranis Solo ma otwarty kod (AGPL-3.0): [github.com/cyryllo/Ekranis-solo](https://github.com/cyryllo/Ekranis-solo). Kod pełnego Ekranisa przechodzi ostatnie testy i niedługo też trafi na GitHuba autora.

<table>
<tr>
<td width="50%"><img src="zrzuty/panel-pl.png" alt="Panel Ekranis Solo"><br><sub>Panel: stan ekranu, co wyświetlać, pliki w kolejności playlisty</sub></td>
<td width="50%"><img src="zrzuty/logowanie-pl.png" alt="Logowanie"><br><sub>Logowanie z podpowiedzią domyślnych danych</sub></td>
</tr>
</table>

## Co dostajesz

- playlistę filmów (MP4, MKV, MOV, WEBM) i zdjęć (JPG, PNG, GIF, WEBP) w pętli albo jedną stronę WWW na pełnym ekranie
- **ekran dotykowy**: na ekranie z dotykiem (ekrany LeMaker 5" i 7") strony WWW reagują na stuknięcia jak na telefonie, więc można zbudować własny interfejs w HTML (przyciski, menu, kiosk informacyjny); w trybie playlisty dotyk nic nie robi
- **własną stronę WWW jako ZIP** wgrywaną w panelu i przykładowy interfejs dotykowy (kafelki, ekrany szczegółów, powrót na start): jak go napisać, opisuje [Własna strona WWW i interfejs dotykowy](https://github.com/cyryllo/Ekranis-solo/blob/main/docs/strony-www.pl.md)
- panel WWW: wgrywanie, podgląd, kolejność i usuwanie plików, czas zdjęcia, obrót, dźwięk, adres strony, ponowne uruchomienie ekranu, zmiana hasła (po angielsku i po polsku)
- bez pulpitu: odtwarzacz (mpv) i przeglądarka (cog, WPE WebKit) rysują prosto na ekranie; cog korzysta z grafiki A20 (OpenGL ES 2.0)
- ekran 7" włączony od pierwszego startu; gdy nie ma czego wyświetlać, na ekranie jest adres panelu i adres IP
- stronę pokazową z lekkimi animacjami: `http://ekranis-solo.local/static/demo/index.html`

## Pierwsze uruchomienie

1. Pobierz najnowszy `Ekranis-Solo-A20_...img.xz` ze strony [Releases](https://github.com/cyryllo/banana-a20/releases?q=ekranis-solo-a20) i nagraj go na kartę SD (USBImager, balenaEtcher albo `xz -dc <obraz>.img.xz | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync`).
2. Podłącz ekran 7" i **kabel sieciowy**, włóż kartę, włącz zasilanie. Po około minucie na ekranie pojawi się „Ekranis Solo”, adres panelu i adres IP.
3. Otwórz **http://ekranis-solo.local** (albo `http://<adres IP>`) w przeglądarce na komputerze lub telefonie w tej samej sieci.
4. Zaloguj się domyślnymi danymi z tabeli niżej i ustaw nowe hasło.
5. Wgraj filmy i zdjęcia albo wybierz **Stronę WWW** i wpisz jej adres. Ekran zmieni się w ciągu kilku sekund.

**Domyślne dane logowania** (oba miejsca proszą o nowe hasło przy pierwszym logowaniu):

| Gdzie | Użytkownik | Hasło |
|---|---|---|
| panel WWW `http://ekranis-solo.local` | `admin` | `ekranis` |
| SSH `ssh admin@ekranis-solo.local` | `admin` | `ekranis` |

Root nie loguje się hasłem, używaj `sudo`.

## Wi-Fi

Zaloguj się przez SSH (przy podłączonym kablu) i uruchom `sudo nmtui` → **Activate a connection**, wybierz sieć, wpisz hasło. Płytka ją zapamięta, potem kabel można odłączyć.

## Wybór ekranu

Przez SSH zmień `/boot/armbianEnv.txt` (`sudo nano /boot/armbianEnv.txt`) i uruchom płytkę ponownie:

| Linia | Ekran |
|---|---|
| `overlays=lemaker-lcd7` | LeMaker 7" (domyślnie) |
| `overlays=lemaker-lcd5` | LeMaker 5" |
| `overlays=lemaker-lcd7-hdmi` | 7" razem z monitorem HDMI; dopisz też `extraargs=video=HDMI-A-1:1920x1080@60` |
| bez `lemaker-lcd...` w linii `overlays=` | samo HDMI (jeszcze nie sprawdzone) |

Albo zainstaluj [lemaker-screen](../lemaker-screen/README.pl.md) i użyj `sudo lemaker-screen set 5`.

## Wskazówki

- Przygotuj filmy w rozdzielczości ekranu (1024x600 dla 7", 800x480 dla 5"). A20 dekoduje filmy programowo: 1024x576 przy 30 kl/s gra płynnie, 1280x720 gubi część klatek.
- Na własnych stronach animuj tylko `transform` i `opacity`; ciężkie strony z wieloma efektami na A20 szarpią.
- Dziennik odtwarzacza, mpv i przeglądarki: `journalctl -t ekranis-solo`. Gdy strona WWW pada w kółko, ekran pokazuje adres panelu i po minucie próbuje ponownie.
- Panel działa przez zwykłe HTTP w Twojej sieci. Nie wystawiaj go do internetu.

## Aktualizacja Ekranis Solo

Nowy pakiet z późniejszego wydania: `sudo apt install ./ekranis-solo_<wersja>_all.deb`. Pliki i ustawienia zostają.

## Stan i znane problemy

- **Sprawdzone na płytce** z ekranem 7": playlista, strona pokazowa w cog, panel, aktualizacja pakietu. Wyniki: film 1024x576 gra bez zgubionych klatek (około 66% procesora), film 1280x720 gubi około 6% klatek, strona pokazowa idzie z prędkością 55 do 61 klatek na sekundę przy około 18% procesora, dotyk działa na stronach WWW.
- **Jądro**: od v1.1 obraz ma zaktualizowany system Armbian 26.11.9 z jądrem 6.18.68, w którym jest poprawka HDMI ([armbian/build#11557](https://github.com/armbian/build/pull/11557)). Strona z dotykiem i film sprawdzone na płytce z tym jądrem.
- **Samo HDMI** (bez ekranu LCD): jeszcze nie sprawdzone.

## Jak jest zbudowany

`armbian-build/przerob-obraz.sh --obraz <oficjalny Armbian trixie minimal> --ekranis-solo <katalog Ekranis Solo> --ekran 7 --xz`: skrypt buduje pakiet Ekranis Solo i uruchamia w obrazie [customize-ekranis-solo.sh](customize-ekranis-solo.sh): pakiet z `cog`, konto `admin`, NetworkManager, nazwa `ekranis-solo`. Szczegóły w [armbian-build/README.pl.md](../armbian-build/README.pl.md#systemy-na-oficjalnym-obrazie-armbiana).

## Licencja

Ekranis Solo: AGPL-3.0-only. Armbian i pakiety Debiana mają własne licencje.
