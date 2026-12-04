extends SceneTree
const ASSET=preload("res://gameplay/trex/model.gd")
const ACTOR=preload("res://gameplay/trex/actor.gd")
func _initialize():call_deferred("run")
func run():
	assert(ASSET.prepare())
	var a:=CharacterBody3D.new();a.set_script(ACTOR);a.is_npc=true
	root.add_child(a);a.set_physics_process(false)
	assert(a.animation!=null)
	a.roar()
	assert(a.current=="roar" and a.roar_count==1)
	a.roar()
	assert(a.roar_count==1)
	var b:=CharacterBody3D.new();b.set_script(ACTOR);b.is_npc=true
	root.add_child(b);b.set_physics_process(false)
	assert(b.animation!=a.animation)
	assert(b.current=="idle")
	a.free();b.free()
	print("TREX_ASSET_ROAR_SMOKE_PASS")
	quit()
