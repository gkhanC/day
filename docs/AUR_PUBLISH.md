# GitHub ve Arch User Repository (AUR) Yayınlama Rehberi

Bu rehber projeyi `https://github.com/gkhanC/day.git` deposuna ve Arch Linux AUR'a (`day-git`) SSH üzerinden göndermek için gereken adımları içerir.

## 1. GitHub'a İlk Gönderim
Proje dizininde (`/home/gkhanc/Development/zsh-day`):
```sh
git init
git branch -M main
git add .
git commit -m "feat: initial release of day smart schedule manager"
git remote add origin https://github.com/gkhanC/day.git
git push -u origin main
```

## 2. AUR SSH Yapılandırması
`~/.ssh/config` dosyanıza AUR anahtarınızı tanımlayın (AUR hesabınıza eklediğiniz public key'in private anahtarını gösterin):
```text
Host aur.archlinux.org
    IdentityFile ~/.ssh/id_rsa
    User aur
```
İlk bağlantıda AUR'un resmi SSH parmak izlerinden birini doğrulayın:
- **Ed25519**: `SHA256:RFzBCUItH9LZS0cKB5UE6ceAYhBD5C8GeOBip8Z11+4`
- **ECDSA**: `SHA256:uTa/0PndEgPZTf76e1DFqXKJEXKsn7m9ivhLQtzGOCI`
- **RSA**: `SHA256:5s5cIyReIfNNVGRFdDbe3hdYiI5OelHGpw2rOUud3Q8`

Bağlantıyı test edin:
```sh
ssh -T aur@aur.archlinux.org
```

## 3. AUR Paketini Oluşturma ve Gönderme
AUR üzerinde `day-git` reposunu klonlayın (henüz yoksa ilk push ile oluşturulur):
```sh
mkdir -p ~/aur-build && cd ~/aur-build
git clone ssh://aur@aur.archlinux.org/day-git.git
cd day-git
```
Projedeki `PKGBUILD` ve `.SRCINFO` dosyalarını kopyalayın:
```sh
cp /home/gkhanc/Development/zsh-day/packaging/aur/PKGBUILD .
cp /home/gkhanc/Development/zsh-day/packaging/aur/.SRCINFO .
```
Arch Linux üzerinde yerel derleme testi yapın (isteğe bağlı ama önerilir):
```sh
makepkg --printsrcinfo > .SRCINFO
makepkg -si
```
Değişiklikleri AUR'a gönderin:
```sh
git add PKGBUILD .SRCINFO
git commit -m "Initial import: day-git"
git push -u origin master
```

