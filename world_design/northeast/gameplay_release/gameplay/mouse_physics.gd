extends RefCounted
## All motion through CharacterBody3D collision solver; no terrain height teleport.
var gravity:float=18.0
var jump_height:float=.45
var terminal_speed:float=36.0
var ground_acceleration:float=50.0
var ground_braking:float=65.0
var air_acceleration:float=8.0
var mass_kg:float=.035
var pending_delta_v:=Vector3.ZERO
var landing_speed:float=0.0
var landed:bool=false
func configure(body:CharacterBody3D):
	body.motion_mode=CharacterBody3D.MOTION_MODE_GROUNDED
	body.up_direction=Vector3.UP
	body.floor_max_angle=deg_to_rad(55.0)
	body.floor_snap_length=.24
	body.safe_margin=.015
	body.floor_constant_speed=true
	body.floor_stop_on_slope=true
	body.floor_block_on_wall=true
func reset():
	pending_delta_v=Vector3.ZERO
	landing_speed=0.0;landed=false
func impulse(newton_seconds:Vector3):
	pending_delta_v+=newton_seconds/maxf(mass_kg,.001)
func step(body:CharacterBody3D,target:Vector3,jump:bool,dt:float):
	var grounded:bool=body.is_on_floor()
	var planar:=Vector3(body.velocity.x,0.0,body.velocity.z)
	var desired:=Vector3(target.x,0.0,target.z)
	if grounded:
		var rate:float=ground_acceleration if desired.length_squared()>.000001 else ground_braking
		planar=planar.move_toward(desired,rate*dt)
	elif desired.length_squared()>.000001:
		# No input = preserve momentum, not an invisible mid-air brake.
		planar=planar.move_toward(desired,air_acceleration*dt)
	body.velocity.x=planar.x;body.velocity.z=planar.z
	if grounded and jump:
		body.velocity.y=sqrt(2.0*gravity*jump_height)
	elif grounded:
		# Keep a modest downward contact force; solver handles walkable slopes.
		body.velocity.y=-maxf(gravity*dt,.9)
	else:
		body.velocity.y=maxf(body.velocity.y-gravity*dt,-terminal_speed)
	body.velocity+=pending_delta_v;pending_delta_v=Vector3.ZERO
	var before:float=body.velocity.y
	body.move_and_slide()
	landed=not grounded and body.is_on_floor()
	landing_speed=maxf(-before,0.0) if landed else 0.0
