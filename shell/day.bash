# shell/day.bash — Bash entegrasyonu (~/.bashrc içine source edin)
_day_bash_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PATH="$_day_bash_dir/bin:$PATH"

complete -W "now week add replace cancel wakeup shift-day done skip partial grade report todo gaps fit undo export remote sync menu init help" day

