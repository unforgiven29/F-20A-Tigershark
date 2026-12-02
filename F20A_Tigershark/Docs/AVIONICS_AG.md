# F-20A air-to-ground system, DDI pages and new stores

Source: NTM 1F-20A-1 (15 Jan 1984), pp 1-55..1-60, 1-90..1-133, figs 1-32..1-35, 1-61, 1-62, 1-65, 1-66, 1-75..1-84.
Offline tests: `lua5.1 Tools/sim/test_ag.lua` (A/G radar + weapons + DDI pages together), `test_weapons.lua`.
Previews: `bash Tools/sim/render_all.sh` -> `Docs/avionics_renders/` (symbology only, plain surround — not the cockpit).

## DDI pages (Systems/ddi.lua, MFD/ddi_left.lua / ddi_right.lua, MFD/pg_*.lua)

| Display | Where it comes from | Notes |
|---|---|---|
| Index (IDX) | fig 1-32 | PB-3 HSI, PB-4 STRS, PB-5 RDR, PB-7 BIT, PB-11 INS. HUD/CNI/IFF/COM/WPT/TCN/U1 legends drawn, not simulated (no DEP/CNI model). |
| Radar | figs 1-63..1-74 (A/A), 1-65/66, 1-76, 1-79, 1-81..1-84 (A/G) | Right DDI by default ("the right DDI is normally used for the radar display", p 1-108). |
| HSD | p 1-59, fig 1-35 | Mission-route waypoints (or HOME), bearing pointer, direct steering arrow, range scale, heading marker, time to go. TACAN/ADF not simulated. |
| STORES | figs 1-61, 1-62 | Priority 1/2/3 weapons (PB-6/7/8), GUN, programs, delivery data, data entry, HG, laser code, Harpoon mode. |
| BIT | fig 1-34 | Continuous BIT from the power buses and EFM failures: NO RSPNS / NO GO; IDX boxed on every display when a fault exists. |
| INS | index PB-11 | Present position, true heading, track, ground speed, wind. |

* PB-18 IDX on any display returns to the index.
* The stores display appears automatically on the left DDI when a mode is selected, a weapon is released, the trigger is
  pressed or cage/uncage is pressed in A/G; the HSD returns 4 s after the last action (p 1-96).
* All DDI pushbuttons (clickables and bindings) go to `devices.DDI`, which forwards them to the device that owns the page shown.

## A/G radar (RADAR/apg67_ag.lua)

* **MAP:** real-beam PPI with 30/60-degree radials and range arcs. Range 5–80 nm, scan 20/60/120°, video gain on PB-1/2.
* **SEA:** sea-state returns filtered out; land and ships remain.
* **GMTI:** moving ground targets of 5 kt or more, all the same size. TRK is boxed automatically; INTL overlays the MAP picture; scan 20/60/90°.
* **SEA2:** the same for moving ships.
* **MTT:** designating a mover with TRK boxed locks it. If the track is lost the radar predicts for 4 s, then runs a re-acquisition search, then returns to GMTI or SEA2.
* **EXP:** 4:1 expansion on the target marker, up to 30° by a quarter of the range. Available at 10–80 nm, with a 2–8 s delay.
* **DBS:** 40:1 azimuth sharpening more than 15° off track, real beam inside 15°. The patch is 5 / 2.5 / 1.25 nm, depending on range.
* **FRZ / ERS:** freezes the picture with an own-aircraft symbol; ERS erases it.
* **AGR:** after a HUD designation the radar ranges along the designator line of sight and shows RNG (ft), AZ and ELV.
* **Video model:**
  * Uses DCS terrain: height, surface type and line-of-sight shadowing.
  * Brightness comes from the incidence angle on the local slope, normalised for range (STC). Each display cell shows the strongest return within it (peak detect).
  * Real-beam smear across a 3.4° beam (ESTIMATE).
  * Vehicles and ships come from the Export feed (commands 4650–4669).
* Optimum antenna elevation symbol and the antenna caret are shown (p 1-102).

## Weapons delivery (Systems/weapons.lua)

* **CCIP:**
  * Bombs: drag-integrated trajectory (ballistic coefficients in `Systems/stores_catalog.lua`, ESTIMATES), with wind and terrain height at impact.
  * Guns and rockets: straight line with gravity drop, plus the 5,500 / 6,500 ft maximum-range cues.
  * Displayed impact line (DIL) to the FPV. The reticle flashes after the last release.
* **AUTO** (p 1-124), selected by designating a target in CCIP:
  * Azimuth steering line and steering diamond on the heading scale.
  * Release cue on the ASL: 3° above the FPV at 15 s to go, moving down from 3 s.
  * SEC and TGT readouts.
  * Release at zero time to go while the release button is held.
  * Offline check: released 2,746 m before the target from 1,000 m at 200 m/s; independent drag integration gives 2,761 m.
* **MAN:** depressed reticle set by the program's DR mils (fig 1-80).
* **Programs:** three per weapon model. PGM selects; DATA enters MD, FZ, QTY, MLT and INT; DR+ and DR- set the depression. The first release happens on the button, the rest follow at the INT spacing.
* **Pullup cue / breakaway X:**
  * Cue sits 3° below the FPV and rises as the margin for a 4 g pull after 2 s shrinks.
  * The X flashes when the cue reaches the FPV.
  * 500 ft minimum clearance (ESTIMATE).

## New stores

* **GBU-10 / -12 / -16:** the F-20 has no laser designator. They need JTAC or buddy lasing on code 1688 (DCS default); the stores display shows CODE 1688. Delivered with CCIP or AUTO like a GP bomb.
* **AGM-84D Harpoon — WHAT-IF:** not in the 1984 manual or any F-20 integration record. Inboard and centreline stations; BOL/RBL on stores PB-15; HUD shows range to the designated target and IN RNG (3–67 nm). After launch, DCS's own missile logic flies it.

## Verify in game (cannot be tested offline)

* **Heading:** `sensor_data.getHeading()` sign. `HDG_CCW` in `Systems/geo.lua` is the single switch; if the HSD, HUD or radar is mirrored, flip it.
* **Cockpit Lua functions:**
  * `require('terrain')` names: `GetHeight`, `GetSurfaceType`, `isVisible`. Without them the map is flat and empty.
  * `get_mission_route()` (waypoints) and `lo_to_geo_coords()` (INS position).
  * `GetDevice(id):SetCommand()` between cockpit devices.
* **Performance:** an A/G radar page has about 2,300 video elements.
