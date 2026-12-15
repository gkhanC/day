# shell/day.zsh — Zsh entegrasyonu (~/.zshrc içine source edin)
_day_root="${${(%):-%x}:A:h:h}"
export PATH="$_day_root/bin:$PATH"
fpath=("$_day_root/completions" $fpath)

# İsteğe bağlı: Sağ promptta (RPROMPT) aktif bloğu göstermek için:
#   RPROMPT='$(day_rprompt)'
day_rprompt() {
    command -v day >/dev/null 2>&1 || return
    day prompt 2>/dev/null
}

