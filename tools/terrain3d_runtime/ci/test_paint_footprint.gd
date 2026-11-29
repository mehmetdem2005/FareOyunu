extends SceneTree
const Footprint=preload("res://addons/terraforge_native/paint_footprint.gd")
const Sampler=preload("res://addons/terraforge_native/native_stroke_sampler.gd")
func fail(message: String) -> void:
	push_error("TF_PAINT_FOOTPRINT_FAIL "+message)
	quit(1)
func _initialize() -> void:
	var start:=Vector2(127.75,48)
	var finish:=Vector2(129.75,48)
	var radius:=1.0
	var disk:=Footprint.cells(start,radius,0.25)
	var sweep:=Footprint.cells(finish,radius,0.25,start)
	if not disk["ok"] or not sweep["ok"] or disk["cells"].size()!=49 or not sweep["cells"].has(Vector2i(511,192)) or not sweep["cells"].has(Vector2i(512,192)) or not sweep["cells"].has(Vector2i(519,192)):
		fail("disk or seam")
		return
	var expected: Array[Vector2i]=[]
	for y in range(180,205):
		for x in range(500,531):
			var p:=Vector2(x*.25,y*.25)
			var nearest:=Vector2(clampf(p.x,start.x,finish.x),48)
			if p.distance_squared_to(nearest)<=1.0:
				expected.append(Vector2i(x,y))
	if sweep["cells"]!=expected:
		fail("capsule reference")
		return
	var negative:=Footprint.cells(Vector2(-0.25,-0.25),1.0,.25)
	if not negative["ok"] or negative["cells"].size()!=49 or not negative["cells"].has(Vector2i(-1,-1)):
		fail("negative grid")
		return
	if Footprint.cells(Vector2.ZERO,36.0,.25)["ok"] or Footprint.cells(Vector2.ZERO,1.0,.25,Vector2(100,0))["ok"]:
		fail("bounded rejection")
		return
	var sampler:=Sampler.new()
	sampler.begin(.25,true)
	sampler.offer(Vector2.ZERO)
	sampler.take_next()
	sampler.offer(Vector2(2,0))
	if not sampler.live_sweep_start(1.0).is_finite():
		fail("straight sweep")
		return
	sampler.offer(Vector2(2,2))
	if sampler.live_sweep_start(1.0).is_finite() or sampler.pending_count()!=1:
		fail("corner shortcut")
		return
	sampler.break_path()
	sampler.offer(Vector2(100,100))
	if sampler.live_sweep_start(1.0).is_finite():
		fail("ray break")
		return
	sampler.cancel()
	if sampler.pending_count()!=0 or sampler.offer(Vector2(101,101)):
		fail("release")
		return
	print("TF_PAINT_FOOTPRINT_OK disk=",disk["cells"].size()," capsule=",sweep["cells"].size()," seam=true negative=true bounded=true turn=true release=true")
	quit(0)
