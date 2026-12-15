#!/bin/sh
# tests/run_tests.sh — Automated test suite for `day` (runnable under both zsh and bash)

set -eu

ROOT_DIR=$(cd "$(dirname "$0")/.." && pwd)
DAY_BIN="$ROOT_DIR/bin/day"

TMP_DATA=$(mktemp -d)
trap 'rm -rf "$TMP_DATA"' EXIT

export DAY_DATA_DIR="$TMP_DATA"
export NO_COLOR=1
export DAY_TEST_DATE="2026-12-15"
export DAY_TEST_TIME="15:15"

PASS=0
FAIL=0

assert_contains() {
    _haystack="$1"
    _needle="$2"
    _msg="$3"
    case "$_haystack" in
        *"$_needle"*)
            PASS=$((PASS + 1))
            printf "  [PASS] %s\n" "$_msg"
            ;;
        *)
            FAIL=$((FAIL + 1))
            printf "  [FAIL] %s (expected '%s')\n" "$_msg" "$_needle"
            ;;
    esac
}

assert_not_contains() {
    _haystack="$1"
    _needle="$2"
    _msg="$3"
    case "$_haystack" in
        *"$_needle"*)
            FAIL=$((FAIL + 1))
            printf "  [FAIL] %s (did NOT expect '%s')\n" "$_msg" "$_needle"
            ;;
        *)
            PASS=$((PASS + 1))
            printf "  [PASS] %s\n" "$_msg"
            ;;
    esac
}

echo "=== 1. Init & Preset ==="
"$DAY_BIN" init --preset >/dev/null
OUT_NOW=$("$DAY_BIN" now)
assert_contains "$OUT_NOW" "temiz_pt" "Tuesday shows deep cleaning (temiz_pt)"
assert_contains "$OUT_NOW" "15:00-16:00" "Tuesday cleaning is 15:00-16:00"
assert_contains "$OUT_NOW" "ŞU AN:" "Shows active block banner"

echo "=== 2. Midnight Crossover (00:10 -> logical 2026-12-15, active: uyku) ==="
OUT_MID=$(DAY_TEST_DATE="2026-12-16" DAY_TEST_TIME="00:10" "$DAY_BIN" now)
assert_contains "$OUT_MID" "2026-12-15" "00:10 resolves to logical day 2026-12-15"
assert_contains "$OUT_MID" "[uyku]" "00:10 active block is uyku"
OUT_PROMPT=$(DAY_TEST_DATE="2026-12-16" DAY_TEST_TIME="00:10" "$DAY_BIN" prompt)
assert_contains "$OUT_PROMPT" "[uyku: 20dk]" "Prompt shows 20dk remaining in uyku"

echo "=== 3. Replace + Overflow Reflow & Sleep-Lock Protection ==="
OUT_REP=$("$DAY_BIN" replace spor "Uzun Dans" 3h --id dans --mode shift --yes)
assert_contains "$OUT_REP" "16:00-19:00" "Dans block occupies 16:00-19:00"
assert_contains "$OUT_REP" "23:30-00:30" "Uyku sleep-lock stays at 23:30-00:30"
assert_contains "$OUT_REP" "aksam" "Aksam block shifted cleanly"

echo "=== 4. Undo ==="
"$DAY_BIN" undo >/dev/null
OUT_AFTER_UNDO=$("$DAY_BIN" now)
assert_contains "$OUT_AFTER_UNDO" "spor" "Undo restored spor"
assert_not_contains "$OUT_AFTER_UNDO" "dans" "Undo removed dans"

echo "=== 5. Wakeup / Shift-Day +1h with Sleep-Lock Protection ==="
OUT_WAKE=$("$DAY_BIN" wakeup 10:00 --yes)
assert_contains "$OUT_WAKE" "10:00-11:15" "Sabah shifted to 10:00"
assert_contains "$OUT_WAKE" "23:30-00:30" "Sleep-lock 23:30-00:30 preserved after +1h shift"
"$DAY_BIN" undo >/dev/null

echo "=== 6. Add Fixed Block + Shift ==="
OUT_ADD=$("$DAY_BIN" add "Acil Toplantı" 14:00 15:00 --id acil --flex fixed --mode shift --yes)
assert_contains "$OUT_ADD" "acil" "Fixed block acil added"
"$DAY_BIN" undo >/dev/null

echo "=== 7. Cancel Scopes (today / week / all) ==="
"$DAY_BIN" cancel spor --today >/dev/null
OUT_C1=$("$DAY_BIN" now)
assert_not_contains "$OUT_C1" "spor" "Cancelled spor for today"
OUT_C2=$("$DAY_BIN" now --date tomorrow)
assert_contains "$OUT_C2" "spor" "Spor still exists tomorrow"

echo "=== 8. Scorecard (done, retroactive date, report) ==="
"$DAY_BIN" done sabah >/dev/null
"$DAY_BIN" done yks >/dev/null
"$DAY_BIN" done spor --date 2026-12-14 >/dev/null
OUT_REP_W=$("$DAY_BIN" report --week)
assert_contains "$OUT_REP_W" "Haftalık Toplam" "Weekly report generated"
OUT_REP_A=$("$DAY_BIN" report --all)
assert_contains "$OUT_REP_A" "Tüm Zamanlar" "All-time report generated"

echo "=== 9. Block-linked & Standalone Todos ==="
"$DAY_BIN" todo add "50 şınav" --block aksam >/dev/null
"$DAY_BIN" todo add "XXX şiirini oku" >/dev/null
OUT_TD=$("$DAY_BIN" now)
assert_contains "$OUT_TD" "50 şınav" "Block-linked todo shown under block"
assert_contains "$OUT_TD" "XXX şiirini oku" "Standalone todo shown"
"$DAY_BIN" todo done t1 >/dev/null

echo "=== 10. Multi-device Exports & Git Init ==="
"$DAY_BIN" export >/dev/null
for _f in TODAY.md WEEK.md index.html schedule.ics; do
    if [ -s "$TMP_DATA/exports/$_f" ]; then
        PASS=$((PASS + 1))
        printf "  [PASS] Exported %s (non-empty)\n" "$_f"
    else
        FAIL=$((FAIL + 1))
        printf "  [FAIL] Missing or empty export: %s\n" "$_f"
    fi
done
"$DAY_BIN" remote "git@github.com:test/my-schedule.git" >/dev/null 2>&1 || true
if [ -d "$TMP_DATA/.git" ] && [ -s "$TMP_DATA/README.md" ] && [ "$(git -C "$TMP_DATA" remote get-url origin 2>/dev/null || true)" = "git@github.com:test/my-schedule.git" ]; then
    PASS=$((PASS + 1))
    printf "  [PASS] day remote configured origin and README.md\n"
else
    FAIL=$((FAIL + 1))
    printf "  [FAIL] day remote did not configure origin/README.md\n"
fi

echo ""
echo "Sonuç: $PASS başarılı, $FAIL başarısız."
[ "$FAIL" -eq 0 ]

