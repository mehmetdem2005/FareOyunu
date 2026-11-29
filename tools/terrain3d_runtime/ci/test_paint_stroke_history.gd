extends SceneTree
const History=preload("res://addons/terraforge_native/paint_stroke_history.gd")
func fail(reason: String) -> void:
	push_error("TF_PAINT_HISTORY_FAIL "+reason)
	quit(1)
func _initialize() -> void:
	var h:=History.new()
	var a:=Vector2i(511,192)
	var b:=Vector2i(512,192)
	var d1: Dictionary={a:[1,2],b:[1,3]}
	var d2: Dictionary={a:[2,4]}
	if not h.begin() or h.begin() or not h.record(d1) or not h.record(d2):
		fail("stroke begin/overlap")
		return
	if h.can_record({a:[2,5]}) or not h.peek_undo().is_empty():
		fail("stale or active history")
		return
	if h.finish()!=2 or h.record({a:[4,5]}) or h.finish()!=0:
		fail("release")
		return
	var undo:=h.peek_undo()
	if undo!={a:[1,4],b:[1,3]} or h.confirm_undo({a:[1,4]}):
		fail("coalescing or stale confirm")
		return
	undo[a][0]=999
	if h.peek_undo()[a][0]!=1 or not h.confirm_undo(h.peek_undo()) or not h.confirm_redo(h.peek_redo()):
		fail("isolated history or redo")
		return
	h.confirm_undo(h.peek_undo())
	h.begin()
	h.record({a:[1,7]})
	h.finish()
	if not h.peek_redo().is_empty():
		fail("new stroke invalidates redo")
		return
	h.reset()
	h.begin()
	var large: Dictionary={}
	for i in range(History.MAX_CELLS+1):
		large[Vector2i(i,0)]=[1,2]
	if h.record(large) or h.finish()!=0:
		fail("atomic capacity")
		return
	for i in range(History.MAX_HISTORY+3):
		h.begin()
		h.record({Vector2i(i,0):[1,2]})
		h.finish()
	var n:=0
	while not h.peek_undo().is_empty():
		if not h.confirm_undo(h.peek_undo()):
			fail("bounded undo")
			return
		n+=1
	if n!=History.MAX_HISTORY:
		fail("history limit")
		return
	print("TF_PAINT_HISTORY_OK coalesced=2 release=true stale=true undo=true redo=true bounded=",n)
	quit(0)
