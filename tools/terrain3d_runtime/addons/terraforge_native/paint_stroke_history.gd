@tool
extends RefCounted
# Pure per-stroke control-word history; native publication happens outside.
# Do not queue writes after release. First original and latest final win.
const MAX_CELLS:=16384
const MAX_HISTORY:=16
var active:=false
var _current: Dictionary={}
var _undo: Array[Dictionary]=[]
var _redo: Array[Dictionary]=[]

func begin() -> bool:
	if active:
		return false
	_current={}
	active=true
	return true

func can_record(delta: Dictionary) -> bool:
	if not active or delta.is_empty():
		return false
	var count:=_current.size()
	for key in delta:
		if not key is Vector2i or not delta[key] is Array or delta[key].size()!=2:
			return false
		var words: Array=delta[key]
		if int(words[0])==int(words[1]):
			return false
		if _current.has(key):
			if int(_current[key][1])!=int(words[0]):
				return false
		else:
			count+=1
		if count>MAX_CELLS:
			return false
	return true

# Call only after successful native apply. Caller preflights can_record first.
func record(delta: Dictionary) -> bool:
	if not can_record(delta):
		return false
	for key in delta:
		if _current.has(key):
			_current[key][1]=int(delta[key][1])
		else:
			_current[key]=[int(delta[key][0]),int(delta[key][1])]
	return true

func finish() -> int:
	if not active:
		return 0
	active=false
	for key in _current.keys():
		if _current[key][0]==_current[key][1]:
			_current.erase(key)
	var count:=_current.size()
	if count>0:
		_undo.append(_current)
		if _undo.size()>MAX_HISTORY:
			_undo.pop_front()
		_redo.clear()
	_current={}
	return count

func peek_undo() -> Dictionary:
	return {} if active or _undo.is_empty() else _undo.back().duplicate(true)
func peek_redo() -> Dictionary:
	return {} if active or _redo.is_empty() else _redo.back().duplicate(true)

# Move history only after native apply validates all words and succeeds.
func confirm_undo(expected: Dictionary) -> bool:
	if active or _undo.is_empty() or expected!=_undo.back():
		return false
	_redo.append(_undo.pop_back())
	return true

func confirm_redo(expected: Dictionary) -> bool:
	if active or _redo.is_empty() or expected!=_redo.back():
		return false
	_undo.append(_redo.pop_back())
	return true

func reset() -> void:
	active=false
	_current.clear()
	_undo.clear()
	_redo.clear()
