"""Rebuild the F-20A missions (Missions/QuickStart/*.miz, Missions/Single/*.miz) in place.
The spawn script lives in Missions/src/F20A_DynamicSpawns.lua and is loaded by a MISSION START -> DO SCRIPT
trigger (not initScript, which runs before the scripting environment is ready). Also fixes the client unit
(western callsign table, AIM-9P loadout, countermeasures, gun). Run from the module root:
    python3 Tools/build_missions.py
"""
import io, re, sys, zipfile

SCRIPT = open("Missions/src/F20A_DynamicSpawns.lua", encoding="utf-8").read()
FORMATION_TAIL = """
-- Formation-flight variant: an F-20A wingman joins after 8 seconds.
timer.scheduleFunction(function() F20A_spawnF20One(); return nil end, nil, timer.getTime() + 8)
"""
DOGFIGHT_TAIL = """
-- Dynamic Spawn Range / Test: two armed Su-27s are already airborne 10 seconds after start and attack the player.
timer.scheduleFunction(function() local ok, err = pcall(spawnFlankerPair); if not ok then env.info("F20A start Su-27 error: " .. tostring(err)) end; return nil end, nil, timer.getTime() + 10)
"""
MISSIONS = {
    "Missions/QuickStart/F-20A - Caucasus - Free Flight.miz": None,
    "Missions/QuickStart/F-20A - Caucasus - Formation Flight.miz": SCRIPT + FORMATION_TAIL,
    "Missions/QuickStart/F-20A - Caucasus - Dynamic Spawn Range.miz": SCRIPT + DOGFIGHT_TAIL,
    "Missions/Single/F-20A Dynamic Spawn Test.miz": SCRIPT + DOGFIGHT_TAIL,
    # A/G: Maverick strike range (built from the Free Flight mission; own script and Maverick payload below)
    # BVR pair (Instant Action): AIM-120C or AIM-7M on the outboard pylons, AIM-9L tips; red Su-27 pairs at BVR range
    "Missions/QuickStart/F-20A - Caucasus - BVR AIM-120.miz": SCRIPT + DOGFIGHT_TAIL,
    "Missions/QuickStart/F-20A - Caucasus - BVR AIM-7.miz": SCRIPT + DOGFIGHT_TAIL,
    # Dumb range: red MiG-29S pairs in weapon hold / alarm green (never fire back); BVR loadout for practice
    "Missions/QuickStart/F-20A - Caucasus - Dumb Range.miz": open("Missions/src/F20A_DumbRange.lua", encoding="utf-8").read(),
    # A/G: Maverick strike range (built from the Free Flight mission; own script and Maverick payload below)
    "Missions/QuickStart/F-20A - Caucasus - Maverick Strike.miz": open("Missions/src/F20A_MaverickRange.lua", encoding="utf-8").read(),
}
TEMPLATE = {"Missions/QuickStart/F-20A - Caucasus - Dumb Range.miz": "Missions/QuickStart/F-20A - Caucasus - Free Flight.miz",
            "Missions/QuickStart/F-20A - Caucasus - Maverick Strike.miz": "Missions/QuickStart/F-20A - Caucasus - Free Flight.miz",
            "Missions/QuickStart/F-20A - Caucasus - BVR AIM-120.miz": "Missions/QuickStart/F-20A - Caucasus - Free Flight.miz",
            "Missions/QuickStart/F-20A - Caucasus - BVR AIM-7.miz": "Missions/QuickStart/F-20A - Caucasus - Free Flight.miz"}
MAV_PAYLOAD = """["payload"] = {
                                ["pylons"] = {
                                    [1] = { ["CLSID"] = "{9BFD8C90-F7AE-4e90-833B-BFD0CED0E536}" },
                                    [2] = { ["CLSID"] = "{444BA8AE-82A7-4345-842E-76154EFCCA46}" },
                                    [3] = { ["CLSID"] = "{444BA8AE-82A7-4345-842E-76154EFCCA46}" },
                                    [4] = { ["CLSID"] = "{0395076D-2F77-4420-9D33-087A4398130B}" },
                                    [5] = { ["CLSID"] = "{444BA8AE-82A7-4345-842E-76154EFCCA46}" },
                                    [6] = { ["CLSID"] = "{444BA8AE-82A7-4345-842E-76154EFCCA46}" },
                                    [7] = { ["CLSID"] = "{9BFD8C90-F7AE-4e90-833B-BFD0CED0E536}" },
                                },
                                ["fuel"] = 2048,
                                ["flare"] = 15,
                                ["chaff"] = 30,
                                ["gun"] = 100,
                            },"""
# BVR (Dynamic Spawn Range / Test): AIM-9L on the tips, AIM-120C single rack on the outboard pylons, CL 275 gal
# (Northrop stores chart: growth BVR missile tips / outboard, Sidewinder tips / outboard)
BVR_PAYLOAD = """["payload"] = {
                                ["pylons"] = {
                                    [1] = { ["CLSID"] = "{AIM-9L}" },
                                    [2] = { ["CLSID"] = "{40EF17B7-F508-45de-8566-6FFECC0C1AB8}" },
                                    [4] = { ["CLSID"] = "{0395076D-2F77-4420-9D33-087A4398130B}" },
                                    [6] = { ["CLSID"] = "{40EF17B7-F508-45de-8566-6FFECC0C1AB8}" },
                                    [7] = { ["CLSID"] = "{AIM-9L}" },
                                },
                                ["fuel"] = 2048,
                                ["flare"] = 15,
                                ["chaff"] = 30,
                                ["gun"] = 100,
                            },"""
BVR7_PAYLOAD = """["payload"] = {
                                ["pylons"] = {
                                    [1] = { ["CLSID"] = "{AIM-9L}" },
                                    [2] = { ["CLSID"] = "{LAU-115 - AIM-7M}" },
                                    [4] = { ["CLSID"] = "{0395076D-2F77-4420-9D33-087A4398130B}" },
                                    [6] = { ["CLSID"] = "{LAU-115 - AIM-7M}" },
                                    [7] = { ["CLSID"] = "{AIM-9L}" },
                                },
                                ["fuel"] = 2048,
                                ["flare"] = 15,
                                ["chaff"] = 30,
                                ["gun"] = 100,
                            },"""
PAYLOAD = {"Missions/QuickStart/F-20A - Caucasus - Maverick Strike.miz": MAV_PAYLOAD,
           "Missions/QuickStart/F-20A - Caucasus - BVR AIM-120.miz": BVR_PAYLOAD,
           "Missions/QuickStart/F-20A - Caucasus - BVR AIM-7.miz": BVR7_PAYLOAD,
           "Missions/QuickStart/F-20A - Caucasus - Dumb Range.miz": BVR_PAYLOAD,
           "Missions/QuickStart/F-20A - Caucasus - Dynamic Spawn Range.miz": BVR_PAYLOAD,
           "Missions/Single/F-20A Dynamic Spawn Test.miz": BVR_PAYLOAD}
KEY = "DictKey_ActionText_17"


def lua_str(s):
    s = s.replace("\r\n", "\n").replace("\r", "\n")      # a raw CR inside a Lua string literal is a syntax error
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


TRIG = """    ["trig"] =
    {
        ["actions"] =
        {
            [1] = %(action)s,
        }, -- end of ["actions"]
        ["events"] =
        {
        }, -- end of ["events"]
        ["custom"] =
        {
        }, -- end of ["custom"]
        ["func"] =
        {
        }, -- end of ["func"]
        ["flag"] =
        {
            [1] = true,
        }, -- end of ["flag"]
        ["conditions"] =
        {
            [1] = "return(true)",
        }, -- end of ["conditions"]
        ["customStartup"] =
        {
        }, -- end of ["customStartup"]
        ["funcStartup"] =
        {
            [1] = "if mission.trig.conditions[1]() then mission.trig.actions[1]() end",
        }, -- end of ["funcStartup"]
    }, -- end of ["trig"]
"""
TRIGRULES = """    ["trigrules"] =
    {
        [1] =
        {
            ["rules"] =
            {
            }, -- end of ["rules"]
            ["comment"] = "Load F-20A spawn script",
            ["eventlist"] = "",
            ["predicate"] = "triggerStart",
            ["actions"] =
            {
                [1] =
                {
                    ["text"] = %(text)s,
                    ["predicate"] = "a_do_script",
                    ["meters"] = 1000,
                    ["zone"] = "",
                }, -- end of [1]
            }, -- end of ["actions"]
        }, -- end of [1]
    }, -- end of ["trigrules"]
"""     # the script text is written literally (no DictKey_ indirection: the editor's trigger compile loses the lookup)
PLAYER_PAYLOAD = """["payload"] = {
                                ["pylons"] = {
                                    [1] = { ["CLSID"] = "{AIM-9L}" },
                                    [2] = { ["CLSID"] = "{LAU-115 - AIM-7M}" },
                                    [6] = { ["CLSID"] = "{LAU-115 - AIM-7M}" },
                                    [7] = { ["CLSID"] = "{AIM-9L}" },
                                },
                                ["fuel"] = 2048,
                                ["flare"] = 15,
                                ["chaff"] = 30,
                                ["gun"] = 100,
                            },"""


def fix_mission(text, script, payload=None):
    text = re.sub(r'\["callsign"\] = \{ \["name"\] = 1, \["number"\] = 20 \},',
                  '["callsign"] = { [1] = 1, [2] = 2, [3] = 1, ["name"] = "Enfield21" },', text)
    # the original unarmed payload (empty pylons) or one written by an earlier run of this script (one-line CLSID entries)
    text = re.sub(r'\["payload"\] = \{\s*\["pylons"\] = \{\},.*?\["gun"\] = 0,\s*\},', lambda m: PLAYER_PAYLOAD, text, flags=re.S)
    text = re.sub(r'\["payload"\] = \{\s*\["pylons"\] = \{(?:\s*\[\d\] = \{ \["CLSID"\] = "[^"]+" \},)+\s*\},\s*\["fuel"\] = 2048,.*?\["gun"\] = 100,\s*\},',
                  lambda m: PLAYER_PAYLOAD, text, flags=re.S)
    if payload:     # this mission's own loadout replaces the default player payload written above
        text = text.replace(PLAYER_PAYLOAD, payload, 1)
    text = re.sub(r'\["initScript"\] = ".*?(?<!\\)",\n', '["initScript"] = "",\n', text, flags=re.S)
    if script:
        text = re.sub(r'    \["trig"\] =[ \t]*\r?\n?\s*\{.*?\}, -- end of \["trig"\]\r?\n', lambda m: TRIG % {"action": lua_str("a_do_script(" + lua_str(script) + ");")}, text, count=1, flags=re.S)
        text = re.sub(r'    \["trigrules"\] =[ \t]*\r?\n?\s*\{.*?\}, -- end of \["trigrules"\]\r?\n',
                      lambda m: TRIGRULES % {"text": lua_str(script)}, text, count=1, flags=re.S)
        text = re.sub(r'\["maxDictId"\] = \d+', '["maxDictId"] = 17', text)
    return text


def fix_dictionary(text, script, path=""):
    text = text.replace("The current F-20A integration prototype is unarmed.",
                        "Red fighters spawned from the radio menu (F10 Other) are armed and engage. The F-20A starts with 2 x AIM-9L, 2 x AIM-7M and guns.")
    text = text.replace("The F-20A starts with 2 x AIM-9P and guns.", "The F-20A starts with 2 x AIM-9L, 2 x AIM-7M and guns.")
    text = text.replace("the F-20A currently has no weapons.", "red fighters are armed (R-73 / R-27R) and will engage you.")
    if "Dynamic Spawn" in path:
        for old in ("The F-20A starts with 2 x AIM-9L, 2 x AIM-7M and guns.", "The F-20A starts with 2 x AIM-9P, 2 x AIM-7M and guns."):
            text = text.replace(old, "The F-20A starts with 2 x AIM-120C (outboard), 2 x AIM-9L (tips), a 275 gal tank and guns.")
        text = text.replace("The current integration build is an F-5E FC-based placeholder: it has no F-20 weapons or APG-67 radar yet.",
                            "The F-20A starts with 2 x AIM-120C (outboard), 2 x AIM-9L (tips), a 275 gal tank and guns; red fighters are armed and engage.")
    if "BVR" in path:   # BVR pair: own briefing (the template is the Free Flight mission)
        loadout = ("2 x AIM-120C (outboard), 2 x AIM-9L (tips), 275 gal tank, guns" if "AIM-120" in path
                   else "2 x AIM-7M (outboard), 2 x AIM-9L (tips), 275 gal tank, guns")
        text = re.sub(r'(\["DictKey_descriptionText_1"\] = ")(?:[^"\\]|\\.)*(")', lambda m: m.group(1) +
                      "F-20A BVR intercept. Red Su-27 pairs spawn at BVR range 10 s after start and attack. Loadout: " + loadout +
                      ". Use the radar in TWS or STT, lock the target and fire. AIM-9L is for close range." + m.group(2), text, count=1)
    if "Dumb Range" in path:   # Dumb range: own briefing (the template is the Free Flight mission)
        text = re.sub(r'(\["DictKey_descriptionText_1"\] = ")(?:[^"\\]|\\.)*(")', lambda m: m.group(1) +
                      "F-20A dumb range. Red MiG-29S pairs are placed 12 nm ahead with the F10 Other > F-20A Dumb Range menu. "
                      "They fly straight and never fight back (weapon hold, alarm green). Loadout: 2 x AIM-120C (outboard), "
                      "2 x AIM-9L (tips), 275 gal tank, guns. Use it for radar, lock and missile practice." + m.group(2), text, count=1)
    if "Maverick" in path:   # Maverick Strike: its own briefing (the template is the Free Flight mission)
        text = re.sub(r'(\["DictKey_descriptionText_1"\] = ")(?:[^"\\]|\\.)*(")', lambda m: m.group(1) +
                      "F-20A Maverick strike range. Red armour (moving), trucks and APCs appear 12-16 nm ahead 5 s after start "
                      "(F10 Other > F-20A Maverick range: respawn / remaining). Loadout: 4 x AGM-65D, 2 x AIM-9P, 275 gal tank. No SAMs."
                      "\\n\\nA/G mode, AGM-65 on the stores display, MAV display on the left DDI, uncage, TDC slews the seeker, TDC depress locks, "
                      "IN RNG, weapon release." + m.group(2), text, count=1)
    text = re.sub(r'\s*\["%s"\] = ".*?(?<!\\)",' % KEY, "", text, flags=re.S)
    if script:
        text = text.rstrip().rstrip("}").rstrip() + "\n    [%s] = %s,\n}\n" % (lua_str(KEY), lua_str(script))
    return text


for path, script in MISSIONS.items():
    src = zipfile.ZipFile(TEMPLATE.get(path, path))
    files = {n: src.read(n) for n in src.namelist()}
    src.close()
    files["mission"] = fix_mission(files["mission"].decode("utf-8"), script, PAYLOAD.get(path)).encode("utf-8")
    files["l10n/DEFAULT/dictionary"] = fix_dictionary(files["l10n/DEFAULT/dictionary"].decode("utf-8"), script, path).encode("utf-8")
    files.pop("l10n/DEFAULT/F20A_DynamicSpawns.lua", None)        # script now lives in the dictionary
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as z:
        for n in ["mission", "options", "warehouses", "l10n/DEFAULT/dictionary", "l10n/DEFAULT/mapResource"]:
            if n in files:
                z.writestr(n, files.pop(n))
        for n, b in files.items():
            z.writestr(n, b)
    open(path, "wb").write(buf.getvalue())
    print("rebuilt", path)
