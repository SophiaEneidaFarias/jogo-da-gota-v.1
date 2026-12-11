extends Camera2D

var target: Node2D

func _ready() -> void:
	get_target()

func _process(delta: float) -> void:
	if target:
		global_position = target.global_position

func get_target() -> void:
	var nodes = get_tree().get_nodes_in_group("prota")
	if nodes.size() == 0:
		push_error("Player not found")
		return
	
	target = nodes[0]
