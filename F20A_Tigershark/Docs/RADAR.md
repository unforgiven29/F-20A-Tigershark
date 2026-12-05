# F-20A Radar System: How It Works

This document explains how the F-20A's radar is built: which files do what, how the data flows
between them, and how a missile gets its target. It describes the code as it is now.
Items marked **(ESTIMATE)** are values chosen without real APG-67 or DCS data.

---

## 1. The big picture

DCS does not give us a usable radar, so the module splits the job in two:

| Part | File | Runs as | Does |
|---|---|---|---|
| Radar model (APG-67) | `Cockpit/Scripts/RADAR/apg67_ctl.lua` | Lua device | Modes, scan, detection, tracking, TWS, HUD and DDI outputs |
| Antenna and missile link | `Cockpit/Scripts/RADAR/apg67.lua` | `avSimpleRadar` (DCS C++) | Power, scan zone, cursor, and the **one lock DCS uses to guide missiles** |
| World feed | `Scripts/F20A_RadarExport.lua` | Export script | Sends the real positions of aircraft to the cockpit |
| Missile stations | `Cockpit/Scripts/Systems/weapons.lua` | `avSimpleWeaponSystem` Lua | Station selection, launch checks, the TWS shot |
| Radar displays | `Cockpit/Scripts/MFD/*`, `Cockpit/Scripts/HUD/page.lua` | Cockpit | Draws the radar, HUD target box and seeker cue |

The key point: **the Lua radar model decides what the APG-67 sees and tracks. DCS's radar only
does one thing for us: it holds a lock on one target so DCS can guide the missile.**

```
  Export (F20A_RadarExport.lua)
        |  real aircraft positions, body-frame angles
        v
  apg67_ctl.lua  -- Lua APG-67 model: detection, tracks, modes
        |   |   \__ HUD / DDI / MFD outputs (HUD_TD_X/Y, RDR_*, ...)
        |   \______ WPN_* / RDR_* params --> weapons.lua (launch checks, TWS shot)
        |
        +-- cursor slew + lock commands --> avSimpleRadar (apg67.lua, DCS C++)
                                                 |
                                       DCS lock on one target
                                                 |
                                       missile guidance (AIM-7 / AIM-120)
```

---

## 2. Radar power and warm-up

- **Power selector:** OFF / STBY / OPR (`RDR_POWER_CYCLE`). The legacy toggle goes straight
  to OPR.
- **Warm-up:** 150 s (`WARMUP_S`, from the NTM "approximately 2-1/2 minutes"). The counter
  runs only while bus power is present and the radar is OPR.
- **Weight on wheels:** the radar doesn't radiate on the ground (`st.on_ground`).
- **Air-hot spawn:** starting airborne sets the radar to OPR with the warm-up already done.
- **Power loss:** the warm-up restarts from zero.
- **Output:** `APG67_POWER` is 1 only when the radar is radiating (OPR, warm, airborne,
  powered). `apg67.lua` passes that to DCS with `set_power`, so the DCS radar is on exactly when
  the APG-67 is.

---

## 3. Modes

| Mode | Code | Meaning |
|---|---|---|
| OFF / STBY | 1 | Not radiating (also used while warming up) |
| RWS | 2 | Range While Scan: a sector is scanned and contacts are shown |
| VS | 3 | Velocity Search: looks for targets by closing speed |
| TWS | 4 | Track While Scan: tracks several targets; one is the priority (P1) |
| STT | 5 | Single Target Track: one lock; the missile can guide |
| AACQ | 6 / 7 / 8 | Air-to-air acquisition submodes: SS, VA, BST |

These codes are written to `RDR_MODE`, which the weapons script and the displays read.

Mode changes come from the radar buttons (`PB-4` cycles RWS, VS and TWS) and from locking a
target (STT).

**TWS is our model only.** DCS's `avSimpleRadar` doesn't do TWS. The TWS track file, the
priority selection, and the priority-1 display are all in `apg67_ctl.lua`.

---

## 4. The scan and detection

- **Antenna:** the scan centre (`st.scan_center`, azimuth) and elevation (`st.elev`) are sent to
  DCS as the scan-zone origin (`SCAN_ZONE_ORIGIN_*`). Elevation is limited to ±60°.
- **Elevation control:** manual antenna elevation changes at about 30°/s (**ESTIMATE**). In STT,
  or while a TWS shot is locking, the antenna moves to the target's elevation (rate-limited).
- **Bars:** the scan is 1, 2 or 4 bars (`st.bar`). Each bar has its own elevation, and the
  displayed bar follows the antenna.
- **Azimuth scan:** the scan sweeps the selected width (`PB-19`, the scan width, with the centre
  following the sweep).
- **Detection:** each contact is checked against a radar equation:
  - the target's radar cross section (RCS), by aspect,
  - the range, and the antenna's gain at its angle off the beam,
  - a clutter notch for low-altitude targets,
  - terrain masking.
  Looking down over the ground (look-down) is handled separately.
- **Probability:** detection is probabilistic per dwell, so a contact can drop in and out.

**Limits for the native radar** (`apg67.lua`):
- scan zone volume 120° az and 120° el (the gimbal),
- tracking limits ±60° az and ±60° el,
- `TDC_range_carret_size` 6000 m (the cursor's range window for locking; 0 meant the lock needed an
  exact range),
- max instrumented distance 148 km (80 nm).

---

## 5. Tracks and the priority target

- **Contacts:** each detection is a contact with range, azimuth and elevation, closing speed,
  radial speed and heading. Heading is taken from the track.
- **Track file (TWS):** contacts are matched between scans to build tracks. The track keeps
  its last position, and its velocity is used to predict where it is next.
- **Priority target (P1):** in TWS, the closest or most threatening track is the priority. The
  `PB-13` button resets it. P1 range and velocity are output for the weapons script
  (`RDR_P1_RNG`, `RDR_P1_V`).
- **Track loss:** a track that isn't seen for a while is coasted (its position is predicted)
  until it's dropped.

---

## 6. The lock and missile guidance

This is the part that matters for AIM-7 and AIM-120. DCS only guides a semi-active or
datalinked missile from **its own radar lock**, so the Lua model has to put DCS's radar on the
target:

1. **Cursor:** DCS's cursor is slewed to the target by its azimuth and range
   (`native_servo`). The cursor moves with left, right, up, down and stop commands, one press at a
   time, re-sent every 0.25 s while off target.
2. **Lock command:** when the cursor is inside its window (±3° in azimuth, and a range window
   of max(2.5 km, 10% of the range)), the lock is pressed. The lock is the DCS commands
   **509 (press) and 510 (release)**, which are the Target Lock key's start and finish.
3. **Elevation band:** DCS only forms a track when the cursor sits inside its elevation-at-range
   band. Each frame the band is set to the antenna elevation ±20° (**ESTIMATE**), at the cursor
   range (`RADAR_TDC_ELEVATION_AT_RANGE_UPPER/LOWER`).
4. **DCS lock confirmed:** the lock is confirmed when `RADAR_MODE` is 3 (STT). `RADAR_STT_RANGE` is
   not used as the flag: it keeps its last value after DCS drops the track. The AIM-7 gate (`weapons.lua`) checks this before it will launch.
5. **Holding the lock:** the lock stays while the missile flies (`sarh_hold`, 60 s
   **ESTIMATE**). It isn't released while a missile is in flight.

**AIM-7 (semi-active):** needs STT. The launch is refused unless DCS reports the lock (NO TRK
otherwise). The missile guides on DCS's lock until it hits.

**AIM-120 (active, TWS):** the TWS shot works like this:
1. The trigger, in TWS with a priority target, sets `WPN_TWS_REQ`.
2. The radar starts a TWS shot on P1 (`tws_shot`), which slews DCS's cursor onto P1 and presses
   the lock. The shot waits up to 30 s (**ESTIMATE**; the cursor slews about 2 km/s from a standstill, so a 20 nm target takes about 11 s) for DCS's lock.
3. Once DCS holds the lock on P1, the missile is launched (`WPN_SARH_N` counts launches).
4. The lock is kept as a **mid-course datalink** until the missile goes active. The time to
   active is estimated from the launch range (missile ~850 m/s, active ~10 nm,
   40 s cap). With several missiles in the air, the lock is shared among them.
4a. While DCS holds the lock, the cursor keeps slewing onto the Lua track (the lock is dropped by avSimpleRadar when the target leaves its TDC gate). Before, the cursor stopped once locked.
5. Once the launch is counted, the 60 s semi-active hold is cleared for this shot: the datalink (step 4) alone governs the release, so the lock drops when the datalink ends.
6. If the lock never forms, the shot is refused with NO TRK.

---

## 7. What the radar sends out

The radar writes parameters that the rest of the cockpit reads. The main ones:

| Parameter | Meaning |
|---|---|
| `RDR_MODE` | Current mode code (section 3) |
| `RDR_STT_V`, `RDR_STT_RNG`, `RDR_STT_AZ`, `RDR_STT_EL` | The Lua STT track (for the STT displays) |
| `RADAR_STT_RANGE`, `RADAR_STT_AZIMUTH`, `RADAR_STT_ELEVATION` | DCS's lock (read-only from our side) |
| `RADAR_TDC_RANGE`, `RADAR_TDC_AZIMUTH` | DCS's cursor position |
| `HUD_TD_X`, `HUD_TD_Y`, `HUD_TD_V` | HUD target box position (mrad from boresight) |
| `RDR_P1_RNG`, `RDR_P1_V` | Priority-1 track range and valid flag |
| `RDR_DATALINK` | Number of missiles on datalink |
| `WS_IR_MISSILE_SEEKER_DESIRED_*` | Where the AIM-9 seeker is commanded to point |
| `APG67_POWER` | Radar radiating (passed to `apg67.lua`) |

---

## 8. The HUD target box

- The box is drawn at the target's angle from boresight, in milliradians.
- The angles come from the export's **body-frame** calculation (heading, pitch and bank
  applied). If the export has no body-frame angles for a target, the antenna angles are used
  instead, and those ignore bank.
- The box is **open corners in TWS** (a track, not a lock) and **closed in STT** (a locked
  target).
- A diagnostic line in the radar status log (`HUDBOX ...`) shows the box position and the
  track's antenna and body angles, to check the alignment.

---

## 9. Where to look when something is wrong

| Symptom | Check |
|---|---|
| Radar won't turn on | `power=` and `warm=` in `F20A.RADAR` lines; the power selector; weight on wheels |
| No contacts | `feed objs=` (export working?), `detected=`, `list=` |
| Lock won't form | `aligned=` (cursor on target?), `pending=`, `stt_rng=` (DCS lock), `elev=` (antenna at target elevation?) |
| Lock forms but missile won't launch | `trigger AAM` line: `RADAR_MODE` should be 3 for AIM-7 (`RADAR_STT_RANGE` is stale after a drop; ignore it) |
| AIM-120 TWS shot gives NO TRK | `RADAR_STT_RANGE` after the trigger; cursor range against `want_r` |
| HUD box in the wrong place | `HUDBOX` line: compare `x`/`y` with `lockazb`/`lockelb` |

The status line is written by `apg67_ctl.lua` (search for `DCS radar:`). The trigger line is
written by `weapons.lua` (search for `trigger AAM`).

---

## 10. Known gaps

- The cursor slews slowly at long range. A distant target can take longer than the TWS wait to
  reach.
- The elevation band (±20°) and the lock window values are estimates.
- The lock's hold time (60 s) and the TWS shot wait (30 s) are estimates.
- The avSimpleRadar reference (`modding.caffeinesimulations.com`) states that TWS is not
  available on that device, so TWS is modelled in Lua only.
- The stock DCS radar lock command set is only partly documented. The 509/510 pair is taken from
  the stock radar example.
