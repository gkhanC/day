#!/bin/sh
# install.sh — Akıllı Terminal Program Yöneticisi Kurulum Sihirbazı

set -eu

ROOT_DIR=$(cd "$(dirname "$0")" && pwd)
chmod +x "$ROOT_DIR/bin/day"

echo "=== day Kurulum Sihirbazı ==="
echo ""
DEFAULT_DATA="${DAY_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/day}"
printf "Veri klasörü (Google Drive / iCloud klasörünüzü verebilirsiniz) [%s]: " "$DEFAULT_DATA"
read -r INPUT_DIR || INPUT_DIR=""
DATA_DIR="${INPUT_DIR:-$DEFAULT_DATA}"

printf "09:00 - 00:30 hazır haftalık şablon yüklensin mi? [E/h]: "
read -r LOAD_PRESET || LOAD_PRESET="e"

PRESET_FLAG=""
case "$LOAD_PRESET" in
    n|N|h|H) ;;
    *) PRESET_FLAG="--preset" ;;
esac

DAY_DATA_DIR="$DATA_DIR" "$ROOT_DIR/bin/day" init $PRESET_FLAG

mkdir -p "$HOME/.local/bin"
ln -sf "$ROOT_DIR/bin/day" "$HOME/.local/bin/day"

echo ""
echo "✓ Kurulum tamamlandı!"
echo "✓ Sembolik bağ oluşturuldu: $HOME/.local/bin/day"
echo ""
echo "Mevcut terminalden doğrudan 'day' yazabilmek için kabuğunuza ekleyin:"
echo "  Zsh (~/.zshrc):"
echo "    export DAY_DATA_DIR=\"$DATA_DIR\""
echo "    source \"$ROOT_DIR/shell/day.zsh\""
echo "  Bash (~/.bashrc):"
echo "    export DAY_DATA_DIR=\"$DATA_DIR\""
echo "    source \"$ROOT_DIR/shell/day.bash\""
echo ""
echo "Çoklu cihaz erişimi için üretilen dosyalar:"
echo "  $DATA_DIR/exports/index.html"
echo "  $DATA_DIR/exports/TODAY.md"
echo "  $DATA_DIR/exports/schedule.ics"

