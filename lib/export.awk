# lib/export.awk — Multi-device export generator (run with -f lib/engine.awk -f lib/export.awk)
# Generates TODAY.md, WEEK.md, index.html, schedule.ics in EXPORT_DIR

function export_today_md(ymd, out_path,    i, t, jdn, dow, st, icon, has_td) {
    resolve_day(ymd)
    compute_score(ymd)
    jdn = ymd_to_jdn(ymd); dow = jdn_to_dow(jdn)

    printf "# 📅 %s (%s)\n\n", dow_tr(dow), ymd > out_path
    printf "**Karne:** %d/%d (%%%d) | **Gün:** `%s – %s`\n\n", SC_done, SC_tot, SC_pct, DAY_START, SLEEP_LOCK > out_path
    printf "| ID | Saat | Süre | Blok | Tip | Durum |\n" > out_path
    printf "| :--- | :--- | :--- | :--- | :--- | :--- |\n" > out_path
    for (i = 1; i <= D_cnt; i++) {
        st = LOG_STATUS[ymd SUBSEP D_id[i]]
        icon = (st == "done" ? "✅ Tamam" : (st == "skip" ? "❌ Atlandı" : (st == "partial" ? "🟡 Kısmi" : "⬜ Planlı")))
        printf "| `%s` | %s - %s | %s | %s | %s | %s |\n", \
            D_id[i], lmin_to_hhmm(D_s[i]), lmin_to_hhmm(D_e[i]), dur_str(D_e[i]-D_s[i]), D_title[i], D_flex[i], icon > out_path
        for (t = 1; t <= num_todos; t++) {
            if ((TD_date[t] == ymd || TD_date[t] == "any") && TD_bid[t] == D_id[i]) {
                printf "| | | | ↳ [%s] `%s`: %s | todo | |\n", (TD_done[t] ? "x" : " "), TD_id[t], TD_title[t] > out_path
            }
        }
    }

    has_td = 0
    for (t = 1; t <= num_todos; t++) {
        if ((TD_date[t] == ymd || TD_date[t] == "any") && TD_bid[t] == "-") {
            if (!has_td) {
                printf "\n## 📌 Bağımsız Görevler\n\n" > out_path
                has_td = 1
            }
            printf "- [%s] `%s`: %s\n", (TD_done[t] ? "x" : " "), TD_id[t], TD_title[t] > out_path
        }
    }
    close(out_path)
}

function export_week_md(ymd, out_path,    jdn, dow, mon_jdn, d, cur_ymd, i, st, icon) {
    jdn = ymd_to_jdn(ymd); dow = jdn_to_dow(jdn); mon_jdn = jdn - (dow - 1)
    printf "# 📆 Haftalık Program (%s)\n\n", jdn_to_isoweek(jdn) > out_path
    for (d = 0; d < 7; d++) {
        cur_ymd = jdn_to_ymd(mon_jdn + d)
        resolve_day(cur_ymd)
        compute_score(cur_ymd)
        printf "## %s (%s) — Karne: %d/%d (%%%d)\n\n", dow_tr(d+1), cur_ymd, SC_done, SC_tot, SC_pct > out_path
        printf "| ID | Saat | Blok | Durum |\n| :--- | :--- | :--- | :--- |\n" > out_path
        for (i = 1; i <= D_cnt; i++) {
            st = LOG_STATUS[cur_ymd SUBSEP D_id[i]]
            icon = (st == "done" ? "✅" : (st == "skip" ? "❌" : (st == "partial" ? "🟡" : "⬜")))
            printf "| `%s` | %s-%s | %s | %s |\n", D_id[i], lmin_to_hhmm(D_s[i]), lmin_to_hhmm(D_e[i]), D_title[i], icon > out_path
        }
        printf "\n" > out_path
    }
    close(out_path)
}

function html_esc(s) {
    gsub(/&/, "\\&amp;", s)
    gsub(/</, "\\&lt;", s)
    gsub(/>/, "\\&gt;", s)
    gsub(/"/, "\\&quot;", s)
    return s
}

function export_html(ymd, out_path,    i, t, jdn, dow, st, badge, ds_m, has_td) {
    resolve_day(ymd)
    compute_score(ymd)
    jdn = ymd_to_jdn(ymd); dow = jdn_to_dow(jdn)

    printf "<!DOCTYPE html><html lang=\"tr\"><head><meta charset=\"utf-8\">" > out_path
    printf "<meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">" > out_path
    printf "<title>Günlük Program — %s</title>", ymd > out_path
    printf "<style>" > out_path
    printf ":root{--bg:#0f172a;--card:#1e293b;--fg:#f1f5f9;--muted:#94a3b8;--acc:#38bdf8;--ok:#22c55e;--warn:#eab308;--lock:#c084fc;}" > out_path
    printf "@media(prefers-color-scheme:light){:root{--bg:#f8fafc;--card:#ffffff;--fg:#0f172a;--muted:#64748b;--acc:#0284c7;--ok:#16a34a;--warn:#ca8a04;--lock:#9333ea;}}" > out_path
    printf "body{font-family:system-ui,-apple-system,sans-serif;background:var(--bg);color:var(--fg);margin:0;padding:16px;max-width:760px;margin-inline:auto;}" > out_path
    printf ".hdr{background:var(--card);border-radius:12px;padding:16px;margin-bottom:16px;border:1px solid rgba(148,163,184,.2);}" > out_path
    printf ".hdr h1{margin:0 0 6px;font-size:1.25rem;}.meta{color:var(--muted);font-size:.9rem;}" > out_path
    printf ".now-box{margin-top:12px;padding:12px;border-radius:8px;background:rgba(56,189,248,.12);border-left:4px solid var(--acc);}" > out_path
    printf ".bar-bg{height:8px;background:rgba(148,163,184,.25);border-radius:99px;margin-top:8px;overflow:hidden;}" > out_path
    printf ".bar-fg{height:100%%;background:var(--acc);width:0%%;transition:width .3s;}" > out_path
    printf ".blk{background:var(--card);border-radius:10px;padding:12px 14px;margin-bottom:8px;display:flex;justify-content:space-between;align-items:center;gap:10px;border:1px solid rgba(148,163,184,.15);}" > out_path
    printf ".blk.active{border-color:var(--acc);box-shadow:0 0 0 1px var(--acc);}.blk.done{opacity:.75;}" > out_path
    printf ".time{font-variant-numeric:tabular-nums;font-weight:600;color:var(--acc);min-width:105px;}" > out_path
    printf ".title{flex:1;font-weight:500;}.id{font-family:monospace;font-size:.8rem;color:var(--muted);}" > out_path
    printf ".todo{font-size:.85rem;color:var(--warn);margin-top:4px;}.todos-box{background:var(--card);border-radius:10px;padding:14px;margin-top:14px;}" > out_path
    printf "</style></head><body>" > out_path

    printf "<div class=\"hdr\"><h1>📅 %s (%s)</h1>", dow_tr(dow), ymd > out_path
    printf "<div class=\"meta\">Karne: <strong>%d/%d (%%%d)</strong> • Saat: <span id=\"clk\">--:--</span></div>", SC_done, SC_tot, SC_pct > out_path
    printf "<div class=\"now-box\" id=\"nowBox\">Yükleniyor...<div class=\"bar-bg\"><div class=\"bar-fg\" id=\"nowBar\"></div></div></div></div>" > out_path

    printf "<div id=\"list\">" > out_path
    for (i = 1; i <= D_cnt; i++) {
        st = LOG_STATUS[ymd SUBSEP D_id[i]]
        badge = (st == "done" ? "✅" : (st == "skip" ? "❌" : (st == "partial" ? "🟡" : (D_flex[i] == "lock" ? "🔒" : "○"))))
        printf "<div class=\"blk %s\" data-s=\"%d\" data-e=\"%d\" data-id=\"%s\" data-title=\"%s\">", \
            (st == "done" ? "done" : ""), D_s[i], D_e[i], html_esc(D_id[i]), html_esc(D_title[i]) > out_path
        printf "<div class=\"time\">%s – %s</div>", lmin_to_hhmm(D_s[i]), lmin_to_hhmm(D_e[i]) > out_path
        printf "<div class=\"title\">%s <span class=\"id\">[%s]</span>", html_esc(D_title[i]), html_esc(D_id[i]) > out_path
        for (t = 1; t <= num_todos; t++) {
            if ((TD_date[t] == ymd || TD_date[t] == "any") && TD_bid[t] == D_id[i]) {
                printf "<div class=\"todo\">↳ [%s] %s</div>", (TD_done[t] ? "✓" : " "), html_esc(TD_title[t]) > out_path
            }
        }
        printf "</div><div>%s</div></div>", badge > out_path
    }
    printf "</div>" > out_path

    has_td = 0
    for (t = 1; t <= num_todos; t++) {
        if ((TD_date[t] == ymd || TD_date[t] == "any") && TD_bid[t] == "-") {
            if (!has_td) { printf "<div class=\"todos-box\"><strong>📌 Bağımsız Görevler</strong><ul>"; has_td = 1 }
            printf "<li>[%s] %s</li>", (TD_done[t] ? "✓" : " "), html_esc(TD_title[t]) > out_path
        }
    }
    if (has_td) printf "</ul></div>" > out_path

    printf "<script>const DS=%d;function upd(){const d=new Date(),hh=String(d.getHours()).padStart(2,'0'),mm=String(d.getMinutes()).padStart(2,'0');document.getElementById('clk').textContent=hh+':'+mm;let m=d.getHours()*60+d.getMinutes();if(m<DS)m+=1440;let act=null;document.querySelectorAll('.blk').forEach(el=>{const s=+el.dataset.s,e=+el.dataset.e;el.classList.remove('active');if(m>=s&&m<e){el.classList.add('active');act={s,e,t:el.dataset.title,id:el.dataset.id};}});const nb=document.getElementById('nowBox'),br=document.getElementById('nowBar');if(act){const p=Math.round(((m-act.s)/(act.e-act.s))*100);nb.firstChild.textContent='▶ ŞU AN: ['+act.id+'] '+act.t+' ('+(act.e-m)+' dk kaldı)';br.style.width=p+'%%';}else{nb.firstChild.textContent='○ Şu an aktif blok dışında.';br.style.width='0%%';}}upd();setInterval(upd,30000);</script></body></html>\n", DS_MIN > out_path
    close(out_path)
}

function ics_dt(ymd, lmin,    j, actual_ymd, p, hm) {
    j = ymd_to_jdn(ymd)
    if (lmin >= 1440) {
        j += int(lmin / 1440)
    }
    actual_ymd = jdn_to_ymd(j)
    gsub(/-/, "", actual_ymd)
    hm = lmin_to_hhmm(lmin)
    gsub(/:/, "", hm)
    return actual_ymd "T" hm "00"
}

function export_ics(ymd, out_path,    jdn, dow, mon_jdn, d, cur_ymd, i) {
    jdn = ymd_to_jdn(ymd); dow = jdn_to_dow(jdn); mon_jdn = jdn - (dow - 1)
    printf "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//zsh-day//TR\r\nCALSCALE:GREGORIAN\r\n" > out_path
    for (d = 0; d < 7; d++) {
        cur_ymd = jdn_to_ymd(mon_jdn + d)
        resolve_day(cur_ymd)
        for (i = 1; i <= D_cnt; i++) {
            printf "BEGIN:VEVENT\r\n" > out_path
            printf "UID:%s-%s@zsh-day\r\n", cur_ymd, D_id[i] > out_path
            printf "DTSTART:%s\r\n", ics_dt(cur_ymd, D_s[i]) > out_path
            printf "DTEND:%s\r\n", ics_dt(cur_ymd, D_e[i]) > out_path
            printf "SUMMARY:[%s] %s\r\n", D_id[i], D_title[i] > out_path
            printf "CATEGORIES:%s\r\n", D_cat[i] > out_path
            printf "END:VEVENT\r\n" > out_path
        }
    }
    printf "END:VCALENDAR\r\n" > out_path
    close(out_path)
}

BEGIN {
    if (CMD == "export" && EXPORT_DIR != "") {
        export_today_md(LOGICAL_TODAY, EXPORT_DIR "/TODAY.md")
        export_week_md(LOGICAL_TODAY, EXPORT_DIR "/WEEK.md")
        export_html(LOGICAL_TODAY, EXPORT_DIR "/index.html")
        export_ics(LOGICAL_TODAY, EXPORT_DIR "/schedule.ics")
    }
}
