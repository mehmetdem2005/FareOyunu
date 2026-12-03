extends Node3D
var hp:int=50
func take_hit(dmg:int):
	hp-=dmg
	if hp<=0:queue_free()
	else:scale*=.85
