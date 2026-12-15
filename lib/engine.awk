# lib/engine.awk — POSIX awk core engine for `day`
# Handles:
#   - Gregorian <-> JDN date math (OS-independent)
#   - Logical day with midnight crossover (e.g. 09:00 .. 00:30+1)
#   - Template (blocks.tsv) + Scope Overrides (overrides.tsv) resolution
#   - 4-mode Conflict Resolution & Reflow (overwrite, shift, squeeze, replace)
#   - Sleep-lock protection & Wakeup / Shift-day shifting
#   - Scorecard (logs.tsv) & Block-linked / Standalone Todos (todos.tsv)

function trim(s) {
    gsub(/^[ \t\r\n]+|[ \t\r\n]+$/, "", s)
    return s
}

function ymd_to_jdn(ymd,    p, y, m, d, a, y2, m2) {
    split(ymd, p, "-")
    y = p[1] + 0; m = p[2] + 0; d = p[3] + 0
    a = int((14 - m) / 12)
    y2 = y + 4800 - a
    m2 = m + 12 * a - 3
    return d + int((153 * m2 + 2) / 5) + 365 * y2 + int(y2 / 4) - int(y2 / 100) + int(y2 / 400) - 32045
}

function jdn_to_ymd(j,    a, b, c, d, e, m, day, month, year) {
    a = j + 32044
    b = int((4 * a + 3) / 146097)
    c = a - int((146097 * b) / 4)
    d = int((4 * c + 3) / 1461)
    e = c - int((1461 * d) / 4)
    m = int((5 * e + 2) / 153)
    day = e - int((153 * m + 2) / 5) + 1
    month = m + 3 - 12 * int(m / 10)
    year = 100 * b + d - 4800 + int(m / 10)
    return sprintf("%04d-%02d-%02d", year, month, day)
}

function jdn_to_dow(j) {
    # 1=mon .. 7=sun
    return (j % 7) + 1
}

function dow_name(d) {
    if (d == 1) return "mon"
    if (d == 2) return "tue"
    if (d == 3) return "wed"
    if (d == 4) return "thu"
    if (d == 5) return "fri"
    if (d == 6) return "sat"
    return "sun"
}

function dow_tr(d) {
    if (d == 1) return "Pazartesi"
    if (d == 2) return "Salı"
    if (d == 3) return "Çarşamba"
    if (d == 4) return "Perşembe"
    if (d == 5) return "Cuma"
    if (d == 6) return "Cumartesi"
    return "Pazar"
}

function dow_short_tr(d) {
    if (d == 1) return "Pzt"
    if (d == 2) return "Sal"
    if (d == 3) return "Çar"
    if (d == 4) return "Per"
    if (d == 5) return "Cum"
    if (d == 6) return "Cmt"
    return "Paz"
}

function jdn_to_isoweek(j,    ymd, p, y, thu_jdn, jan4_jdn, jan4_dow, w1_mon, wk) {
    # Thursday of the same ISO week determines ISO year
    thu_jdn = j + (4 - jdn_to_dow(j))
    ymd = jdn_to_ymd(thu_jdn)
    split(ymd, p, "-")
    y = p[1] + 0
    jan4_jdn = ymd_to_jdn(sprintf("%04d-01-04", y))
    jan4_dow = jdn_to_dow(jan4_jdn)
    w1_mon = jan4_jdn - (jan4_dow - 1)
    wk = int((j - w1_mon) / 7) + 1
    return sprintf("%04d-W%02d", y, wk)
}

function hhmm_to_raw(hhmm,    p) {
    split(hhmm, p, ":")
    return (p[1] + 0) * 60 + (p[2] + 0)
}

function to_lmin(hhmm, ds_min,    m) {
    m = hhmm_to_raw(hhmm)
    if (m < ds_min) m += 1440
    return m
}

function lmin_to_hhmm(m,    mm) {
    mm = m % 1440
    if (mm < 0) mm += 1440
    return sprintf("%02d:%02d", int(mm / 60), mm % 60)
}

function dur_str(d) {
    if (d >= 60 && d % 60 == 0) return sprintf("%d sa", int(d / 60))
    return sprintf("%d dk", d)
}

function matches_recurrence(rec, ymd, dow, wk,    dn, arr, n, i, token) {
    if (rec == "daily") return 1
    if (rec == "weekdays") return (dow >= 1 && dow <= 5)
    if (rec == "weekends") return (dow == 6 || dow == 7)
    if (index(rec, "once:") == 1) return (substr(rec, 6) == ymd)
    if (index(rec, "week:") == 1) return (substr(rec, 6) == wk)
    dn = dow_name(dow)
    n = split(rec, arr, ",")
    for (i = 1; i <= n; i++) {
        token = trim(arr[i])
        if (token == dn) return 1
    }
    return 0
}

function load_data(    line, n, f, idx) {
    num_tmpl = 0
    if (BLOCKS_FILE != "") {
        while ((getline line < BLOCKS_FILE) > 0) {
            if (line ~ /^[ \t]*$/ || line ~ /^[ \t]*#/) continue
            n = split(line, f, "\t")
            if (n < 10) continue
            if ((f[10] + 0) != 1) continue
            num_tmpl++
            T_id[num_tmpl] = f[1]
            T_title[num_tmpl] = f[2]
            T_cat[num_tmpl] = f[3]
            T_rec[num_tmpl] = f[4]
            T_start[num_tmpl] = f[5]
            T_end[num_tmpl] = f[6]
            T_flex[num_tmpl] = f[7]
            T_min[num_tmpl] = f[8] + 0
            T_pri[num_tmpl] = f[9] + 0
        }
        close(BLOCKS_FILE)
    }

    num_ovr = 0
    if (OVR_FILE != "") {
        while ((getline line < OVR_FILE) > 0) {
            if (line ~ /^[ \t]*$/ || line ~ /^[ \t]*#/) continue
            n = split(line, f, "\t")
            if (n < 3) continue
            num_ovr++
            O_scope[num_ovr] = f[1]
            O_act[num_ovr] = f[2]
            O_tid[num_ovr] = f[3]
            O_nid[num_ovr] = (n >= 4 ? f[4] : "")
            O_title[num_ovr] = (n >= 5 ? f[5] : "")
            O_cat[num_ovr] = (n >= 6 ? f[6] : "")
            O_start[num_ovr] = (n >= 7 ? f[7] : "")
            O_end[num_ovr] = (n >= 8 ? f[8] : "")
            O_flex[num_ovr] = (n >= 9 ? f[9] : "")
            O_min[num_ovr] = (n >= 10 ? f[10] + 0 : 0)
            O_pri[num_ovr] = (n >= 11 ? f[11] + 0 : 3)
        }
        close(OVR_FILE)
    }

    num_logs = 0
    if (LOGS_FILE != "") {
        while ((getline line < LOGS_FILE) > 0) {
            if (line ~ /^[ \t]*$/ || line ~ /^[ \t]*#/) continue
            n = split(line, f, "\t")
            if (n < 3) continue
            LOG_STATUS[f[1] SUBSEP f[2]] = f[3]
            num_logs++
            L_date[num_logs] = f[1]
            L_bid[num_logs] = f[2]
            L_st[num_logs] = f[3]
        }
        close(LOGS_FILE)
    }

    num_todos = 0
    if (TODOS_FILE != "") {
        while ((getline line < TODOS_FILE) > 0) {
            if (line ~ /^[ \t]*$/ || line ~ /^[ \t]*#/) continue
            n = split(line, f, "\t")
            if (n < 5) continue
            num_todos++
            TD_id[num_todos] = f[1]
            TD_date[num_todos] = f[2]
            TD_bid[num_todos] = f[3]
            TD_title[num_todos] = f[4]
            TD_done[num_todos] = f[5] + 0
        }
        close(TODOS_FILE)
    }
}

function add_day_block(id, title, cat, s_str, e_str, flex, min_d, pri,    s_m, e_m) {
    s_m = to_lmin(s_str, DS_MIN)
    e_m = to_lmin(e_str, DS_MIN)
    if (e_m <= s_m) e_m += 1440
    D_cnt++
    D_id[D_cnt] = id
    D_title[D_cnt] = title
    D_cat[D_cnt] = cat
    D_s[D_cnt] = s_m
    D_e[D_cnt] = e_m
    D_flex[D_cnt] = flex
    D_min[D_cnt] = min_d
    D_pri[D_cnt] = pri
}

function find_day_block(id,    i) {
    for (i = 1; i <= D_cnt; i++) {
        if (D_id[i] == id) return i
    }
    return 0
}

function remove_day_block(idx,    i) {
    for (i = idx; i < D_cnt; i++) {
        D_id[i] = D_id[i+1]; D_title[i] = D_title[i+1]; D_cat[i] = D_cat[i+1]
        D_s[i] = D_s[i+1]; D_e[i] = D_e[i+1]; D_flex[i] = D_flex[i+1]
        D_min[i] = D_min[i+1]; D_pri[i] = D_pri[i+1]
    }
    D_cnt--
}

function apply_ovr_entry(o,    idx, s_m, e_m) {
    if (O_act[o] == "cancel") {
        idx = find_day_block(O_tid[o])
        if (idx > 0) remove_day_block(idx)
    } else if (O_act[o] == "modify") {
        idx = find_day_block(O_tid[o])
        if (idx > 0) {
            if (O_title[o] != "" && O_title[o] != "-") D_title[idx] = O_title[o]
            if (O_cat[o] != "" && O_cat[o] != "-") D_cat[idx] = O_cat[o]
            if (O_start[o] != "" && O_start[o] != "-") D_s[idx] = to_lmin(O_start[o], DS_MIN)
            if (O_end[o] != "" && O_end[o] != "-") {
                D_e[idx] = to_lmin(O_end[o], DS_MIN)
                if (D_e[idx] <= D_s[idx]) D_e[idx] += 1440
            }
            if (O_flex[o] != "" && O_flex[o] != "-") D_flex[idx] = O_flex[o]
            if (O_min[o] > 0) D_min[idx] = O_min[o]
            if (O_pri[o] > 0) D_pri[idx] = O_pri[o]
        }
    } else if (O_act[o] == "add") {
        idx = find_day_block(O_nid[o])
        if (idx > 0) remove_day_block(idx)
        add_day_block(O_nid[o], O_title[o], O_cat[o], O_start[o], O_end[o], O_flex[o], O_min[o], O_pri[o])
    } else if (O_act[o] == "replace") {
        idx = find_day_block(O_tid[o])
        if (idx > 0) remove_day_block(idx)
        add_day_block(O_nid[o], O_title[o], O_cat[o], O_start[o], O_end[o], O_flex[o], O_min[o], O_pri[o])
    }
}

function sort_day_blocks(    i, j, tmp_id, tmp_t, tmp_c, tmp_s, tmp_e, tmp_f, tmp_m, tmp_p) {
    for (i = 2; i <= D_cnt; i++) {
        tmp_id = D_id[i]; tmp_t = D_title[i]; tmp_c = D_cat[i]
        tmp_s = D_s[i]; tmp_e = D_e[i]; tmp_f = D_flex[i]
        tmp_m = D_min[i]; tmp_p = D_pri[i]
        j = i - 1
        while (j >= 1 && (D_s[j] > tmp_s || (D_s[j] == tmp_s && D_e[j] > tmp_e))) {
            D_id[j+1] = D_id[j]; D_title[j+1] = D_title[j]; D_cat[j+1] = D_cat[j]
            D_s[j+1] = D_s[j]; D_e[j+1] = D_e[j]; D_flex[j+1] = D_flex[j]
            D_min[j+1] = D_min[j]; D_pri[j+1] = D_pri[j]
            j--
        }
        D_id[j+1] = tmp_id; D_title[j+1] = tmp_t; D_cat[j+1] = tmp_c
        D_s[j+1] = tmp_s; D_e[j+1] = tmp_e; D_flex[j+1] = tmp_f
        D_min[j+1] = tmp_m; D_pri[j+1] = tmp_p
    }
}

function resolve_day(ymd,    jdn, dow, wk, i, o) {
    D_cnt = 0
    jdn = ymd_to_jdn(ymd)
    dow = jdn_to_dow(jdn)
    wk = jdn_to_isoweek(jdn)

    for (i = 1; i <= num_tmpl; i++) {
        if (matches_recurrence(T_rec[i], ymd, dow, wk)) {
            add_day_block(T_id[i], T_title[i], T_cat[i], T_start[i], T_end[i], T_flex[i], T_min[i], T_pri[i])
        }
    }
    # Apply week overrides first, then date overrides
    for (o = 1; o <= num_ovr; o++) {
        if (O_scope[o] == ("week:" wk)) apply_ovr_entry(o)
    }
    for (o = 1; o <= num_ovr; o++) {
        if (O_scope[o] == ("date:" ymd)) apply_ovr_entry(o)
    }
    sort_day_blocks()
}

function init_colors() {
    if (USE_COLOR == 1) {
        C_RST = "\033[0m"; C_BOLD = "\033[1m"; C_DIM = "\033[2m"
        C_CYAN = "\033[36m"; C_GREEN = "\033[32m"; C_YELLOW = "\033[33m"
        C_RED = "\033[31m"; C_BLUE = "\033[34m"; C_MAG = "\033[35m"
    } else {
        C_RST = ""; C_BOLD = ""; C_DIM = ""; C_CYAN = ""
        C_GREEN = ""; C_YELLOW = ""; C_RED = ""; C_BLUE = ""; C_MAG = ""
    }
}

function progress_bar(pct, width,    filled, i, s) {
    if (pct < 0) pct = 0
    if (pct > 100) pct = 100
    filled = int((pct * width) / 100 + 0.5)
    s = ""
    for (i = 1; i <= width; i++) {
        s = s (i <= filled ? "█" : "░")
    }
    return s
}

function compute_score(ymd,    i, tot, done_c, skip_c, tot_min, done_min, st) {
    tot = D_cnt; done_c = 0; skip_c = 0; tot_min = 0; done_min = 0
    for (i = 1; i <= D_cnt; i++) {
        tot_min += (D_e[i] - D_s[i])
        st = LOG_STATUS[ymd SUBSEP D_id[i]]
        if (st == "done") {
            done_c++; done_min += (D_e[i] - D_s[i])
        } else if (st == "partial") {
            done_min += int((D_e[i] - D_s[i]) / 2)
        } else if (st == "skip") {
            skip_c++
        }
    }
    SC_tot = tot; SC_done = done_c; SC_skip = skip_c
    SC_pct = (tot > 0 ? int((done_c * 100) / tot + 0.5) : 0)
    SC_tot_min = tot_min; SC_done_min = done_min
}

function cmd_view_day(ymd,    jdn, dow, i, t, active_idx, pct, rem, st, status_str, flex_tag, dur, has_todo, next_idx, gap_d, gap_list, sc_str) {
    resolve_day(ymd)
    compute_score(ymd)
    jdn = ymd_to_jdn(ymd)
    dow = jdn_to_dow(jdn)

    active_idx = 0
    next_idx = 0
    for (i = 1; i <= D_cnt; i++) {
        if (IS_TODAY == 1 && NOW_LMIN >= D_s[i] && NOW_LMIN < D_e[i]) {
            active_idx = i
        } else if (IS_TODAY == 1 && next_idx == 0 && D_s[i] > NOW_LMIN) {
            next_idx = i
        }
    }

    sc_str = sprintf("%d/%d (%%%d)", SC_done, SC_tot, SC_pct)
    printf "%s╭─ 📅 %s, %s │ Saat: %s │ Karne: %s%s\n", C_CYAN C_BOLD, dow_tr(dow), ymd, NOW_HHMM, sc_str, C_RST
    if (IS_TODAY == 1 && active_idx > 0) {
        dur = D_e[active_idx] - D_s[active_idx]
        pct = (dur > 0 ? int(((NOW_LMIN - D_s[active_idx]) * 100) / dur) : 0)
        rem = D_e[active_idx] - NOW_LMIN
        printf "%s│ ▶ ŞU AN:%s [%s%s%s] %s  %s-%s  [%s] %d%% (%d dk kaldı)\n", \
            C_GREEN C_BOLD, C_RST, C_YELLOW, D_id[active_idx], C_RST, D_title[active_idx], \
            lmin_to_hhmm(D_s[active_idx]), lmin_to_hhmm(D_e[active_idx]), progress_bar(pct, 14), pct, rem
    } else if (IS_TODAY == 1 && next_idx > 0) {
        rem = D_s[next_idx] - NOW_LMIN
        printf "%s│ ○ BOŞLUK:%s Sıradaki blok [%s] %s (%d dk sonra)\n", \
            C_YELLOW, C_RST, D_id[next_idx], D_title[next_idx], rem
    } else if (IS_TODAY == 1) {
        printf "%s│ 🌙 Gün tamamlandı veya planlı blok dışında.%s\n", C_DIM, C_RST
    }
    printf "%s╰──────────────────────────────────────────────────────────────────────────────╯%s\n\n", C_CYAN, C_RST

    printf " %s%-8s %-13s %-7s %-32s %-6s %-15s%s\n", C_BOLD, "ID", "Saat", "Süre", "Blok Adı", "Tip", "Durum", C_RST
    printf " %s───────────────────────────────────────────────────────────────────────────────%s\n", C_DIM, C_RST

    for (i = 1; i <= D_cnt; i++) {
        dur = D_e[i] - D_s[i]
        st = LOG_STATUS[ymd SUBSEP D_id[i]]
        if (st == "done") {
            status_str = C_GREEN "✓ Tamam" C_RST
        } else if (st == "skip") {
            status_str = C_RED "✗ Atlandı" C_RST
        } else if (st == "partial") {
            status_str = C_YELLOW "~ Kısmi" C_RST
        } else if (IS_TODAY == 1 && i == active_idx) {
            status_str = C_GREEN C_BOLD "▶ " (D_e[i] - NOW_LMIN) " dk kaldı" C_RST
        } else if (IS_TODAY == 1 && i == next_idx) {
            status_str = C_CYAN "○ Sırada" C_RST
        } else if (IS_TODAY == 1 && D_e[i] <= NOW_LMIN) {
            status_str = C_DIM "· Geçti (işaretsiz)" C_RST
        } else {
            status_str = (D_flex[i] == "lock" ? C_MAG "🔒 Kilit" C_RST : C_DIM "○ Planlı" C_RST)
        }

        flex_tag = "[" substr(D_flex[i], 1, 4) "]"
        if (D_flex[i] == "fixed") flex_tag = "[fix]"
        else if (D_flex[i] == "flex") flex_tag = "[flex]"
        else if (D_flex[i] == "opt") flex_tag = "[opt]"
        else if (D_flex[i] == "lock") flex_tag = "[lock]"

        printf " %-8s %s-%s  %-7s %-32s %-6s %s\n", \
            D_id[i], lmin_to_hhmm(D_s[i]), lmin_to_hhmm(D_e[i]), dur_str(dur), \
            substr(D_title[i], 1, 32), flex_tag, status_str

        # Print block-linked todos
        for (t = 1; t <= num_todos; t++) {
            if ((TD_date[t] == ymd || TD_date[t] == "any") && TD_bid[t] == D_id[i]) {
                printf "          %s└─ [%s] %s: %s%s\n", \
                    (TD_done[t] ? C_DIM : C_YELLOW), (TD_done[t] ? "✓" : " "), TD_id[t], TD_title[t], C_RST
            }
        }
    }
    printf " %s───────────────────────────────────────────────────────────────────────────────%s\n", C_DIM, C_RST

    # Gaps
    gap_list = ""
    for (i = 1; i < D_cnt; i++) {
        gap_d = D_s[i+1] - D_e[i]
        if (gap_d >= 10) {
            gap_list = gap_list (gap_list != "" ? ", " : "") lmin_to_hhmm(D_e[i]) "-" lmin_to_hhmm(D_s[i+1]) " (" gap_d " dk)"
        }
    }
    if (gap_list != "") {
        printf " %sBoşluklar:%s %s\n", C_DIM, C_RST, gap_list
    }

    # Standalone todos
    has_todo = 0
    for (t = 1; t <= num_todos; t++) {
        if ((TD_date[t] == ymd || TD_date[t] == "any") && TD_bid[t] == "-") {
            if (!has_todo) {
                printf "\n %s📌 Bağımsız Görevler:%s\n", C_BOLD, C_RST
                has_todo = 1
            }
            printf "  %s[%s] %-4s %s%s\n", (TD_done[t] ? C_DIM : ""), (TD_done[t] ? "✓" : " "), TD_id[t] ":", TD_title[t], C_RST
        }
    }
}

function cmd_prompt_status(ymd,    i, rem) {
    resolve_day(ymd)
    for (i = 1; i <= D_cnt; i++) {
        if (NOW_LMIN >= D_s[i] && NOW_LMIN < D_e[i]) {
            rem = D_e[i] - NOW_LMIN
            printf "[%s: %ddk]\n", D_id[i], rem
            return
        }
    }
    printf ""
}

function cmd_view_week(ymd,    jdn, dow, mon_jdn, d, cur_ymd, i, dur, line_s) {
    jdn = ymd_to_jdn(ymd)
    dow = jdn_to_dow(jdn)
    mon_jdn = jdn - (dow - 1)
    printf "%s📅 Haftalık Program (%s)%s\n\n", C_CYAN C_BOLD, jdn_to_isoweek(jdn), C_RST
    for (d = 0; d < 7; d++) {
        cur_ymd = jdn_to_ymd(mon_jdn + d)
        resolve_day(cur_ymd)
        compute_score(cur_ymd)
        printf " %s%-9s (%s)%s  Karne: %d/%d (%%%d)\n", \
            (cur_ymd == ymd ? C_GREEN C_BOLD : C_BOLD), dow_tr(d + 1), cur_ymd, C_RST, SC_done, SC_tot, SC_pct
        line_s = ""
        for (i = 1; i <= D_cnt; i++) {
            line_s = line_s (line_s != "" ? " | " : "") lmin_to_hhmm(D_s[i]) "-" lmin_to_hhmm(D_e[i]) " " D_id[i]
        }
        printf "   %s%s%s\n", C_DIM, line_s, C_RST
    }
}

function cmd_gaps(ymd, min_req,    i, gap_d, found) {
    resolve_day(ymd)
    found = 0
    printf "%s🔍 Uygun Boşluklar (%s)%s:\n", C_CYAN C_BOLD, ymd, C_RST
    if (D_cnt > 0 && D_s[1] - DS_MIN >= min_req) {
        printf "  • %s - %s (%d dk)\n", lmin_to_hhmm(DS_MIN), lmin_to_hhmm(D_s[1]), D_s[1] - DS_MIN
        found = 1
    }
    for (i = 1; i < D_cnt; i++) {
        gap_d = D_s[i+1] - D_e[i]
        if (gap_d >= min_req) {
            printf "  • %s - %s (%d dk) — [%s sonrası]\n", lmin_to_hhmm(D_e[i]), lmin_to_hhmm(D_s[i+1]), gap_d, D_id[i]
            found = 1
        }
    }
    if (D_cnt > 0 && LOCK_LMIN - D_e[D_cnt] >= min_req) {
        printf "  • %s - %s (%d dk)\n", lmin_to_hhmm(D_e[D_cnt]), lmin_to_hhmm(LOCK_LMIN), LOCK_LMIN - D_e[D_cnt]
        found = 1
    }
    if (!found) printf "  %sEn az %d dk uygun boşluk bulunamadı.%s\n", C_YELLOW, min_req, C_RST
}

function cmd_report(ymd, scope,    jdn, dow, mon_jdn, d, cur_ymd, tot_b, tot_d, i, cat, cat_tot, cat_done, st, seen_dates, k, d_cnt) {
    printf "%s📊 Günün Karnesi & İlerleme Raporu (%s)%s\n", C_CYAN C_BOLD, scope, C_RST
    printf " %s─────────────────────────────────────────────────────────────────%s\n", C_DIM, C_RST
    tot_b = 0; tot_d = 0
    if (scope == "today") {
        resolve_day(ymd)
        compute_score(ymd)
        printf " Tarih: %s | Tamamlanan: %d/%d (%%%d) | Süre: %d/%d dk\n", ymd, SC_done, SC_tot, SC_pct, SC_done_min, SC_tot_min
        for (i = 1; i <= D_cnt; i++) {
            st = LOG_STATUS[ymd SUBSEP D_id[i]]
            cat = D_cat[i]
            cat_tot[cat]++
            if (st == "done") cat_done[cat]++
        }
    } else if (scope == "week") {
        jdn = ymd_to_jdn(ymd); dow = jdn_to_dow(jdn); mon_jdn = jdn - (dow - 1)
        for (d = 0; d < 7; d++) {
            cur_ymd = jdn_to_ymd(mon_jdn + d)
            resolve_day(cur_ymd)
            compute_score(cur_ymd)
            tot_b += SC_tot; tot_d += SC_done
            printf " %-10s (%s) : %2d/%-2d (%%%3d) [%s]\n", \
                dow_tr(d+1), cur_ymd, SC_done, SC_tot, SC_pct, progress_bar(SC_pct, 15)
            for (i = 1; i <= D_cnt; i++) {
                cat = D_cat[i]; cat_tot[cat]++
                if (LOG_STATUS[cur_ymd SUBSEP D_id[i]] == "done") cat_done[cat]++
            }
        }
        printf " %s─────────────────────────────────────────────────────────────────%s\n", C_DIM, C_RST
        printf " Haftalık Toplam: %d/%d (%%%d)\n", tot_d, tot_b, (tot_b > 0 ? int((tot_d * 100) / tot_b + 0.5) : 0)
    } else {
        # all-time from logs.tsv
        d_cnt = 0
        for (k = 1; k <= num_logs; k++) {
            if (!(L_date[k] in seen_dates)) {
                seen_dates[L_date[k]] = 1
                d_cnt++
            }
        }
        if (d_cnt == 0) {
            printf " Henüz kayıtlı karne verisi yok. `day done <id>` ile başlayabilirsiniz.\n"
            return
        }
        for (cur_ymd in seen_dates) {
            resolve_day(cur_ymd)
            compute_score(cur_ymd)
            tot_b += SC_tot; tot_d += SC_done
            printf " %s : %2d/%-2d (%%%3d) [%s]\n", cur_ymd, SC_done, SC_tot, SC_pct, progress_bar(SC_pct, 15)
            for (i = 1; i <= D_cnt; i++) {
                cat = D_cat[i]; cat_tot[cat]++
                if (LOG_STATUS[cur_ymd SUBSEP D_id[i]] == "done") cat_done[cat]++
            }
        }
        printf " %s─────────────────────────────────────────────────────────────────%s\n", C_DIM, C_RST
        printf " Tüm Zamanlar (%d gün): %d/%d (%%%d)\n", d_cnt, tot_d, tot_b, (tot_b > 0 ? int((tot_d * 100) / tot_b + 0.5) : 0)
    }

    printf "\n %sKategori Dağılımı:%s\n", C_BOLD, C_RST
    for (cat in cat_tot) {
        printf "   %-10s : %d/%d (%%%d)\n", cat, cat_done[cat] + 0, cat_tot[cat], int(((cat_done[cat] + 0) * 100) / cat_tot[cat] + 0.5)
    }
}

# Snapshot before/after arrays for diff display and reflow
function snapshot_before(    i) {
    B_cnt = D_cnt
    for (i = 1; i <= D_cnt; i++) {
        B_id[i] = D_id[i]; B_title[i] = D_title[i]; B_s[i] = D_s[i]; B_e[i] = D_e[i]; B_flex[i] = D_flex[i]
    }
}

function has_conflict_with(ns, ne, skip_id,    i, cnt) {
    cnt = 0
    for (i = 1; i <= D_cnt; i++) {
        if (D_id[i] == skip_id) continue
        if (ns < D_e[i] && ne > D_s[i]) cnt++
    }
    return cnt
}

function print_diff(    i) {
    printf "\n %s📋 Önce -> Sonra Önizleme:%s\n", C_CYAN C_BOLD, C_RST
    printf " %-8s %-13s -> %-13s  %s\n", "ID", "Önce", "Sonra", "Blok"
    printf " ────────────────────────────────────────────────────────────────\n"
    for (i = 1; i <= D_cnt; i++) {
        printf " %-8s %-13s -> %s-%s  %s\n", \
            D_id[i], (D_id[i] in B_MAP ? B_MAP[D_id[i]] : "(YENİ)       "), \
            lmin_to_hhmm(D_s[i]), lmin_to_hhmm(D_e[i]), D_title[i]
    }
}

function build_bmap(    i) {
    delete B_MAP
    for (i = 1; i <= B_cnt; i++) {
        B_MAP[B_id[i]] = lmin_to_hhmm(B_s[i]) "-" lmin_to_hhmm(B_e[i])
    }
}

function reflow_shift(new_id, ns, ne,    i, cur_end, dur, overflow, deficit, shrinkable, take) {
    # Push overlapping or subsequent non-fixed, non-lock blocks forward; protect sleep_lock
    cur_end = ne
    for (i = 1; i <= D_cnt; i++) {
        if (D_id[i] == new_id) continue
        if (D_e[i] <= ns) continue
        if (D_flex[i] == "fixed" || D_flex[i] == "lock") {
            # Cannot move fixed/lock; if cur_end hits fixed start, no push across fixed unless space
            continue
        }
        if (D_s[i] < cur_end) {
            dur = D_e[i] - D_s[i]
            D_s[i] = cur_end
            D_e[i] = cur_end + dur
            cur_end = D_e[i]
        } else {
            cur_end = D_e[i]
        }
    }
    # Check sleep lock ceiling (exclude lock block itself, keep its start as ceiling if present)
    overflow = 0
    for (i = 1; i <= D_cnt; i++) {
        if (D_flex[i] == "lock") continue
        if (D_e[i] > LOCK_START_MIN) {
            overflow = D_e[i] - LOCK_START_MIN
        }
    }
    if (overflow > 0) {
        # Compress flexible blocks (from lowest priority / largest slack) down to min_dur
        deficit = overflow
        for (i = D_cnt; i >= 1 && deficit > 0; i--) {
            if (D_id[i] == new_id || D_flex[i] == "fixed" || D_flex[i] == "lock") continue
            shrinkable = (D_e[i] - D_s[i]) - D_min[i]
            if (shrinkable > 0) {
                take = (shrinkable >= deficit ? deficit : shrinkable)
                D_e[i] -= take
                deficit -= take
            }
        }
        # Re-pack contiguous shifted blocks so no gaps remain from shrinking
        sort_day_blocks()
        for (i = 1; i < D_cnt; i++) {
            if (D_flex[i+1] == "fixed" || D_flex[i+1] == "lock") continue
            if (D_e[i] > D_s[i+1]) {
                dur = D_e[i+1] - D_s[i+1]
                D_s[i+1] = D_e[i]
                D_e[i+1] = D_s[i+1] + dur
            }
        }
    }
    sort_day_blocks()
}

function reflow_squeeze(new_id, ns, ne,    i, total_flex_slack, flex_n, need, idx, dur, take) {
    # First find how much overlap new block causes with flex blocks
    need = 0
    for (i = 1; i <= D_cnt; i++) {
        if (D_id[i] == new_id || D_flex[i] == "fixed" || D_flex[i] == "lock") continue
        if (ns < D_e[i] && ne > D_s[i]) {
            need += ( (ne < D_e[i] ? ne : D_e[i]) - (ns > D_s[i] ? ns : D_s[i]) )
        }
    }
    # Shrink overlapping/subsequent flex blocks down to min_dur, then shift cleanly
    for (i = 1; i <= D_cnt && need > 0; i++) {
        if (D_id[i] == new_id || D_flex[i] == "fixed" || D_flex[i] == "lock") continue
        if (D_e[i] <= ns) continue
        dur = D_e[i] - D_s[i]
        if (dur > D_min[i]) {
            take = dur - D_min[i]
            if (take > need) take = need
            D_e[i] -= take
            need -= take
        }
    }
    reflow_shift(new_id, ns, ne)
}

function reflow_overwrite(new_id, ns, ne,    i, to_del, k) {
    k = 0
    for (i = 1; i <= D_cnt; i++) {
        if (D_id[i] == new_id) continue
        if (ns < D_e[i] && ne > D_s[i]) {
            if (D_s[i] >= ns && D_e[i] <= ne) {
                k++; to_del[k] = D_id[i]
            } else if (D_s[i] < ns && D_e[i] > ne) {
                D_e[i] = ns
            } else if (D_s[i] < ns) {
                D_e[i] = ns
            } else {
                D_s[i] = ne
            }
        }
    }
    for (i = 1; i <= k; i++) {
        remove_day_block(find_day_block(to_del[i]))
    }
    sort_day_blocks()
}

function write_overrides_for_diff(scope,    i, out_line) {
    # Compare B_id/B_s/B_e with D_id/D_s/D_e and emit modify/cancel/add lines for OVR_FILE
    for (i = 1; i <= B_cnt; i++) {
        if (find_day_block(B_id[i]) == 0) {
            printf "%s\tcancel\t%s\t-\t-\t-\t-\t-\t-\t0\t0\n", scope, B_id[i] >> OVR_FILE
        }
    }
    for (i = 1; i <= D_cnt; i++) {
        if (!(D_id[i] in B_MAP)) {
            printf "%s\tadd\t-\t%s\t%s\t%s\t%s\t%s\t%s\t%d\t%d\n", \
                scope, D_id[i], D_title[i], D_cat[i], lmin_to_hhmm(D_s[i]), lmin_to_hhmm(D_e[i]), D_flex[i], D_min[i], D_pri[i] >> OVR_FILE
        } else if (B_MAP[D_id[i]] != (lmin_to_hhmm(D_s[i]) "-" lmin_to_hhmm(D_e[i]))) {
            printf "%s\tmodify\t%s\t-\t-\t-\t%s\t%s\t-\t0\t0\n", \
                scope, D_id[i], lmin_to_hhmm(D_s[i]), lmin_to_hhmm(D_e[i]) >> OVR_FILE
        }
    }
    close(OVR_FILE)
}

function find_lock_start(    i) {
    LOCK_START_MIN = LOCK_LMIN
    for (i = 1; i <= D_cnt; i++) {
        if (D_flex[i] == "lock") {
            LOCK_START_MIN = D_s[i]
            return
        }
    }
}

function cmd_plan_add(ymd, scope, mode, nid, ntitle, ncat, nstart, nend, nflex, nmin, npri, apply,    ns, ne, c_cnt) {
    resolve_day(ymd)
    find_lock_start()
    snapshot_before()
    build_bmap()

    ns = to_lmin(nstart, DS_MIN)
    ne = to_lmin(nend, DS_MIN)
    if (ne <= ns) ne += 1440

    c_cnt = has_conflict_with(ns, ne, nid)
    add_day_block(nid, ntitle, ncat, nstart, nend, nflex, nmin, npri)
    sort_day_blocks()

    if (c_cnt > 0) {
        if (mode == "overwrite") reflow_overwrite(nid, ns, ne)
        else if (mode == "squeeze") reflow_squeeze(nid, ns, ne)
        else reflow_shift(nid, ns, ne)
    }

    print_diff()
    if (apply == 1) {
        write_overrides_for_diff(scope)
        printf "\n%s✓ Değişiklikler uygulandı (%s, mod: %s).%s\n", C_GREEN, scope, mode, C_RST
    }
}

function cmd_plan_replace(ymd, scope, mode, tid, nid, ntitle, dur_min, nflex, apply,    idx, ns, ne) {
    resolve_day(ymd)
    find_lock_start()
    idx = find_day_block(tid)
    if (idx == 0) {
        printf "%sHata: '%s' ID'li blok %s tarihinde bulunamadı.%s\n", C_RED, tid, ymd, C_RST
        exit 2
    }
    snapshot_before()
    build_bmap()
    ns = D_s[idx]
    ne = ns + dur_min
    ncat = D_cat[idx]
    remove_day_block(idx)
    add_day_block(nid, ntitle, ncat, lmin_to_hhmm(ns), lmin_to_hhmm(ne), nflex, int(dur_min/2), 2)
    sort_day_blocks()

    if (has_conflict_with(ns, ne, nid) > 0) {
        if (mode == "overwrite") reflow_overwrite(nid, ns, ne)
        else if (mode == "squeeze") reflow_squeeze(nid, ns, ne)
        else reflow_shift(nid, ns, ne)
    }
    print_diff()
    if (apply == 1) {
        write_overrides_for_diff(scope)
        printf "\n%s✓ '%s' -> '%s' ile değiştirildi (%s).%s\n", C_GREEN, tid, nid, scope, C_RST
    }
}

function cmd_shift_day(ymd, delta_min, apply,    i, overflow, shrinkable, take, dur) {
    resolve_day(ymd)
    find_lock_start()
    snapshot_before()
    build_bmap()

    for (i = 1; i <= D_cnt; i++) {
        if (D_flex[i] == "fixed" || D_flex[i] == "lock") continue
        D_s[i] += delta_min
        D_e[i] += delta_min
    }

    # Protect sleep lock by compressing flex blocks from lowest priority / bottom
    overflow = 0
    for (i = 1; i <= D_cnt; i++) {
        if (D_flex[i] == "lock") continue
        if (D_e[i] > LOCK_START_MIN) overflow = D_e[i] - LOCK_START_MIN
    }
    if (overflow > 0) {
        for (i = D_cnt; i >= 1 && overflow > 0; i--) {
            if (D_flex[i] == "fixed" || D_flex[i] == "lock") continue
            shrinkable = (D_e[i] - D_s[i]) - D_min[i]
            if (shrinkable > 0) {
                take = (shrinkable >= overflow ? overflow : shrinkable)
                D_e[i] -= take
                overflow -= take
            }
        }
        # Re-pack shifted blocks so they stay contiguous before lock
        for (i = D_cnt - 1; i >= 1; i--) {
            if (D_flex[i] == "lock" || D_flex[i+1] == "lock") {
                if (D_flex[i+1] == "lock" && D_e[i] > D_s[i+1]) {
                    dur = D_e[i] - D_s[i]
                    D_e[i] = D_s[i+1]
                    D_s[i] = D_e[i] - dur
                }
                continue
            }
            if (D_e[i] > D_s[i+1]) {
                dur = D_e[i] - D_s[i]
                D_e[i] = D_s[i+1]
                D_s[i] = D_e[i] - dur
            }
        }
    }

    print_diff()
    if (apply == 1) {
        write_overrides_for_diff("date:" ymd)
        printf "\n%s✓ Gün %+d dk kaydırıldı; uyku kilidi (%s) korundu.%s\n", C_GREEN, delta_min, lmin_to_hhmm(LOCK_START_MIN), C_RST
    }
}

function cmd_resolve_tsv(ymd,    i, st) {
    resolve_day(ymd)
    for (i = 1; i <= D_cnt; i++) {
        st = LOG_STATUS[ymd SUBSEP D_id[i]]
        if (st == "") st = "planned"
        printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\t%d\t%d\t%s\n", \
            D_id[i], D_title[i], D_cat[i], lmin_to_hhmm(D_s[i]), lmin_to_hhmm(D_e[i]), D_flex[i], st, D_s[i], D_e[i], (D_e[i]-D_s[i])
    }
}

BEGIN {
    DS_MIN = hhmm_to_raw(DAY_START != "" ? DAY_START : "09:00")
    LOCK_LMIN = to_lmin((SLEEP_LOCK != "" ? SLEEP_LOCK : "00:30"), DS_MIN)
    NOW_RAW = hhmm_to_raw(NOW_HHMM)
    LOGICAL_TODAY = NOW_YMD
    NOW_LMIN = NOW_RAW
    if (NOW_RAW < DS_MIN) {
        LOGICAL_TODAY = jdn_to_ymd(ymd_to_jdn(NOW_YMD) - 1)
        NOW_LMIN = NOW_RAW + 1440
    }
    if (TARGET_YMD == "" || TARGET_YMD == "today") TARGET_YMD = LOGICAL_TODAY
    else if (TARGET_YMD == "yesterday") TARGET_YMD = jdn_to_ymd(ymd_to_jdn(LOGICAL_TODAY) - 1)
    else if (TARGET_YMD == "tomorrow") TARGET_YMD = jdn_to_ymd(ymd_to_jdn(LOGICAL_TODAY) + 1)

    IS_TODAY = (TARGET_YMD == LOGICAL_TODAY ? 1 : 0)

    init_colors()
    load_data()

    if (CMD == "view_day" || CMD == "") cmd_view_day(TARGET_YMD)
    else if (CMD == "prompt") cmd_prompt_status(LOGICAL_TODAY)
    else if (CMD == "view_week") cmd_view_week(TARGET_YMD)
    else if (CMD == "gaps") cmd_gaps(TARGET_YMD, (MIN_GAP + 0 > 0 ? MIN_GAP + 0 : 15))
    else if (CMD == "report") cmd_report(TARGET_YMD, (SCOPE != "" ? SCOPE : "today"))
    else if (CMD == "plan_add") cmd_plan_add(TARGET_YMD, SCOPE, MODE, P_ID, P_TITLE, P_CAT, P_START, P_END, P_FLEX, P_MIN + 0, P_PRI + 0, APPLY + 0)
    else if (CMD == "plan_replace") cmd_plan_replace(TARGET_YMD, SCOPE, MODE, P_TID, P_ID, P_TITLE, P_DUR + 0, P_FLEX, APPLY + 0)
    else if (CMD == "shift_day") cmd_shift_day(TARGET_YMD, DELTA + 0, APPLY + 0)
    else if (CMD == "resolve_tsv") cmd_resolve_tsv(TARGET_YMD)
    else if (CMD == "logical_today") print LOGICAL_TODAY
}

