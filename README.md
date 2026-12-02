# F-20A Tigershark (DCS World mod)

Drop `F20A_Tigershark` into `%USERPROFILE%\Saved Games\DCS\Mods\aircraft\`.

- External model `Shapes/F20A.edm` and cockpit `Cockpit/Shape/Cockpit_F20A.edm` are built from `F-20ANativeModel.blend`
  with `Shapes/source/build_native_animated.py` and `build_native_cockpit.py` (Blender 5 + ED `io_scene_edm`).
  The source `.blend` is not in this repo; place it in `Shapes/source/` to rebuild.
- Landing gear, nose doors, control surfaces, slats, canopy are the model's own parts, animated on fitted hinges.
- **Main cockpit model: `Shapes/source/F-20ANativeCockpit.blend`** (the hand-separated cockpit, upload kept unchanged as
  `F-20ANativeCockpit_test.blend`; origin = pilot eye). `Shapes/source/wire_ddi_buttons.py F-20ANativeCockpit_test.blend F-20ANativeCockpit.blend`
  wires it: the 40 DDI caps become `PNT_DDI_<L|R>_PB01..20` (numbered per NTM fig 1-63, origin on the cap face) with a
  1.5 mm push-in on args 1500-1519 (L) / 1520-1539 (R), which `clickabledata.lua` already presses; the
  `PNT_MFD_L/R_*` connectors sit on the real screens and `PNT_RWR_*` on the RWR scope.
  Export with ED's exporter: `blender -b Shapes/source/F-20ANativeCockpit.blend --python Shapes/source/export_main_cockpit.py`
  -> `Cockpit/Shape/Cockpit_F20A.edm`. **The EDM in the repo has not been re-exported from this model yet** (the exporter ships
  with DCS and was not available where the blend was wired).
  `build_native_cockpit.py` is the older pipeline for the fused `F-20ANativeModel.blend`; it does not apply to the main cockpit.
- Cockpit gauges/switches are static for now; HUD/MFD/panel pages are drawn by Lua on connectors.
- EFM (`EFM/src`) is an engineering-estimate model, not published F-20 data. Nothing here has been flown in DCS yet.
