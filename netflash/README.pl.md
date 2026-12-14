[English](README.md) | **Polski**

# netflash: nowy obraz na działającą płytkę przez sieć

`netflash.sh` działa na komputerze i wgrywa nowy obraz systemu na kartę SD **działającej** płytki Banana Pro, bez wyjmowania karty. Płytka dostaje obraz przez sieć, zapisuje go na swoją kartę, sprawdza i uruchamia się z nowego systemu. Nazwa: *flash* to w branży nagrywanie obrazu na kartę albo układ pamięci, *net*, bo przez sieć. Opcje i komunikaty programu są po angielsku.

Powstał do testowania obrazów Armbiana jako opiekun płytki: przed każdym wydaniem jest kilka obrazów do sprawdzenia (Debian i Ubuntu, minimal i z pulpitem), a przekładanie karty między płytką a czytnikiem za każdym razem jest wolne i niszczy gniazdo.

**Stan:** działa na Banana Pro (Allwinner A20), sprawdzony z Armbianem 26.11.3: obraz 2 GB w około 6 minut, płytka była z powrotem w sieci 50 sekund później. Inne płytki A20 (Banana Pi M1+, Olimex) powinny działać tak samo, jeszcze nie sprawdzone.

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
| `--user NAZWA` | konto SSH na płytce, domyślnie `root`; inne konto musi mieć sudo bez hasła |
| `--key PLIK` | klucz SSH, domyślnie `~/.ssh/banana-pro-test`, jeśli istnieje |
| `--port N` | port odbiornika na płytce, domyślnie 5555 (i N+1 na potwierdzenie restartu) |
| `--device DEV` | karta na płytce, domyślnie dysk, z którego działa system |
| `--no-verify` | bez odczytu karty po zapisie (szybciej, mniej pewnie) |
| `--yes` | bez pytania o potwierdzenie |

Stałe ustawienia można wpisać do `~/.config/netflash.conf`:

```bash
BOARD=192.168.0.182
IMAGE=/mnt/nas/obrazy/      # np. udział z NAS-a zamontowany na komputerze
SSH_KEY=~/.ssh/banana-pro-test
```

**Potrzebne na komputerze:** `ssh`, `curl`, `python3`, `xz` (dla `.xz`) albo `zstd` (dla `.zst`). **Na płytce:** działający Armbian albo Debian z systemd, sieć, SSH jako root (albo użytkownik z sudo bez hasła) i system uruchomiony z karty SD.

## Pomysł na jednym obrazku

```mermaid
flowchart LR
    subgraph PC["Twój komputer"]
        IMG[("plik obrazu<br/>(dysk, udział z NAS-a<br/>albo pobranie)")]
        SCRIPT["netflash.sh"]
    end
    subgraph BOARD["Banana Pro (działa)"]
        RAM["mały dysk w RAM<br/>busybox + odbiornik"]
        CARD[("karta SD")]
    end
    IMG --> SCRIPT
    SCRIPT -- "(1) SSH: przygotowanie" --> RAM
    SCRIPT -- "(2) obraz przez sieć" --> RAM
    RAM -- "(3) zapis + sprawdzenie" --> CARD
    RAM -- "(4) restart" --> CARD
```

Cała sztuczka jest w kroku 1. Zapis obrazu **nadpisuje system, z którego płytka właśnie działa**. Dlatego wszystko, co zapisuje (statyczny busybox i mały skrypt odbiornika), najpierw trafia na dysk w pamięci RAM (tmpfs). Od tej chwili nic potrzebnego do zapisu nie jest czytane z karty, którą podmieniamy.

## Krok po kroku

```mermaid
sequenceDiagram
    participant PC as Komputer (netflash.sh)
    participant B as Płytka (stary system)
    participant R as Odbiornik w RAM
    participant C as Karta SD

    PC->>PC: sprawdzenie pliku .sha obok obrazu (jeśli jest)
    PC->>B: SSH: model, procesor, z którego dysku działa system, rozmiar karty
    PC->>PC: podsumowanie, wpisujesz YES
    PC->>B: SSH: dysk w RAM, statyczny busybox, odbiornik jako osobna usługa
    B->>B: wyłączenie sprzętowego watchdoga i swapu na dyskach
    PC->>R: połączenie, wysyłka obrazu
    R->>B: zamrożenie wszystkich programów starego systemu
    R->>B: wszystkie systemy plików tylko do odczytu (sysrq u)
    R->>C: zapis obrazu (dd), po drodze liczba bajtów i SHA-256
    R->>C: opróżnienie pamięci podręcznej, odczyt karty, druga SHA-256
    R->>PC: wynik: bajty, suma odebranych danych, suma odczytana z karty
    PC->>PC: porównanie obu sum z własną sumą obrazu
    alt wszystko się zgadza
        PC->>R: drugie połączenie: RESTART
        R->>B: włączenie sprzętowego watchdoga, restart (sysrq b)
        PC->>PC: czekanie, aż płytka przestanie odpowiadać na ping
    else coś się nie zgadza
        R->>B: odmrożenie starego systemu, bez restartu
        PC->>PC: komunikat o błędzie, płytka zostaje dostępna przez SSH
    end
```

## Co gdzie działa w czasie zapisu

```mermaid
flowchart TB
    subgraph RAMD["RAM (tmpfs /run/netflash) - działa dalej"]
        BB["busybox (statyczny, bez bibliotek z karty)"]
        NC["odbiornik: nc -l -e receiver.sh<br/>osobny slice: netflash.slice"]
        PIPE["tee -> dd -> karta<br/>tee -> sha256sum<br/>tee -> wc -c"]
    end
    subgraph OLD["Stary system na karcie - zamrożony"]
        SYS["system.slice<br/>(sshd, journald, usługi)"]
        USR["user.slice<br/>(zalogowani użytkownicy)"]
        FS["systemy plików: tylko do odczytu"]
    end
    KERNEL["jądro Linuksa (w RAM): sieć, sterownik karty SD, sysrq, watchdog"]
    NC --> PIPE
    PIPE --> KERNEL
    KERNEL --> CARD[("karta SD")]
```

## Zabezpieczenia

- Najpierw sprawdzana jest suma obrazu z pliku `.sha`, jeśli jest (Armbian je publikuje). Pobierany obraz jest najpierw ściągany w całości, dopiero potem cokolwiek trafia na płytkę.
- Płytka musi mieć 32-bitowy ARM (A20), system musi być na karcie SD (`/dev/mmcblkN`), a obraz musi się na niej zmieścić.
- Nic się na płytce nie zmienia, dopóki nie wpiszesz `YES`.
- Dwie sumy kontrolne: tego, co przyszło przez sieć, i tego, co płytka odczyta z karty (po opróżnieniu pamięci podręcznej, więc naprawdę z karty). Obie muszą się równać sumie, którą komputer policzył przy wysyłaniu.
- Płytka restartuje się dopiero po potwierdzeniu z komputera. Jeśli coś się nie zgadza (także uszkodzone archiwum `.xz` wykryte przy rozpakowywaniu), płytka się nie restartuje, a stary system zostaje odmrożony.
- Restart nie czeka na nic, co mogłoby się zawiesić, a na zapas jest włączony sprzętowy watchdog. Komputer sprawdza, czy płytka naprawdę zniknęła z sieci, i ostrzega, jeśli nie.

## Ograniczenia i ryzyko

- Jeśli zapis przerwie się w połowie (zasilanie, sieć), karta przestaje się uruchamiać i trzeba ją nagrać w czytniku (niżej).
- Jeśli nowy obraz w ogóle nie wystartuje, kolejny też trzeba nagrać w czytniku: skrypt potrzebuje działającego systemu na płytce.
- Świeży Armbian zaczyna od kreatora pierwszego logowania (`root` / `1234`), a adres IP może się zmienić.
- Klucz SSH płytki zmienia się z każdym nowym obrazem. Skrypt ma własny plik `known_hosts` (`~/.cache/netflash/known_hosts`) i usuwa z niego wpis płytki po zapisie. Jeśli pierwszy start wygeneruje klucze jeszcze raz, usuń wpis poleceniem `ssh-keygen -R ADRES -f ~/.cache/netflash/known_hosts`.

### Nagranie karty w czytniku bez sudo

Gdy płytka nie startuje, kartę można nagrać na komputerze przez Dockera (konto musi być w grupie `docker`). **Najpierw sprawdź nazwę urządzenia przez `lsblk`**, polecenie nadpisuje cały dysk:

```bash
lsblk -o NAME,SIZE,TRAN,RM,MODEL          # karta: TRAN usb, RM 1, np. sda
docker run --rm --privileged -v /dev/sdX:/dev/karta -v "$PWD/obraz.img":/obraz.img:ro debian:trixie \
  sh -c 'dd if=/obraz.img of=/dev/karta bs=4M conv=fsync status=progress'
```

## Co poszło źle w pierwszym teście

Warto wiedzieć, bo to tłumaczy dwie części skryptu:

1. **Płytka się nie zrestartowała.** Najpewniej zawiesił się `sync` przed restartem. Teraz restart idzie bez `sync` (dane są już na karcie dzięki `dd conv=fsync`), a jeśli nie zadziała, płytkę resetuje sprzętowy watchdog.
2. **Stary system zepsuł nowy obraz.** Programy starego systemu dalej czytały pliki w trakcie zapisu i trafiały na dane nowego obrazu. Sterownik ext4 uznał to za błąd i zapisał na kartę swój stary nagłówek (superblok), na wierzch nowego obrazu, mimo trybu tylko do odczytu. U-Boot nie znalazł wtedy plików startowych: czarny ekran. Teraz na cały czas zapisu wszystkie programy starego systemu są zamrażane (cgroup freezer).

Karta z tego testu została sprawdzona w czytniku: od obrazu różniły się tylko 2 ze 124 bloków po 16 MiB, pierwszy w miejscu superbloku.

## Plany

- **Banana Pi M1+ i płytki Olimex A20:** test, gdy płytki będą pod ręką. Przy okazji ostrzeżenie, gdy obraz jest dla innej płytki (nazwa płytki jest w nazwie pliku obrazu i w `/etc/armbian-release` na płytce).
- **Inne płytki (później, jeśli będzie potrzeba):** busybox dla procesora płytki (`uname -m`: arm64, riscv64) oraz systemy uruchamiane z NVMe, USB albo SATA, dopuszczone tylko z dodatkową opcją.
- **Obrazy na NAS-ie:** skrypt już teraz przyjmuje katalog i bierze z niego najnowszy obraz, więc wystarczy udział z NAS-a.
- **Aplikacja** (pomysł): okienko, w którym podajesz adres i dane logowania płytki, wybierasz obraz z listy i uruchamiasz. W środku pracowałby ten skrypt.
- **Rozważone i odłożone:** start z sieci (TFTP + NBD) nie testuje U-Boota i pierwszego startu z karty; FEL przez USB wymaga specjalnie zbudowanego U-Boota; przełącznik karty SD (SDWire) i gniazdko sterowane przez sieć pozwoliłyby testować nawet obrazy, które nie startują, warto przy dużej liczbie testów.
