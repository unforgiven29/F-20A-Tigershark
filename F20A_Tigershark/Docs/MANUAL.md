# F-20A Tigershark: Pilot's Quick Manual

![Northrop F-20A Tigershark](../F20A.png)

This is a short guide to flying the F-20A Tigershark module in DCS World: the basic operating
procedures, the controls the module uses, and some background on the aircraft. It covers the
module as it is now. Some features are still in progress (see the end).

---

## 1. Background

The **Northrop F-20A Tigershark** was a single-seat, single-engine lightweight fighter. Northrop
developed it in the early 1980s from its F-5E, as a private venture aimed at export customers
who wanted a capable fighter without the cost of the F-16 or F/A-18.

- **Engine:** one General Electric F404-GE-100, about 47 kN dry and 76.5 kN with afterburner.
- **Layout:** a shark-style nose, side intakes, enlarged leading-edge root extensions (LERX),
  and a single nozzle. The wing and fuselage share much of the F-5 family's design.
- **Radar:** the AN/APG-67 pulse-Doppler radar, a modern radar for its class.
- **Fate:** three prototypes flew. The type never entered production. The F-16 won the
  competition for the lightweight fighter role and the F-20 was not adopted.

This DCS module is a community build. It is standalone (no other DCS module is needed) and
includes its own external model, cockpit with HUD and instruments, and a custom flight model.

---

## 2. Before you fly

- **Install:** extract the `F20A_Tigershark` folder to
  `%USERPROFILE%\Saved Games\DCS\Mods\aircraft\`.
- **Missions:** the module adds these Instant Action entries on the Caucasus map:
  - **BVR AIM-120**: BVR intercept with AIM-120C missiles and AIM-9L tips.
  - **BVR AIM-7**: the same intercept with AIM-7M missiles on the outboard pylons.
  - **Formation Flight**: one AI wingman joins after 8 seconds.
  - **Dynamic Spawn Range**: F10 menu to add or remove wingmen and adversaries.
  - **Maverick Strike**: an air-to-ground range with AGM-65D missiles.
- **Loadout:** the BVR missions start with 2 x AIM-9L on the wingtips, two outboard missile
  stations loaded with AIM-120C or AIM-7M, a 275 gal centreline tank, flares, chaff and guns.

---

## 3. Basic start-up

1. **Battery and generators:** turn the main battery ON, then the main generator to MAIN.
   The backup generator is for when the main one fails.
2. **Hydraulics:** turn the emergency hydraulic battery ON if you need the backup system.
3. **Fuel:** check the fuel feed. The aft tank can be switched to MANUAL.
4. **Radar:** set the RDR power switch to **STBY**, then **OPR**. The radar needs about
   **2.5 minutes to warm up** before it radiates. It stays off while the aircraft is on the
   ground.
5. **Master arm:** leave it at **SAFE** until you're ready to shoot.
6. **Engine:** start normally. The F404 spools up, and afterburner is available once it reaches
   full power.

---

## 4. Flight basics

- **Engine and speed:** the aircraft has a combat ceiling of about 54,700 ft and a top speed of
  about Mach 2.0.
- **Flight controls:** the aircraft has a pitch damper and yaw damper. There are ailerons,
  stabilators, a rudder, flaps and speedbrakes. If pitch feels reversed in your setup, see the
  developer notes in the repository.
- **Landing gear and flaps:** lower the gear on approach and select flaps as needed. The gear
  can jam; watch the gear lights.
- **Nosewheel steering and brakes:** these work on the ground.
- **Canopy:** open or close it with the canopy command.

---

## 5. Cockpit controls (common ones)

| Control | What it does |
|---|---|
| Main generator (MAIN / OFF / RESET) | Main electrical power |
| Backup generator (BACKUP / OFF) | Backup electrical power |
| Main battery (OFF / ON / ORIDE) | Battery power |
| Emergency hydraulic battery (OFF / ON / ORIDE) | Backup hydraulics |
| Fuel feed MANUAL (aft tank) | Switch between auto and manual feed for the aft tank |
| Master arm (SAFE / ARM) | Must be ARM before any weapon can fire |
| Emergency jettison | Drops the stores on the pylons |

The flight controls and throttle use the normal DCS axes and keys. The module's bindings are in
`Input/f20a_bindings.lua`.

---

## 6. Radar (APG-67)

The radar is the module's main sensor. It works in three search modes and a track mode:

| Mode | What it's for |
|---|---|
| **RWS** (Range While Scan) | Scans a sector and shows contacts across it |
| **TWS** (Track While Scan) | Tracks several targets at once; you pick a priority target |
| **VS** (Velocity Search) | Looks for targets by closing speed, to see fast movers |
| **STT** (Single Target Track) | Locks one target. Required for semi-active missiles (AIM-7) |

**Controls:**
- **Power:** OFF / STBY / OPR (see section 3).
- **Mode buttons:** RWS, TWS and VS, selected from the left DDI radar pushbuttons.
- **Antenna elevation:** raise or lower the scan with the antenna elevation keys.
- **TDC:** the Target Designator Cursor. Slew it to a contact and lock it.
- **Range and bars:** set the radar range, and choose the number of bars (1, 2 or 4) to change
  the scan height.

![Radar display in TWS](avionics_renders/tws.png)
![Radar display in STT](avionics_renders/stt.png)

**Indications:**
- **TWS:** the target box is drawn as open corners. This means the target is tracked, but the
  radar isn't locked on it.
- **STT:** the target box closes. The radar holds the lock, and the missile can guide.

> Note: the radar, the lock logic and the missile guidance are still being developed. See the
> current status at the end of this manual.

---

## 7. Weapons

**Air-to-air:**
- **AIM-9L (Sidewinder):** heat-seeking, short range. Mounted on the wingtips.
  - **Cage / uncage:** the seeker is caged (boresight) by default. Uncage it to let the seeker
    track a heat source. In STT, a caged seeker slaves to the radar's target.
  - **Growl:** an AIM-9 selected in A/A plays a search growl. A steady tone means the seeker has a
    lock.
- **AIM-7M (Sparrow):** semi-active radar missile. Needs an STT lock until it hits.
- **AIM-120C (AMRAAM):** active radar missile. It can launch from TWS on the priority target
  and then flies with a datalink until its own radar takes over.
- **Gun:** the internal gun. Select it in A/A to use it.

![AIM-9 HUD cue](avionics_renders/hud_aim9.png)

**Weapon selection:**
- **Weapon select hat:** FORWARD selects the AIM-7 or AIM-120 (missile), DOWN selects AIM-9, AFT
  selects the gun.
- **Weapons step (STP):** cycles through the stations.
- **Trigger:** launches the selected weapon when master arm is ARM and conditions are met.
- **Master arm:** must be ARM. Keep it on SAFE otherwise.

**Air-to-ground:** the module has A/G weapons, including Mk-82 and Mk-84 bombs, LGBs (GBU-10,
-12, -24), AGM-65 Maverick and rocket pods. Use the A/G mode select to change modes.

---

## 8. Countermeasures

- **Chaff and flare:** the FLARE/CHAFF switch selects chaff, flare, or both.
- **Program select:** choose one of four countermeasure programs.
- **Single chaff / single flare:** release one piece on command.
- **Stop program:** ends the current program.
- **RWR (ALR-46):** shows the threats around you. The RWR handoff cycles the threat diamond.

---

## 9. Emergencies

- **Emergency jettison:** drops the stores on the pylons. Use it to lose weight or get rid of
  stores fast.
- **Generator failure:** switch to the backup generator.
- **Hydraulics failure:** use the emergency hydraulic battery.

---

## 10. Current status

The module is still being developed. Things that work and things still in progress:

- **Works:** the flight model, cockpit and HUD, the radar scan and modes, weapon selection,
  stores and loadouts, countermeasures, the RWR, and the Instant Action missions.
- **In progress:** AIM-7 and AIM-120 guidance (the radar's lock with DCS's missile guidance),
  the AIM-9 seeker and growl, the HUD target box alignment, and the AIM-120 TWS shot.

Check the repository's changelog and `Docs/TEST_STATUS_*` files for what has been tested.

---

## Credits and sources

- Northrop F-20 Tigershark: the original aircraft and the design references used by this module.
- DCS World and Eagle Dynamics: the simulator and its radar and missile systems.
- Community contributors: the module code, models, and documentation in this repository.
