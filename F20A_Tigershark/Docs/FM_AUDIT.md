# F-20A Flight Model — Audit, Parameter Inventory and Validation

Written against the *F-20A Tigershark DCS FM Research & Engineering Brief* (2 Dec 2026).
It covers the external flight model (EFM) only. Cockpit, avionics, weapons and visuals were not changed.

**Scope:** no original Northrop aerodynamic data, AEDC 16T force or moment tables, or F404 engine data
were available. The flight model is an **engineering estimate**. A few scale factors in it are fitted to the
performance figures Northrop published. It is not a reproduction of measured data, and it should not be described as "1:1".

## 1. Which flight model DCS loads (P0)

| Step | File:line | What it does |
|---|---|---|
| 1 | `entry.lua:10` | `dofile(Config/aircraft.lua)` sets `F20A_CFG` |
| 2 | `Config/aircraft.lua:7` | `use_efm = true` |
| 3 | `entry.lua:27` | `binaries = { "F20A_EFM" }` registers `bin/F20A_EFM.dll` |
| 4 | `entry.lua:69-79` | `make_flyable(aircraft_ID, ..., F20A_FM, ...)`, where `F20A_FM[2] = "F20A_EFM"`. This is the player's flight model |
| 5 | `entry.lua:74-77` | sets the moment of inertia and suspension (`Config/Suspension.lua`) |
| 6 | `F20A.lua:176` | `SFM_Data` is used **only** by AI aircraft and when `use_efm = false` |

No F-5E files or flight models are inherited (`entry.lua:1-3`). **To prove the EFM is loaded in game:**
the DLL writes `Saved Games/DCS/Logs/F20A_EFM.log` when it is configured, and Ctrl+Pause shows the line
`F-20A EFM | M ... AoA ...` (`ed_fm_debug_watch`). If neither appears, DCS is running the SFM fallback.

**Build:** `bin/F20A_EFM.dll` in this revision was cross-built on Linux with MinGW-w64 (`EFM/build_mingw.sh`) against
the public ED EFM SDK header (the version that includes `ed_fm_set_draw_args_v2`). It exports the same 40 `ed_fm_*` functions as the
earlier MSVC build and depends only on KERNEL32 and msvcrt. `EFM/build.ps1` (MSVC) still works.
`EFM/test/perf_check.exe` is a stale build.

## 2. Parameter inventory

Confidence: **H** = published figure, **M** = derived from a published figure, **L** = engineering estimate,
**F** = fitted to the Northrop performance figures.

### Geometry and mass
| Parameter | Value | File:line | Source | Conf. |
|---|---|---|---|---|
| Wing area S | 18.6 m² (200 ft²) | EFM `F20A_EFM.cpp:45`, `aircraft.lua:20` | Northrop specs | H |
| Span b | 8.13 m | `:46` | Northrop specs | H |
| MAC | 2.36 m | `:47` | estimate from planform | M |
| Empty mass | 5,089 kg | `aircraft.lua:15` | Northrop | H |
| Clean takeoff mass | 8,167 kg (18,005 lb) | `aircraft.lua:16` | Northrop | H |
| Max mass | 12,474 kg (27,500 lb) | `aircraft.lua:17` | brief says 28,000 lb, **unresolved** | M |
| Internal fuel | 2,291 kg (5,050 lb) | `aircraft.lua:18`, EFM `:55` | Northrop / Air Force Magazine | H |
| Combat weight used in tests | 7,264 kg (16,015 lb) | `perf_check.cpp` | Northrop (50 % fuel, 2 × AIM-9) | H |
| Inertia Ixx/Iyy(yaw)/Izz(pitch) | 5,500 / 62,000 / 58,000 kg·m² | `entry.lua:77`, `dyn_check.cpp` | **no source** | L |
| Fuel CG (mass-change point) | x = −0.4 m | EFM `:511` | **no source** | L |

### Aerodynamics (all tables are by Mach, `M_BP` at EFM `:74`)
| Parameter | File:line | Meaning | Conf. |
|---|---|---|---|
| `CD0_T` × `CD0_SUB/SUP_SCALE` (0.802 / 1.266) | `:77`, `:102` | zero-lift drag | L × F |
| `CLA_T` | `:80` | lift-curve slope | L |
| `K_T` × `K_SCALE/K_SUP_SCALE` (0.970 / 0.757) | `:82`, `:106` | induced-drag factor | L × F |
| `CMA_T` | `:85` | static pitch stability | L |
| `CMDE_T` | `:88` | stabilator pitch effectiveness | L |
| `CLMAX_T`, LEF/flap increments | `:91`, `cl_of_alpha` | maximum lift | L |
| `AMAX_T` | `:187` | maximum usable AoA; **above 16° is extrapolation** | L |
| Pitch damping Cmq = −7 | `:326` | | L |
| Lateral/directional: Cyβ −0.95, Clβ −0.08, Clp −0.40, Cnβ 0.13, Cnr −0.30, Cl_δa 0.085, Cn_δr 0.11 | `:323-331` | | L |
| Gear / flap / speedbrake ΔCD 0.020 / 0.035 / 0.055 | `:216` | | L |
| Ground effect | `:320` | reduction in induced drag | L |

### Propulsion (F404-GE-100)
| Parameter | Value | File:line | Source | Conf. |
|---|---|---|---|---|
| Max AB, sea-level static | 75.6 kN (17,000 lbf) | EFM `:50`, `aircraft.lua:26` | Northrop; the brief says "18,000 lbf class" (see §4) | M |
| MIL, sea-level static | 47.2 kN (~10,600 lbf) | `:51`, `aircraft.lua:25` | secondary | M |
| Lapse with Mach and altitude: TR, K_AB, K_MIL, INSTALL, RE_X | `:100-101` | Mattingly generic lapse form | L × F |
| TSFC MIL / AB | 0.81 / 1.77 lb/lbf/h | `:53-54` | typical F404 class | L |
| Spool time, idle to MIL | ~4 s | `:363` | estimate | L |

### Controls
| Parameter | File:line | Conf. |
|---|---|---|
| Stabilator +10 / −25°, 40°/s | `:276-288` | L |
| Aileron ±25° with q-schedule, rudder ±30° | `:291`, `:300` | L |
| Pitch CAS (C* law) gains KP/KI/KQ = 0 / 0.010 / 0.60 | `:103` | tuned (`dyn_check`) |
| Automatic leading-edge flap schedule (AoA 4–12°, M < 0.95) | `:310` | **L. The real schedule is in NTM 1F-20A-1 (not available)** |

## 3. Changes in this revision

1. **Validation targets now follow the brief.** The FAS secondary values (52,800 ft/min climb and 11.1°/s at M0.8/15k)
   have been replaced with the Northrop figures: 53,800 ft/min, and sustained turns of 13.1, 7.6 and 5.3°/s. The test now also
   checks acceleration from M0.9 to M1.2 at 30k, and the combat weight is 16,015 lb (it was 15,820 lb). Max Mach 2.1 and the
   54,700 ft ceiling remain in the fit as secondary targets with lower weight.
2. **Separate supersonic induced-drag scale (`K_SUP_SCALE`).** With a single scale factor, the turn points at M0.8, M0.9 and
   M1.2 could not all be matched together (errors before this change: −16 %, −22 % and −28 %).
3. **All 8 scale factors were refitted.** No coefficient *table* was edited to force a match.
4. **Bug fix in `dyn_check`.** It sent the pitch axis with the wrong sign after the in-game sign correction, so every
   "pitch step" was actually a push, and the CAS gains had been tuned against the wrong input. The CAS has now been re-checked with
   the correct sign.
5. **Engine thrust is now consistent.** The SFM/AI thrust in `aircraft.lua` was 47.3 / 76.5 kN and the EFM used 47.2 / 75.6 kN.
   Both now use the EFM values.
6. **Provenance is labelled in the code.** The EFM header states the evidence status, and the AoA limit table is marked as
   extrapolation beyond 16°.

## 4. Before and after test results

Conditions: ISA standard day, clean configuration (AIM-9 drag ignored), MAX afterburner, 16,015 lb unless stated otherwise.
Method: the trimmed point-performance code in `EFM/test/perf_check.cpp` runs the real EFM source.

| Test | Target | Before | After | After error |
|---|---:|---:|---:|---:|
| Sea-level climb, ft/min | 53,800 | 51,847 | 52,656 | −2.1 % |
| Sustained turn M0.8 / 15k, °/s | 13.1 | 11.0 | 13.09 | −0.1 % |
| Sustained turn M0.9 / 30k, °/s | 7.6 | 5.9 | 7.62 | +0.3 % |
| Sustained turn M1.2 / 30k, °/s | 5.3 | 3.8 | 5.29 | −0.1 % |
| Acceleration M0.3→0.9 @ 10k, s | 28 | 29.8 | 27.7 | −1.1 % |
| Acceleration M0.9→1.2 @ 30k, s | 28 | 37.6 | 29.7 | +6.1 % |
| Time to 40,000 ft (18,005 lb), min | 2.3 | 2.17 | 2.05 | −11 % |
| Max Mach @ 36k (secondary) | 2.1 | 2.12 | 2.14 | +1.9 % |
| Combat ceiling 500 fpm, ft (secondary) | 54,700 | 53,916 | 54,714 | 0 % |

The "Before" column is the old constants measured against the new 16,015 lb targets.
To reproduce: `perf_check` (report), `perf_check fit` (refit), and `perf_check fit --ab 18000 --mil 11000` (rating study).

**Not fitted (model outputs only):** instantaneous turn at M0.75/15k is 20.1°/s, 1 g stall speed at 13,500 lb is 109 kt clean and 99 kt with flaps,
sea-level max Mach is 1.17, and steady roll rate is about 200°/s.

**Handling (`dyn_check`, combat weight, corrected stick sign):**

| Condition | Half-stick commanded g | Settled g | Overshoot | Roll to 90° |
|---|---:|---:|---:|---:|
| 10k M0.5 | 2.45 | 2.22 | 22 % | 0.81 s |
| 10k M0.7 | 4.01 | 3.68 | 11 % | 0.68 s |
| 20k M0.9 | 4.16 | 3.87 | 3 % | 0.64 s |
| 30k M1.2 | 3.74 | 3.60 | 22 % | — |

The Dutch-roll damping ratio ζ is 0.25–0.53 from M0.35 to M2.0, which is stable in every case.

### What the fit shows (and what it cannot show)
- **The 18,000 versus 17,000 lbf question cannot be settled with these figures.** Refitting with 18,000/11,000 lbf gives the same error;
  the installation loss (INSTALL) simply drops from 0.944 to 0.896. Only the *installed* thrust is constrained.
  A GE installation deck is needed to separate the two.
- **Subsonic CD0 came out low** (scale 0.80, so CD0 ≈ 0.014, at the lower bound of the fit). TR also sits at its bound (0.98). Taken together,
  the Northrop turn and climb figures are optimistic for a 16,015 lb clean aircraft with a ~17,000 lbf engine. They may have been measured at a lower weight,
  on a non-standard day, or as manufacturer projections. **Recover the test conditions in NTM 1F-20A-1 or the Barnes SETP paper before
  treating 13.1°/s as a firm requirement.** The FAS figure of 11.1°/s matched the previous model with a more conventional CD0.
- **Time to 40,000 ft comes out 11 % fast.** The energy-state (Rutowski) method gives a lower bound on climb time, and the 16 s ground-roll
  allowance is an estimate. This target cannot be fitted honestly until the climb profile flown by Northrop is known.
- **Turn performance at 16° AoA and above, and all lateral-directional numbers, are unvalidated.**

## 5. Plots (`Docs/fm_plots/`, all model output)
`CL_alpha.png`, `CD_alpha.png`, `Cm_alpha.png` (the AoA region above the AEDC range is shaded), `thrust.png`, `turn.png` (Northrop
figures plotted as stars), and `ps_envelope.png`. To regenerate:
`plot_data <dir>` followed by `python EFM/test/plots.py <dir> Docs/fm_plots`.

## 6. Still unknown, and what would resolve it
| Unknown | Resolving document |
|---|---|
| Real CL, CD, Cm, stability and control derivatives | AEDC 16T F-5G report; Northrop aerodynamic substantiation reports |
| Test conditions behind the published performance figures | NTM 1F-20A-1 (15 Jan 1984) performance appendix; Barnes, SETP 1984, pp. 75–100 |
| Thrust rating, installation loss, TSFC, spool time | GE/Northrop F404-GE-100 installation and performance spec |
| Inertia, fuel CG travel, store CGs | Northrop mass-properties report or weight and balance data |
| Automatic manoeuvre-flap schedule, CAS gains, control deflections and rates | NTM 1F-20A-1 systems section; FCES documentation |
| High-AoA, departure and spin behaviour | F-20 flying-qualities and spin test reports |
| Two-position nose gear, takeoff/landing distance validation | NTM 1F-20A-1; the Northrop 1,475 ft takeoff conditions |
| Max weight (27,500 or 28,000 lb) | NTM 1F-20A-1 operating limits |
| Drag of stores and pylons | not modelled at all yet |

## 7. In-game test cards (not yet flown; see brief §8)
Fly each card with the rebuilt DLL and Ctrl+Pause open, and record the DCS build, the commit hash, weather and QNH, weight, fuel, stores and the results:
acceleration M0.3–0.9 at 10k and M0.9–1.2 at 30k; brake release to 40k; sustained turns at M0.8/15k, M0.9/30k and M1.2/30k;
a slow AoA sweep to 25°; roll, pitch and yaw step inputs at M0.5, M0.9 and M1.2; and takeoff and landing at 18,005 lb.

## 8. Update: NTM 1F-20A-1 (15 Jan 1984), Section I

Source: *F-20A Utility Flight Manual*, Section I only (pp 1-1 to 1-140), OCR'd from the airwar.ru scan.
**Sections II–VII and Appendix I (performance charts, operating limits) are not in that copy.**

| Item | Manual value (page) | Where in the mod |
|---|---|---|
| Engine | YF404-GE-100, 17,000 lb thrust (1-9) | EFM `T_AB_SLS`; settles the 17k/18k question |
| Takeoff gross / max takeoff | 17,890 lb / 26,544 lb (1-2) | `Config/aircraft.lua` |
| Internal fuel | 4,515 lb (4,400 usable): fwd 1,747, aft 2,768 (fig 1-12) | EFM, `aircraft.lua` (was 5,050, wrong) |
| External tanks | 275 gal CL, 260 gal each inboard; pylons feed first (fig 1-12, 1-19) | `Weapons/F20A_Weapons.lua`, EFM transfer |
| Stations | 7: five pylon + two wingtip (1-2) | `F20A.lua` Pylons |
| Flaps | LE/TE 0/0, 0/8, 12/8, 18/16, 24/20 deg; AUTO/FXD schedules (figs 1-22, 1-23) | EFM `flap_schedule`, tested by `flap_check` |
| Control authority | mech: full rudder, 50 % aileron, 60 % stabilator; rest from CAS (1-45) | EFM control laws |
| Rudder trim | ±4 deg via yaw CAS (1-48) | EFM |
| Gear | 6 s extend / 6 s retract; nose strut +13 in / +3 deg (1-37) | EFM (strut hike not modelled) |
| Speed brake | 45 deg (30 deg with CL store) (1-40) | EFM |
| Radar | APG-67(V): OFF/STBY/OPR, 2.5 min timeout, RWS/VS/TWS/AUTO ACQ/STT, 5–80 nm, 20/60/120 and 20/40/80 deg, 1/2/4 bar, PRF, VR, history, channel, DCL (1-101..1-117) | `RADAR/apg67_ctl.lua`, `Tools/sim/test_radar.lua` |
| Weapons | A/A select: gun/AUTO ACQ, AIM-9/RWS 20, missile/RWS 40; A/G mode; cage/uncage (1-91..1-93) | `Systems/weapons.lua`, `Tools/sim/test_weapons.lua` |
| Displays | HUD figs 1-30, 1-69; DDI radar fig 1-70..1-74; stores fig 1-61; monochrome green DDIs | `HUD/page.lua`, `MFD/*.lua` |

**From sources other than the manual:** AIM-7 carriage (secondary references; the flight-test manual covers only gun and AIM-9) and 280 rounds per gun. **Estimates:** the
missile launch envelopes, store drag, flap actuator rate, bar spacing, the VS velocity scale and the gun range scale.

**Offline verification:** `Tools/sim/render_all.sh` runs every HUD and DDI page through a stand-in for DCS's element and clipping rules
and checks that nothing drawn leaves the glass or the display face. It writes PNGs to `Docs/avionics_renders/`.

### 8.1 A/G and HOTAS additions
- **Stores:** AGM-65A/B/D on LAU-117 (stations 2, 3, 5, 6; secondary sources), Mk-81, Mk-20 Rockeye, LAU-61 and LAU-3 Hydra, in addition to
  the manual's Mk-82, Mk-84 and tanks. Every CLSID was checked against the DCS database dump (Quaggles/dcs-lua-datamine).
- **HOTAS (F/A-18-type stick and throttle, manual fig 1-58):**
  - Sensor control switch. In A/A, FWD = boresight, LEFT/RIGHT = super search, AFT = vertical acquisition. In A/G, FWD = HUD, LEFT/RIGHT = DDI.
  - TDC slew and depress, undesignate, A/G mode select, weapon release, cage/uncage, and the CAS reset paddle (cosmetic).
- **A/G functions:** weapon-model stepping, HUD target designation with stabilisation, and a CCIP pipper. The pipper uses a drag-free bomb solution; the rocket and
  gun solutions are a short straight-line ESTIMATE.
- **Mavericks:** launched with the weapon release button. The seeker then picks its own target, because DCS's simple weapon system exposes no Maverick slaving. **Unverified in DCS.**
- **Not yet:** AUTO (CCRP) delivery, ripple QTY/MLT/INT programs, and the A/G radar modes (MAP, GMTI, SEA).

### 8.2 Symbology pass and own APG-67 detection model
**DDI** (figs 1-63, 1-68, 1-70..1-74):
- Pushbuttons PB-1..PB-20 are placed per fig 1-63 and bindable as "Left/Right DDI PB-n".
- TWS azimuth steps are 90/40/20 (was 80). The VS closure scale is 2,400 kt (24/12/0).
- Target symbols: filed targets are squares with aspect pointers; priority 1 is a solid diamond under a bracket, with Mach and altitude; priority 2 is a hollow diamond.
- Added the antenna elevation scale, the differential altitude at the caret, and the target range caret with closing velocity.
- STT shows the antenna line with min/max range ticks, the ASE circle, steering dot, SHOOT and target KCAS. Own altitude uses thousands/hundreds digits.

**HUD** (fig 1-67):
- 17 mil gun reticle with 12 tics of 1,000 ft each and a 5,500 ft maximum-range cue.
- AIM-9 seeker field-of-view circle, ghost target locator in memory, and weapon-not-ready X.

**Radar:**
- **Source:** `avSimpleRadar` now only supplies the raw airborne objects over the full gimbal volume. Detection is our own model in `apg67_ctl.lua`.
- **Antenna:** bar-by-bar raster with a 3.7 x 5.4 deg beam. Each beam pass is one detection opportunity.
- **Detection probability:** follows the R^4 law, calibrated so the published fighter ranges (47 nm look-up, 38 nm look-down) are 50 % per frame. Measured by `Tools/sim/test_radar_model.lua`: 0.97 at 30 nm, 0.57 at 47 nm, 0.00 at 65 nm.
- **Clutter:** look-down doppler notch set by velocity reject, low-PRF main-beam clutter, and high PRF (VS) sees closing targets only.
- **Display persistence:** the B-scope keeps the last paint for one frame; TWS track files coast for three frames.
- **Limits:**
  - Target RCS is not available from DCS, so every contact is treated as a fighter.
  - The beam and scan rate, bar spacing and the VS gain are ESTIMATES.
  - The source figures are secondary aggregators: cmano-db and armedconflicts.

### 8.3 Custom radar (avLuaDevice) and the DDI pushbutton clickables
- **Radar device:** `RADAR_CTL` (an `avLuaDevice`) is the radar.
- **World data:** it comes from `Scripts/F20A_RadarExport.lua`. That script runs in DCS's Export environment, the only place world objects are readable, using `LoGetWorldObjects`, `LoGetSelfData` and `LoGetAltitude`. It sends:
  - range, the stabilised and body-frame angles, and closure;
  - the target's ground doppler and track;
  - RCS by type (ESTIMATED table);
  - a terrain-masking flag and a ground-background flag.

  Transport is `GetDevice(4):SetCommand()`, commands 4600–4640.
- **`avSimpleRadar`:** kept only as the fallback contact source and as the semi-active illuminator.
- **Tests:** `Tools/sim/test_radar_feed.lua` runs the Export script against the controller. It checks that a B-52 is seen at 70 nm while an F-16 is not, that terrain masks a target behind a ridge, and that a beaming target drops into the notch.
- **DDI pushbuttons:** clickable elements `PNT_DDI_L_PB01..20` and `PNT_DDI_R_PB01..20` animate args 1500–1519 (left) and 1520–1539 (right). They take effect once the model contains nodes with those names.

## 9. Countermeasures, AN/ALR-46 RWR, two-tank fuel system
- **Countermeasures** (`Systems/weapons.lua`, `F20A.lua`):
  - Fit: ALE-40-type dispensers, the F-5 family fit, with 30 chaff and 15 flares. This is an ASSUMPTION: no F-20 source covers the dispenser, and the NTM shows only the throttle FLARE/CHAFF switch.
  - Two dispensers, left and right; dispensing alternates between them.
  - 4 programs, each with burst quantity and interval plus salvo count and interval; values are ESTIMATES. Commands: chaff, flare, both, stop, single chaff, single flare.
- **AN/ALR-46 RWR** (`Systems/alr46.lua`, `RWR/page.lua`, Export `rwr_feed`):
  - Attribution: AN/ALR-46 is from reference works, not the NTM.
  - Inputs: DCS decides which emitters illuminate the aircraft; the true geometry is passed in.
  - Receiver model:
    - 2–18 GHz band, so VHF, UHF and L-band early-warning radars are not received.
    - Four spiral antennas at ±45° and ±135°: −3 dB at 45° and −12 dB at 90° off boresight, plus elevation roll-off. The fuselage shadows the lower hemisphere.
    - Bearing by amplitude comparison, with noise that grows as the signal weakens and a per-emitter airframe bias. Measured: 9° RMS of noise in the wing plane plus about 7° of bias; 32° at 45° elevation.
    - Blind zones above about 60° and steeply below.
    - 16-emitter limit, 1 s identification delay, threat library with "U" for unknowns, 4 s age-out.
  - Display: radius shows lethality, not range; the top threat gets a priority diamond; LOCK; LAUNCH flashes.
  - Scope connectors: `PNT_RWR_*` (added to `build_native_cockpit.py`). The position is an ESTIMATE.
  - ESTIMATES: antenna pattern, sensitivity, DF noise, ERP table and threat lethality.
  - Tests: `Tools/sim/test_rwr.lua`.
- **Fuel** (EFM, NTM p 1-19 and fig 1-12):
  - Tanks: forward 1,747 lb and aft 2,768 lb.
  - AUTO feed: the first 1,500 lb from the aft tank, then both tanks down to 150 lb aft, then the aft valve closes. FWD and AFT low-level caution logic.
  - In AUTO the aft reserve is trapped and the engine flames out unless MANUAL aft feed is selected, as the manual warns.
  - Burn is reported at the tank stations, so the CG moves. The tank stations are ESTIMATES.
  - Tests: `EFM/test/fuel_check.cpp`.

## 10. ALR-46 after the Heatblur documentation, electrics and hydraulics, failures, RWR audio
**ALR-46.** Rebuilt from Heatblur's public F-4E ALR-46 documentation (f4.manuals.heatblur.se), on top of the receiver physics in §9.
- **Display:**
  - Ring position comes from the estimated range: received power against catalogued output, with an error. Inside the middle ring means within engagement range.
  - OPEN shows 16 symbols; PRIORITY shows the 5 most dangerous.
  - S symbols appear only in SEARCH. U appears only after UNKNOWN is pressed; the button flashes while an unknown is present. U symbols carry band dots.
  - HANDOFF: hold to cycle the diamond, release to latch it, momentary press to return to the floating diamond.
  - LOW ALT changes altitude-based priority. TGT SEP spreads overlapping symbols for 3 s.
  - Symbol set: digits, A with dots, H, slashed P, R, S, flat triangle for AWACS, triangle for modern fighters, double triangle for older fighters, a missile symbol, U with band dots, and the sea-file symbols.
- **Launch and activity:** recognised uplinks (SA-2, SA-3, SA-15, active missiles) light MISSILE LAUNCH; other guidance lights ACTIVITY. Both put a circle round the emitter.
- **System behaviour:**
  - Three excess-noise strobes for the low, mid and high bands.
  - 9 s power-up test, and an automatic restart 15 s after power returns.
  - SYS TEST shows the 1/2/3 band pattern with the 225° position in a diamond.
  - Threat files: LAND, SEA and TRAINING, selected with SYS TEST plus TGT SEP or UNKNOWN.
- **Audio** (`Sounds/`, generated by `Tools/audio/make_rwr_sounds.py`):
  - New guy: 3 beeps in 1.5 s at the diamond emitter's PRF.
  - Launch: about 7 beeps of a 1 kHz tone in 1.5 s, once per launch.
  - Handoff: a steady pulse-train tone at the latched emitter's PRF.
  - PRF audio is a synthetic detected-pulse train, pitched per emitter.
- **ESTIMATES:** ERP, PRF, engagement ranges and ceilings, the antenna pattern, and the RWR bus assignment.

**Electrics and hydraulics** (`EFM/src/F20A_Systems.h`, NTM pp 1-26..1-36):
- **AC power:** 40 kVA main generator on line at 58 % rpm; 5 kVA backup generator (61 %) powering AC bus 2 when the main is off.
- **DC power:** two transformer-rectifiers fed from AC bus 2.
- **Emergency power:** the main battery carries the essential DC bus; the static inverter powers essential AC in flight when both generators are off.
- **Hydraulics:** flight control and utility systems at 3,000 psi, with an accumulator. The emergency pump starts automatically below 20 % rpm, powered by the hydraulic battery.
- **Effects:**
  - With hydraulic power lost, actuator rate drops; a single system means reduced rate and no pitch CAS.
  - Roll and yaw CAS, gear, speed brake, brakes and nosewheel steering are on the utility system. Without it the gear needs about 20 s of alternate extension.
  - The radar needs AC bus 1 and the main DC bus (manual p 1-101).
- **Cockpit link:** caution lights and pressures are exported to the cockpit through draw args 1600–1626.
- **Failures:** 19 Mission Editor failures (`F20A.lua` `Failures`), combat-damage mapping, and repair. Tests: `EFM/test/systems_check.cpp`.

**Renders:** 3x supersampled, phosphor glow, DDI and RWR bezels, HUD combiner glass, and a contact sheet (`Docs/avionics_renders/_contact_sheet.png`).
