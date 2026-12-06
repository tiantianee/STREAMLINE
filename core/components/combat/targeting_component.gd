class_name TargetingComponent
extends Node
## Tracks TargetableComponents inside a DetectionArea and selects one via TargetingStrategy.

signal target_acquired(target: TargetableComponent)
signal target_lost

@export var strategy: TargetingStrategy

var current_target: TargetableComponent = null

var _detection_area: Area2D = null
var _origin_node: Node2D = null
var _in_range: Array[TargetableComponent] = []


func bind(detection_area: Area2D, origin_node: Node2D) -> void:
	_detection_area = detection_area
	_origin_node = origin_node
	_detection_area.area_entered.connect(_on_area_entered)
	_detection_area.area_exited.connect(_on_area_exited)
	call_deferred(&"_scan_initial_overlaps")


func _scan_initial_overlaps() -> void:
	if _detection_area == null:
		return
	for area: Area2D in _detection_area.get_overlapping_areas():
		_register_area(area)
	_reevaluate()


func _on_area_entered(area: Area2D) -> void:
	if _register_area(area):
		_reevaluate()


func _on_area_exited(area: Area2D) -> void:
	if not (area is TargetableComponent):
		return
	var targetable := area as TargetableComponent
	if _in_range.has(targetable):
		_in_range.erase(targetable)
		if targetable.targetability_changed.is_connected(_on_candidate_targetability_changed):
			targetable.targetability_changed.disconnect(_on_candidate_targetability_changed)
		_reevaluate()


func _register_area(area: Area2D) -> bool:
	if not (area is TargetableComponent):
		return false
	var targetable := area as TargetableComponent
	if _in_range.has(targetable):
		return false
	_in_range.append(targetable)
	targetable.targetability_changed.connect(_on_candidate_targetability_changed)
	return true


func _on_candidate_targetability_changed(_is_targetable: bool) -> void:
	_reevaluate()


func reevaluate() -> TargetableComponent:
	_reevaluate()
	return current_target


func _reevaluate() -> void:
	if strategy == null or _origin_node == null:
		return
	var valid_candidates: Array[TargetableComponent] = []
	for c: TargetableComponent in _in_range:
		if is_instance_valid(c):
			valid_candidates.append(c)
	_in_range = valid_candidates
	var next: TargetableComponent = strategy.select_target(_in_range, _origin_node.global_position)
	if next == current_target:
		return
	current_target = next
	if current_target != null:
		target_acquired.emit(current_target)
	else:
		target_lost.emit()
