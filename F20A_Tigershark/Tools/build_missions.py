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
MISSIONS = {
    "Missions/QuickStart/F-20A - Caucasus - Free Flight.miz": None,
    "Missions/QuickStart/F-20A - Caucasus - Formation Flight.miz": SCRIPT + FORMATION_TAIL,
    "Missions/QuickStart/F-20A - Caucasus - Dynamic Spawn Range.miz": SCRIPT,
    "Missions/Single/F-20A Dynamic Spawn Test.miz": SCRIPT,
}
KEY = "DictKey_ActionText_17"


def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


TRIG = """    ["trig"] =
    {
        ["actions"] =
        {
            [1] = "a_do_script(getValueDictByKey(\\"%(key)s\\"));",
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
""" % {"key": KEY}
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
                    ["text"] = "%(key)s",
                    ["predicate"] = "a_do_script",
                    ["KeyDict_text"] = "%(key)s",
                    ["meters"] = 1000,
                    ["zone"] = "",
                }, -- end of [1]
            }, -- end of ["actions"]
        }, -- end of [1]
    }, -- end of ["trigrules"]
""" % {"key": KEY}
PLAYER_PAYLOAD = """["payload"] = {
                                ["pylons"] = {
                                    [1] = { ["CLSID"] = "{9BFD8C90-F7AE-4e90-833B-BFD0CED0E536}" },
                                    [7] = { ["CLSID"] = "{9BFD8C90-F7AE-4e90-833B-BFD0CED0E536}" },
                                },
                                ["fuel"] = 2048,
                                ["flare"] = 15,
                                ["chaff"] = 30,
                                ["gun"] = 100,
                            },"""


def fix_mission(text, script):
    text = re.sub(r'\["callsign"\] = \{ \["name"\] = 1, \["number"\] = 20 \},',
                  '["callsign"] = { [1] = 1, [2] = 2, [3] = 1, ["name"] = "Enfield21" },', text)
    text = re.sub(r'\["payload"\] = \{\s*\["pylons"\] = \{\},.*?\["gun"\] = 0,\s*\},', PLAYER_PAYLOAD, text, flags=re.S)
    text = re.sub(r'\["initScript"\] = ".*?(?<!\\)",\n', '["initScript"] = "",\n', text, flags=re.S)
    if script:
        text = re.sub(r'    \["trig"\] = \s*\{.*?\}, -- end of \["trig"\]\n', lambda m: TRIG, text, count=1, flags=re.S)
        text = re.sub(r'    \["trigrules"\] = \s*\{\s*\}, -- end of \["trigrules"\]\n', lambda m: TRIGRULES, text, count=1)
        text = re.sub(r'\["maxDictId"\] = \d+', '["maxDictId"] = 17', text)
    return text


def fix_dictionary(text, script):
    text = text.replace("The current F-20A integration prototype is unarmed.",
                        "Red fighters spawned from the F10 menu are armed and engage. The F-20A starts with 2 x AIM-9P and guns.")
    text = text.replace("the F-20A currently has no weapons.", "red fighters are armed (R-73 / R-27R) and will engage you.")
    text = re.sub(r'\s*\["%s"\] = ".*?(?<!\\)",' % KEY, "", text, flags=re.S)
    if script:
        text = text.rstrip().rstrip("}").rstrip() + "\n    [%s] = %s,\n}\n" % (lua_str(KEY), lua_str(script))
    return text


for path, script in MISSIONS.items():
    src = zipfile.ZipFile(path)
    files = {n: src.read(n) for n in src.namelist()}
    src.close()
    files["mission"] = fix_mission(files["mission"].decode("utf-8"), script).encode("utf-8")
    files["l10n/DEFAULT/dictionary"] = fix_dictionary(files["l10n/DEFAULT/dictionary"].decode("utf-8"), script).encode("utf-8")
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
