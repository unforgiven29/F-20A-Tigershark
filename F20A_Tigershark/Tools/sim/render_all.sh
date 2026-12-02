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
DDI=Cockpit/Scripts/MFD/ddi_left.lua     # every DDI page; the state selects it with DDI_L_PAGE
for s in rws:"DDI radar RWS (fig 1-70)" tws:"DDI radar TWS (fig 1-72)" vs:"DDI radar VS (fig 1-71)" stt:"DDI radar STT memory" \
         warm:"DDI radar STBY" off:"DDI radar OFF" \
         ag_map:"DDI radar A/G MAP 20 nm (fig 1-81)" ag_gmti:"DDI radar A/G GMTI (fig 1-84)" \
         ag_exp:"DDI radar A/G EXP 4:1 (fig 1-82)" ag_agr:"DDI radar AGR ranging (fig 1-79)" \
         sms:"DDI STORES A/G (fig 1-61)" sms_mav:"DDI STORES Maverick" sms_entry:"DDI STORES delivery data entry (fig 1-62)" \
         sms_lgb:"DDI STORES GBU-12 (LGB)" hsd:"DDI HSD (fig 1-35)" idx:"DDI INDEX (fig 1-32)" bit:"DDI BIT (fig 1-34)" \
         ins:"DDI INS data" mav:"DDI MAV seeker (F/A-18A-style, synthetic video)"; do
    run $DDI ddi "p_${s%%:*}" "${s#*:}"
done
for s in hud_auto:"HUD A/G AUTO (fig 1-78)" hud_man:"HUD A/G manual (fig 1-80)"; do
    run Cockpit/Scripts/HUD/page.lua hud "p_${s%%:*}" "${s#*:}"
done
run Cockpit/Scripts/PANEL/page.lua panel p_panel "panel readouts"
run Cockpit/Scripts/RWR/page.lua rwr p_rwr "AN/ALR-46 - SA-11 track, MiG-29, SA-2 launch"
run Cockpit/Scripts/RWR/page.lua rwr p_rwr_test "AN/ALR-46 - SYS TEST band 2"
python3 Tools/sim/contact_sheet.py "$OUT" "$OUT/_contact_sheet.png"
[ $fail -eq 0 ] && echo "ALL PAGES FIT" || echo "SOME PAGES DO NOT FIT"
exit $fail
