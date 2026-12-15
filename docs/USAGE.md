# `day` — Kapsamlı Kullanım ve Çoklu Cihaz Rehberi

## 1. İlk Kurulum ve Şablon
Programı ilk kez kurduğunuzda hazır `09:00 – 00:30` şablonunu yüklemek için:
```sh
day init --preset
```
Veri dosyalarınız `$DAY_DATA_DIR` (varsayılan `~/.local/share/day`) altında düz metin `.tsv` dosyaları olarak tutulur.

---

## 2. Telefon, Tablet ve Diğer Cihazlardan Ulaşma (Ana PC Kapalıyken)

Ana bilgisayarınızın açık kalmasına **gerek yoktur**. `day`, her değişiklikte `$DAY_DATA_DIR/exports/` klasörüne 4 dosya üretir:
1. `index.html` — Tek dosyalık, karanlık/aydınlık mod destekli, o anki saate göre aktif bloğu canlı vurgulayan mobil web görünümü.
2. `TODAY.md` — Telefondan okunabilir günlük tablo ve todo listesi.
3. `WEEK.md` — Haftalık program ve karne özeti.
4. `schedule.ics` — Apple Calendar ve Google Calendar ile uyumlu takvim dosyası.

### Yöntem A: Google Drive / iCloud / Dropbox ile (En Kolay)
1. Bilgisayarınızda Drive/iCloud senkron klasörünüzü veri dizini olarak ayarlayın:
   ```sh
   export DAY_DATA_DIR="$HOME/GoogleDrive/day-schedule"
   day init --preset
   ```
   *(Bu satırı `~/.zshrc` veya `~/.bashrc` dosyanıza ekleyin.)*
2. Evden çıktığınızda ve ana PC kapalıyken telefondan/tabletten **Google Drive** uygulamasını veya tarayıcıyı açıp `day-schedule/exports/index.html` veya `TODAY.md` dosyasına dokunun. Canlı programınız her zaman günceldir.

### Yöntem B: Özel GitHub Reposu ile (`day remote` + `day sync`)
1. **En Kolay Bağlantı (`day remote`)**:
   ```sh
   day remote
   ```
   Sihirbaz sizden repo adını (örn. `my-schedule`) veya URL'yi ister. `gh` CLI yüklüyse özel repoyu otomatik oluşturup bağlar; değilse GitHub kullanıcı adınızı alıp bağlantıyı kendisi kurar.
   *(Tek komutla URL bağlamak için: `day remote git@github.com:KULLANICI/my-schedule.git`)*
2. Programda değişiklik yaptıktan sonra `day sync` çalıştırın. `TODAY.md` otomatik olarak `README.md` dosyasına kopyalanır ve GitHub ile çift yönlü (`pull --rebase` + `push`) senkronize edilir.
3. Telefondan **GitHub Mobile** uygulamasını veya tarayıcıyı açtığınızda reponun ana sayfasında doğrudan bugünün tablosunu görürsünüz.

### Yöntem C: Telefonun Takvim Uygulamasına Aktarma (`.ics`)
`exports/schedule.ics` dosyasını Drive veya iOS Dosyalar üzerinden telefonunuzda açarak **Apple Takvim** veya **Google Takvim**'e tek dokunuşla ekleyebilirsiniz.

### Yöntem D: iOS (iPhone / iPad) Üzerinde Doğrudan Çalıştırma (`iSH Shell`)
App Store'dan ücretsiz **iSH Shell** uygulamasını kurarak iPhone/iPad üzerinden `day` komutlarını çalıştırabilir ve PC ile senkronize kalabilirsiniz:
1. iSH Shell içinde bağımlılıkları kurun:
   ```sh
   apk add git zsh gawk make openssh
   ```
2. **iSH içinde SSH Anahtarı Oluşturup GitHub'a Ekleme**:
   - Anahtar oluşturun (sorulara `Enter` ile geçebilirsiniz):
     ```sh
     ssh-keygen -t ed25519 -C "iphone-ish"
     cat ~/.ssh/id_ed25519.pub
     ```
   - Ekrana basılan `ssh-ed25519 ...` satırının tamamını kopyalayın.
   - iPhone'da Safari veya GitHub uygulamasından **GitHub → Settings → SSH and GPG keys → New SSH key** kısmına yapıştırıp kaydedin.
   - Bağlantıyı doğrulayın (ilk soruda `yes` yazın):
     ```sh
     ssh -T git@github.com
     git config --global user.name "Adınız"
     git config --global user.email "eposta@adresiniz.com"
     ```
3. `day` programını kurun:
   ```sh
   git clone https://github.com/gkhanC/day.git ~/day
   cd ~/day && make PREFIX=/usr install
   ```
4. Kişisel veri reponuzu telefona çekin:
   ```sh
   git clone git@github.com:KULLANICI/my-schedule.git ~/.local/share/day
   ```
5. Telefondan günlük kullanım:
   ```sh
   git -C ~/.local/share/day pull && day
   day done spor && day sync
   ```
*(Alternatif olarak iOS'ta **Working Copy** uygulaması ile de Git reponuzu yönetebilirsiniz.)*

### Yöntem E: Android (Termux) Üzerinde Doğrudan Çalıştırma
1. F-Droid veya GitHub Releases üzerinden **Termux** kurun ve gerekli paketleri yükleyin:
   ```sh
   pkg update && pkg install git zsh gawk make openssh
   ```
2. `day` programını kurun:
   ```sh
   git clone https://github.com/gkhanC/day.git ~/day
   cd ~/day && make PREFIX="$PREFIX" install
   ```
3. Kişisel veri reponuzu telefona çekin:
   ```sh
   git clone git@github.com:KULLANICI/my-schedule.git ~/.local/share/day
   ```
4. Telefondan günlük kullanım:
   ```sh
   git -C ~/.local/share/day pull && day
   day done spor && day sync
   ```

---

## 3. Günlük Senaryolar

### Anlık Durum ve Boşluk Bulma
- `day` — Şu an hangi blokta olduğunuzu, kalan dakikayı, günün tablosunu ve todo'ları gösterir.
- `day gaps 45m` — En az 45 dakikalık boşlukları listeler.

### Çakışma Yönetimi (`add` ve `replace`)
- **Sabit blok ekle ve esnekleri kaydır (`shift`)**:
  ```sh
  day add "Acil Toplantı" 14:00 15:00 --flex fixed --mode shift
  ```
- **Esnek blokları sıkıştırarak sığdır (`squeeze`)**:
  ```sh
  day add "Makale" 16:00 45m --flex flex --mode squeeze
  ```
- **Bir bloğu başka blokla değiştir ve taşmayı kaydır (`replace`)**:
  ```sh
  day replace spor "Dans Dersi" 2h --id dans --mode shift
  ```

### Geç Kalkış ve Uyku Kilidi (`wakeup` / `shift-day`)
Gece geç uyuyup `10:00`'da kalktığınızda günü yakmak yerine:
```sh
day wakeup 10:00
```
Tüm esnek bloklar `+1 saat` kaydırılır; `00:30` uyku kilidi sınırı aşılırsa esnek bloklar `min_dur` sınırına kadar dengelenir.

### Kapsamlı İptal ve Silme (`cancel`)
- Sadece bugün: `day cancel spor --today`
- Sadece bu hafta: `day cancel spor --week`
- Kalıcı (tüm zamanlar): `day cancel spor --all`
- Hatalı işlemi geri al: `day undo`

### Günün Karnesi ve Todo'lar
- Blok tamamla: `day done yks`
- Dünü geriye dönük puanla: `day grade yesterday`
- Raporlar: `day report --today`, `day report --week`, `day report --all`
- Blok ilişkili görev: `day todo add "50 şınav" --block spor`
- Bağımsız görev: `day todo add "XXX şiirini oku"`
- Görev tamamla: `day todo done t1`

---

## 4. Zsh Sağ Prompt (`RPROMPT`) Entegrasyonu
`~/.zshrc` dosyanıza `shell/day.zsh` eklendikten sonra şu satırı ekleyerek terminalin sağ köşesinde aktif bloğu ve kalan dakikayı canlı görebilirsiniz:
```zsh
RPROMPT='$(day_rprompt)'
```

