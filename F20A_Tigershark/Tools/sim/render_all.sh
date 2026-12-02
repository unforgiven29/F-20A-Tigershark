#!/usr/bin/env bash
# Renders every F-20A cockpit display page in its test states (Tools/sim/states/*.txt) with the offline
# renderer and checks that nothing drawn leaves the display frame. Output: Docs/avionics_renders/*.png
# Requirements: lua5.1, python3 with pillow + numpy.   Run from the module root.
set -u
OUT=Docs/avionics_renders; TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
mkdir -p "$OUT"
fail=0
run() {  # page kind state title
    lua5.1 Tools/sim/render_page.lua "$1" "Tools/sim/states/$3.txt" "$TMP/g.txt" || { echo "LUA ERROR $1"; fail=1; return; }
    python3 Tools/sim/raster.py "$TMP/g.txt" "$OUT/${3#p_}.png" "$2" "$4" || fail=1
}
for s in hud_nav:"HUD NAV (fig 1-30)" hud_aim9:"HUD A/A AIM-9 STT (fig 1-69)" hud_gun:"HUD A/A GUN (fig 1-69)" \
         hud_ccip:"HUD A/G CCIP + designated target" hud_ss:"HUD AUTO ACQ super search" hud_va:"HUD AUTO ACQ vertical" hud_bst:"HUD AUTO ACQ boresight"; do
    run Cockpit/Scripts/HUD/page.lua hud "p_${s%%:*}" "${s#*:}"
done
for s in rws:"DDI RWS (fig 1-70)" tws:"DDI TWS (fig 1-72)" vs:"DDI VS (fig 1-71)" stt:"DDI STT memory" \
         warm:"DDI radar STBY" off:"DDI radar OFF"; do
    run Cockpit/Scripts/MFD/page_left.lua ddi "p_${s%%:*}" "${s#*:}"
done
run Cockpit/Scripts/MFD/page_right.lua ddi p_hsi "DDI HSI (NAV)"
run Cockpit/Scripts/MFD/page_right.lua ddi p_sms "DDI STORES (fig 1-61)"
run Cockpit/Scripts/MFD/page_right.lua ddi p_sms_mav "DDI STORES Maverick"
run Cockpit/Scripts/PANEL/page.lua panel p_panel "panel readouts"
run Cockpit/Scripts/RWR/page.lua rwr p_rwr "AN/ALR-46 - SA-11 track, MiG-29, SA-2 launch"
run Cockpit/Scripts/RWR/page.lua rwr p_rwr_test "AN/ALR-46 - SYS TEST band 2"
python3 Tools/sim/contact_sheet.py "$OUT" "$OUT/_contact_sheet.png"
[ $fail -eq 0 ] && echo "ALL PAGES FIT" || echo "SOME PAGES DO NOT FIT"
exit $fail
