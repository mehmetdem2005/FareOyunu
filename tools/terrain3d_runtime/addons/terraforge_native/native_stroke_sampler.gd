@tool
extends RefCounted
## Pure world-space stroke sampler. No terrain, GPU, editor or native calls.
## Producer offers input points; consumer processes at most its own frame budget.
## A rejected offer is atomic: caller must pause/retry or explicitly cancel.
const MAX_PENDING := 256
const EPS := 0.000001
var _pending: Array[Vector2] = []
var _pending_at: Array[int] = []
var last_taken_age_us := 0
var _step: float = 1.0
var _remaining: float = 1.0
var _previous := Vector2.ZERO
var _has_previous := false
var _sealed := false
var _valid := false
var _live := false
var _live_taken := false
var _live_last_taken := Vector2.ZERO
var _live_direction := Vector2.ZERO
var _live_direction_anchor := Vector2.ZERO
var _live_epoch := 0
var _live_taken_epoch := 0
var live_replaced := 0
var live_taken_at_us := 0
var _live_observed: Array[Vector2]=[]
var _live_overflow := false
var _live_break_epoch := 0
var _live_taken_break_epoch := 0

func begin(step_m: float, live: bool = false) -> bool:
    _live=live
    _live_taken=false
    _live_direction=Vector2.ZERO
    _live_epoch=0
    _live_taken_epoch=0
    live_replaced=0
    live_taken_at_us=0
    _live_observed.clear()
    _live_overflow=false
    _live_break_epoch=0
    _live_taken_break_epoch=0
    _pending.clear()
    _pending_at.clear()
    last_taken_age_us=0
    _has_previous = false
    _sealed = false
    _valid = is_finite(step_m) and step_m >= 0.25 and step_m <= 36.0
    if not _valid:
        return false
    _step = step_m
    _remaining = step_m
    return true

func offer(point: Vector2) -> bool:
    if not _valid or _sealed or not point.is_finite() or absf(point.x)>10000000.0 or absf(point.y)>10000000.0:
        return false
    if _live:
        return _offer_live(point)
    if not _has_previous:
        if _pending.size() >= MAX_PENDING:
            return false
        _pending.append(point)
        _pending_at.append(Time.get_ticks_usec())
        _previous = point
        _has_previous = true
        _remaining = _step
        return true
    var delta := point - _previous
    var distance := delta.length()
    if distance <= EPS:
        return true
    # Check capacity before modifying either the queue or residual phase.
    var count := 0
    if distance + EPS >= _remaining:
        count = 1 + maxi(0, floori((distance - _remaining + EPS) / _step))
    if count > MAX_PENDING - _pending.size():
        return false
    var direction := delta / distance
    var offered_at := Time.get_ticks_usec()
    for i in range(count):
        var offset := minf(distance, _remaining + float(i) * _step)
        _pending.append(_previous + direction * offset)
        _pending_at.append(offered_at)
    _remaining = _remaining + float(count) * _step - distance
    # Floating-point noise at an exact multiple must not create duplicate dabs.
    _remaining = clampf(_remaining, EPS, _step)
    _previous = point
    return true

# Interactive input is intentionally lossy under overload: a single
# newest target replaces obsolete pending positions. Never replay the FIFO.
func _offer_live(point: Vector2) -> bool:
    if not _has_previous:
        _live_direction_anchor=point
        _live_direction=Vector2.ZERO
    else:
        var delta:=point-_live_direction_anchor
        if delta.length()>=maxf(0.1,_step*0.25):
            var direction:=delta.normalized()
            if _live_direction.length_squared()>0.0 and _live_direction.dot(direction)<=0.35:
                _live_epoch+=1
            _live_direction=direction
            _live_direction_anchor=point
    _previous=point
    _has_previous=true
    if _live_taken:
        if _live_observed.size()<8:
            _live_observed.append(point)
        else:
            _live_overflow=true
    if not _pending.is_empty():
        live_replaced+=1
        _pending.clear()
        _pending_at.clear()
    if not _live_taken or point.distance_to(_live_last_taken)>=_step:
        _pending.append(point)
        _pending_at.append(Time.get_ticks_usec())
    return true

func is_live() -> bool:
    return _live

func live_commit_distance_m() -> float:
    return _previous.distance_to(_live_last_taken) if _live and _live_taken and _has_previous else -1.0

func live_should_discard() -> bool:
    # A ray miss or a material turn makes an unfinished old-direction
    # transaction obsolete. Straight-line movement does not starve writes.
    return _live and (_live_taken_break_epoch!=_live_break_epoch or (_live_taken_epoch!=_live_epoch and (not _has_previous or _previous.distance_to(_live_last_taken)>=_step*0.5)))

# Called before taking the newest pending point. Require every retained
# observed point to lie close to the chord and progress monotonically.
# Overflow, turns or a ray break mean no bridge, not a guessed shortcut.
func live_sweep_start(radius: float) -> Vector2:
    if not _live or not _live_taken or _pending.is_empty() or _live_overflow or _live_taken_epoch!=_live_epoch or _live_taken_break_epoch!=_live_break_epoch:
        return Vector2(INF,INF)
    var newest: Vector2=_pending.back()
    var delta: Vector2=newest-_live_last_taken
    var length: float=delta.length()
    if length<=radius or length>radius*4.0:
        return Vector2(INF,INF)
    var direction: Vector2=delta/length
    var previous_t:=0.0
    for p in _live_observed:
        var offset:=p-_live_last_taken
        var t:=offset.dot(direction)
        if t<previous_t-0.001 or t>length+0.001 or absf(direction.cross(offset))>minf(0.25,radius*0.1):
            return Vector2(INF,INF)
        previous_t=t
    return _live_last_taken

func live_requeue_latest() -> void:
    if not _live or not _has_previous:
        return
    _pending.clear()
    _pending_at.clear()
    _pending.append(_previous)
    _pending_at.append(Time.get_ticks_usec())

func break_path() -> void:
    if _live:
        _pending.clear()
        _pending_at.clear()
        _live_epoch+=1
        _live_break_epoch+=1
        _live_observed.clear()
        _live_overflow=false
        _live_taken=false
        _live_direction=Vector2.ZERO
    # Ray miss / multi-touch: do not draw a bridge over an unobserved surface.
    # Keep already accepted samples for the consumer.
    _has_previous = false
    _remaining = _step

func seal() -> bool:
    if not _valid:
        return false
    if _sealed:
        return true
    # Include the final endpoint only when it is at least half a step away.
    if _has_previous and _step - _remaining >= _step * 0.5:
        if _pending.size() >= MAX_PENDING:
            return false
        _pending.append(_previous)
        _pending_at.append(Time.get_ticks_usec())
    _sealed = true
    return true

func pending_count() -> int:
    return _pending.size()

func take_next() -> Vector2:
    assert(not _pending.is_empty())
    last_taken_age_us=maxi(0,Time.get_ticks_usec()-int(_pending_at.pop_front()))
    var point: Vector2=_pending.pop_front()
    if _live:
        _live_taken=true
        live_taken_at_us=Time.get_ticks_usec()-last_taken_age_us
        _live_last_taken=point
        _live_taken_epoch=_live_epoch
        _live_taken_break_epoch=_live_break_epoch
        _live_observed.clear()
        _live_overflow=false
    return point

func oldest_age_us() -> int:
    return 0 if _pending_at.is_empty() else maxi(0,Time.get_ticks_usec()-_pending_at[0])

func is_complete() -> bool:
    return _sealed and _pending.is_empty()

func cancel() -> void:
    _pending.clear()
    _pending_at.clear()
    last_taken_age_us=0
    _valid = false
    _sealed = true
    _has_previous = false
