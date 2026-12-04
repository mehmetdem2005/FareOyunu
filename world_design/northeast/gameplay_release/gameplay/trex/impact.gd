extends RefCounted
# Sampled at 240Hz from the selected GLB's RightBall/LeftBall and middle toes.
# The source run repeats every 40 frames at 30 FPS. Ground-contact onset near .15/.85.
const MARKERS=[.15,.85,1.483333,2.183333,2.816667,3.516667,4.15,4.85,5.483333,6.183333,6.816667,7.516667,8.15,8.85]
static var cached:AudioStreamWAV
static func crossed(previous:float,current:float,length:float)->Array[int]:
	var events:Array[int]=[]
	if length<=0.0 or previous<0.0:return events
	for i in range(MARKERS.size()):
		var t:float=MARKERS[i]
		if t>=length:continue
		if (previous<=current and previous<t and t<=current) or (previous>current and (previous<t or t<=current)):
			events.append(1 if i%2==0 else -1)
	return events
static func fallback_stream()->AudioStreamWAV:
	if cached!=null:return cached
	var rng:=RandomNumberGenerator.new();rng.seed=385013
	var data:=PackedByteArray();var rate:=24000;var count:=int(rate*.47)
	data.resize(count*2)
	var low:=0.0
	for i in range(count):
		var t:=float(i)/float(rate)
		var attack:=minf(1.0,t/.009)
		low=lerpf(low,rng.randf_range(-1,1),.09)
		var body:=sin(TAU*(58.0*t-22.0*t*t))*exp(-t*13.0)*.50
		var earth:=low*exp(-t*18.0)*.55
		var grit:=rng.randf_range(-1,1)*exp(-t*45.0)*.13
		var val:=clampf((body+earth+grit)*attack,-.82,.82)
		data.encode_s16(i*2,int(val*32767))
	cached=AudioStreamWAV.new();cached.format=AudioStreamWAV.FORMAT_16_BITS;cached.mix_rate=rate;cached.stereo=false;cached.data=data
	return cached
