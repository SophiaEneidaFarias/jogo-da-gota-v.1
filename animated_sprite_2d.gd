extends AnimatedSprite2D

# Começa a tocar a animação e a música assim que a tela abre
func _ready() -> void:
	play("largata")
	$AudioStreamPlayer2D.play()

# Troca para a Cena 1 assim que o último quadro terminar
func _on_animation_finished() -> void:
	get_tree().change_scene_to_file("res://1.tscn")
