[English](README.md) | **Polski**

# netflash: nowy obraz na działającą płytkę przez sieć

`netflash.sh` działa na komputerze i wgrywa nowy obraz systemu na kartę SD (albo eMMC) **działającej** płytki ARM, bez wyjmowania karty. Płytka dostaje obraz przez sieć, zapisuje go na swoją kartę, sprawdza i uruchamia się z nowego systemu. Nazwa: *flash* to w branży nagrywanie obrazu na kartę albo układ pamięci, *net*, bo przez sieć. Opcje i komunikaty programu są po angielsku.

Powstał do testowania obrazów Armbiana jako opiekun płytki: przed każdym wydaniem jest kilka obrazów do sprawdzenia (Debian i Ubuntu, minimal i z pulpitem), a przekładanie karty między płytką a czytnikiem za każdym razem jest wolne i niszczy gniazdo.

**Stan:** działa na Banana Pro i Banana Pi M1+ (Allwinner A20): obraz z pulpitem 5 GB w około 16 minut, 2 GB w około 6. Płytki 64-bitowe też są obsługiwane, na razie sprawdzone tylko na maszynie wirtualnej.

## Szybki start

```bash
cd netflash
./netflash.sh --board 192.168.0.182 --image ~/Pobrane/Armbian_26.11.3_Bananapipro_trixie_current_6.18.65_minimal.img.xz
```

Skrypt pokazuje podsumowanie (model płytki, karta, obraz, rozmiar) i prosi o wpisanie `YES`, zanim cokolwiek zmieni.

| Opcja | Znaczenie |
|---|---|
| `--board ADRES` | adres IP albo nazwa płytki (SSH) |
| `--image CO` | plik obrazu (`.img`, `.img.xz`, `.img.zst`, `.img.gz`), katalog (bierze najnowszy obraz) albo adres `http(s)` |
| `--user NAZWA` | konto SSH na płytce, domyślnie `root`; inne konto musi mieć sudo |
| `--key PLIK` | klucz SSH, domyślnie `~/.ssh/banana-pro-test`, jeśli istnieje |
| `--port N` | port odbiornika na płytce, domyślnie 5555 (i N+1 na potwierdzenie restartu) |
| `--device DEV` | karta na płytce, domyślnie dysk, z którego działa system |
| `--no-verify` | bez odczytu karty po zapisie (szybciej, mniej pewnie) |
| `--yes` | bez pytania o potwierdzenie |
| `--info` | tylko pokazuje płytkę, nic nie zmienia |
| `--machine` | dodatkowe linie `@netflash KLUCZ=WARTOŚĆ` dla innych programów |

Żeby logować się hasłem zamiast kluczem, podaj je w środowisku (służy też do sudo):

```bash
read -rs NETFLASH_PASSWORD && export NETFLASH_PASSWORD
./netflash.sh --board 192.168.0.182 --user pi --image obraz.img.xz
```

Stałe ustawienia można wpisać do `~/.config/netflash.conf`:

```bash
BOARD=192.168.0.182
IMAGE=/mnt/nas/obrazy/      # np. udział z NAS-a zamontowany na komputerze
SSH_KEY=~/.ssh/banana-pro-test
```

**Potrzebne na komputerze:** `ssh`, `curl`, `python3`, `xz` (dla `.xz`) albo `zstd` (dla `.zst`). **Na płytce:** działający Armbian albo Debian z systemd, **kabel sieciowy** (Wi-Fi zerwałoby się w czasie zapisu), SSH jako root albo użytkownik z sudo i system uruchomiony z karty SD albo eMMC.

Jest też wersja z okienkiem: cel „Płytka w sieci” w [PiSafe GUI](https://github.com/cyryllo/pisafe-gui).

## Pomysł na jednym obrazku

![Pomysł: komputer, dysk w RAM na płytce, karta SD](diagramy/diagram-przeglad-pl.png)

Cała sztuczka jest w kroku 1. Zapis obrazu **nadpisuje system, z którego płytka właśnie działa**. Dlatego wszystko, co zapisuje (statyczny busybox i mały skrypt odbiornika), najpierw trafia na dysk w pamięci RAM (tmpfs). Od tej chwili nic potrzebnego do zapisu nie jest czytane z karty, którą podmieniamy.

## Krok po kroku

![Krok po kroku](diagramy/diagram-kroki-pl.png)

## Co gdzie działa w czasie zapisu

![Co gdzie działa w czasie zapisu](diagramy/diagram-zapis-pl.png)

## Zabezpieczenia

- Najpierw sprawdzana jest suma obrazu z pliku `.sha`, jeśli jest (Armbian je publikuje). Pobierany obraz jest najpierw ściągany w całości, dopiero potem cokolwiek trafia na płytkę.
- Płytka musi mieć 32-bitowy (armv7) albo 64-bitowy ARM i kabel sieciowy, system musi być na karcie SD albo eMMC (`/dev/mmcblkN`), a obraz musi się na niej zmieścić.
- Gdy nazwa obrazu nie zawiera nazwy płytki, skrypt ostrzega.
- Nic się na płytce nie zmienia, dopóki nie wpiszesz `YES`.
- Dwie sumy kontrolne: tego, co przyszło przez sieć, i tego, co płytka odczyta z karty (po opróżnieniu pamięci podręcznej, więc naprawdę z karty). Obie muszą się równać sumie, którą komputer policzył przy wysyłaniu.
- Jeśli odczyt z karty się nie zgadza, karta jest czytana jeszcze raz, różniące się kawałki po 4 MiB są zapisywane ponownie i cała karta jest sprawdzana od nowa (do 3 razy). Skrypt wypisuje numery złych bloków. Jeśli wracają te same bloki, karta jest zużyta.
- Płytka restartuje się dopiero po potwierdzeniu z komputera. Jeśli coś się nie zgadza (także uszkodzone archiwum `.xz` wykryte przy rozpakowywaniu), płytka się nie restartuje, a stary system zostaje zamrożony: wyłącz płytkę, wyjmij kartę i nagraj obraz na komputerze. Obrazy większe niż 4 GB są liczone i sprawdzane poprawnie.
- Po zapisie stare partycje są ustawiane tylko do odczytu, a karta zostaje odłączona od starego systemu, więc jego obsługa systemu plików nie zapisze nic na nowy obraz przed restartem.
- Restart nie czeka na nic, co mogłoby się zawiesić, a na zapas jest włączony sprzętowy watchdog. Komputer sprawdza, czy płytka naprawdę zniknęła z sieci, i ostrzega, jeśli nie.

## Ograniczenia i ryzyko

- Jeśli zapis przerwie się w połowie (zasilanie, sieć), karta przestaje się uruchamiać i trzeba ją nagrać w czytniku (niżej).
- Jeśli nowy obraz w ogóle nie wystartuje, kolejny też trzeba nagrać w czytniku: skrypt potrzebuje działającego systemu na płytce.
- Świeży Armbian zaczyna od kreatora pierwszego logowania (`root` / `1234`), a adres IP może się zmienić.
- Klucz SSH płytki zmienia się z każdym nowym obrazem. Skrypt ma własny plik `known_hosts` (`~/.cache/netflash/known_hosts`) i usuwa z niego wpis płytki po zapisie. Jeśli klucz i tak się zmienił (karta nagrana w czytniku, inna płytka pod tym samym adresem), skrypt sam usuwa stary wpis przed połączeniem.

### Nagranie karty w czytniku bez sudo

Gdy płytka nie startuje, kartę można nagrać na komputerze przez Dockera (konto musi być w grupie `docker`). **Najpierw sprawdź nazwę urządzenia przez `lsblk`**, polecenie nadpisuje cały dysk:

```bash
lsblk -o NAME,SIZE,TRAN,RM,MODEL          # karta: TRAN usb, RM 1, np. sda
docker run --rm --privileged -v /dev/sdX:/dev/karta -v "$PWD/obraz.img":/obraz.img:ro debian:trixie \
  sh -c 'dd if=/obraz.img of=/dev/karta bs=4M conv=fsync status=progress'
```

## Plany

- **Raspberry Pi 3 i 4, Rock Pi 4:** test na prawdziwych płytkach.
- **Inne płytki (później, jeśli będzie potrzeba):** riscv64 oraz systemy uruchamiane z NVMe, USB albo SATA, dopuszczone tylko z dodatkową opcją.
- **Obrazy na NAS-ie:** skrypt już teraz przyjmuje katalog i bierze z niego najnowszy obraz, więc wystarczy udział z NAS-a.
- **Aplikacja** (pomysł): okienko, w którym podajesz adres i dane logowania płytki, wybierasz obraz z listy i uruchamiasz. W środku pracowałby ten skrypt.
- **Rozważone i odłożone:** start z sieci (TFTP + NBD) nie testuje U-Boota i pierwszego startu z karty; FEL przez USB wymaga specjalnie zbudowanego U-Boota; przełącznik karty SD (SDWire) i gniazdko sterowane przez sieć pozwoliłyby testować nawet obrazy, które nie startują, warto przy dużej liczbie testów.

Diagramy rysuje `diagramy/generuj-diagramy.py` (potrzebny Inkscape), który przy okazji sprawdza, czy każdy napis mieści się w swoim polu. Teksty zmienia się tam i uruchamia skrypt ponownie.
