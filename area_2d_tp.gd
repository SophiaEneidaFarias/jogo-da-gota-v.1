extends Area2D

@export_file("*.tscn") var proxima_cena: String
@export var nome_do_player: String = "player"

func _ready() -> void:
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node2D) -> void:
	if body.name == nome_do_player and proxima_cena != "":
		get_tree().call_deferred("change_scene_to_file", proxima_cena)
		
