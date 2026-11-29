# Variable bake CI fix
46277376695 failed in 512 fixture before terrain import: native extension missing because new test ran before Godot editor import. All four native builds passed. Mirror established editor import/quit sequence per fixture; keep all byte-exact gates and full 4096 bake. No native fallback. No claim of successful serialization until rerun.
