extends Area2D

@export_file("*.tscn") var proxima_cena: String

func _on_body_entered(body: Node2D) -> void:
	print("Quem encostou no portal foi: ", body.name)
	if proxima_cena != "":
		get_tree().call_deferred("change_scene_to_file", proxima_cena)
