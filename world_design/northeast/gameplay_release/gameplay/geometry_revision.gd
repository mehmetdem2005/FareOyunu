extends RefCounted
## Conservative global revision gate, not a terrain editor or physics commit API.
## Only the world owner may certify after physics geometry is actually published.
signal invalidated
var revision:int=0
var certified_revision:int=-1
var pending:Dictionary={}
var next_token:int=0
func revoke():
	revision+=1
	certified_revision=-1
	invalidated.emit()
func begin_edit()->int:
	next_token+=1
	var token:=next_token
	pending[token]=true
	revoke()
	return token
func finish_edit(token:int)->bool:
	# Finishing does not certify; a caller must wait for authoritative publication.
	if not pending.has(token):return false
	pending.erase(token)
	revoke()
	return true
func certify(expected_revision:int)->bool:
	if expected_revision!=revision or not pending.is_empty():return false
	certified_revision=revision
	return true
func allows_reuse()->bool:
	return pending.is_empty() and certified_revision==revision
func diagnostics()->Dictionary:
	return {"revision":revision,"certified_revision":certified_revision,"pending_edits":pending.size(),"reuse_allowed":allows_reuse()}
