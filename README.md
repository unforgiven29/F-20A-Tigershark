# F-20A Tigershark (DCS World mod)

Drop `F20A_Tigershark` into `%USERPROFILE%\Saved Games\DCS\Mods\aircraft\`.

- External model `Shapes/F20A.edm` and cockpit `Cockpit/Shape/Cockpit_F20A.edm` are built from `F-20ANativeModel.blend`
  with `Shapes/source/build_native_animated.py` and `build_native_cockpit.py` (Blender 5 + ED `io_scene_edm`).
  The source `.blend` is not in this repo; place it in `Shapes/source/` to rebuild.
- Landing gear, nose doors, control surfaces, slats, canopy are the model's own parts, animated on fitted hinges.
- Cockpit gauges/switches are static for now; HUD/MFD/panel pages are drawn by Lua on connectors.
- EFM (`EFM/src`) is an engineering-estimate model, not published F-20 data. Nothing here has been flown in DCS yet.
