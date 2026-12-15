# `day` — Akıllı Terminal Program Yöneticisi

**Sıfır bağımlılıklı** (yalnızca POSIX `sh` + `awk`), **Zsh ve Bash** uyumlu, gece yarısını aşan mantıksal gün (`09:00 – 00:30`), akıllı çakışma/yeniden düzenleme (reflow), **Günün Karnesi** ve **çoklu cihaz erişimi** sunan haftalık/günlük zaman bloğu yöneticisi.

## Özellikler
- **Sıfır Bağımlılık & Platform Bağımsız**: Linux, macOS, WSL ve Android Termux'ta doğrudan çalışır.
- **Akıllı Çakışma & Reflow Motoru**: `shift` (kaydır), `squeeze` (sıkıştır), `overwrite` (üzerine yaz) ve `replace` (yerine koy + taşmayı kaydır) modları.
- **Uyku Kilidi & Geç Kalkış Koruması**: `day wakeup 10:00` ile tüm günü kaydırırken `00:30` uyku kilidini korur.
- **Günün Karnesi & Geriye Dönük Puanlama**: `day done`, `day grade yesterday`, `day report --week/--all`.
- **Blok İlişkili & Bağımsız Todo'lar**: `day todo add "50 şınav" --block spor` ve `day todo add "XXX şiirini oku"`.
- **Ana PC Kapalıyken Çoklu Cihaz Erişimi**: Otomatik `TODAY.md`, `WEEK.md`, canlı mobil `index.html` ve `schedule.ics` üretimi.

## Kurulum

### Arch Linux (AUR)
```sh
yay -S day-git
# veya
paru -S day-git
```
Kurulum sonrası doğrudan terminalden `day init --preset` ve `day` çalıştırabilirsiniz.

### Kaynaktan Sistem Geneli Kurulum (`make`)
```sh
git clone https://github.com/gkhanC/day.git
cd day
sudo make PREFIX=/usr install
day init --preset
```

### Yerel Kurulum (`install.sh`)
```sh
./install.sh
```

### Mobil Kurulum (iOS & Android)
- **iOS (iPhone / iPad — iSH Shell)**:
  ```sh
  apk add git zsh gawk make openssh
  git clone https://github.com/gkhanC/day.git ~/day
  cd ~/day && make PREFIX=/usr install
  ```
- **Android (Termux)**:
  ```sh
  pkg update && pkg install git zsh gawk make openssh
  git clone https://github.com/gkhanC/day.git ~/day
  cd ~/day && make PREFIX="$PREFIX" install
  ```

## Hızlı Başlangıç
```sh
day                          # Şu anki bloğu, kalan süreyi, todo'ları ve karneyi göster
day help                     # Ayrıntılı yardım ve alt komutlar
day help mobile              # iOS ve Android kurulum & senkronizasyon rehberi
day help add                 # Konu bazlı senaryo yardımı
day wakeup 10:00             # Geç kalkışta günü kaydır (uyku kilidini korur)
day replace spor "Dans" 2h   # Bloğu değiştir ve taşmayı yeniden düzenle
day grade yesterday          # Dünkü blokları satır satır puanla
day todo add "50 şınav" --block spor
```

Detaylı kullanım ve telefon/tablet erişim rehberi için: [docs/USAGE.md](docs/USAGE.md)
AUR yayınlama adımları için: [docs/AUR_PUBLISH.md](docs/AUR_PUBLISH.md)

