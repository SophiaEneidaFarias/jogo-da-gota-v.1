extends "res://inimigo/inimigo_base.gd"
# Inimigo BORRACHA.
# Todo o comportamento está em res://inimigo/inimigo_base.gd.
# Para mudar só a borracha, altere os números aqui (ou no painel Inspetor):

func _ready() -> void:
	velocidade = 120.0
	dano_ataque = 10
	super._ready()
