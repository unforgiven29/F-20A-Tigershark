# DCS World EFM SDK headers

`FM/wHumanCustomPhysicsAPI.h` and `FM/wHumanCustomPhysicsAPI_ImplementationDeclare.h` are Eagle Dynamics' External Flight Model API headers.
DCS World ships them in `<DCS install>/API/include/FM`, and community EFM projects routinely include them in their repositories.
The files carry no license header. Eagle Dynamics owns them. The copies here are unmodified and are included only so this module can be built without a DCS install.

These copies were taken from the public community template `IGServal/DCS-Basic-EFM-Template`, which uses the version that declares `ed_fm_set_draw_args_v2`.
If DCS changes the API, replace both files with the ones from your own `<DCS>/API/include/FM`.
