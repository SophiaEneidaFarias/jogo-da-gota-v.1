extends "res://inimigo/inimigo_base.gd"
# Inimigo BORRACHA VAMPIRA.
# Usa o comportamento de res://inimigo/inimigo_base.gd.
# Como a vampira ainda não tem desenho de ataque nem de lentidão, este script
# monta as animações com o que existe:
#   - "andando"  : andando 1 a 8
#   - "atacando" : a pose parada + um "bote" para frente (impulso_no_ataque)
#   - "lentidao" : andando em câmera lenta, escurecida (tingir_no_lento)
# Quando o desenho de ataque/lentidão ficar pronto, basta trocar as imagens em _montar_visual().

const PASTA := "res://inimigo/boracharra.vampira/"

func _ready() -> void:
	velocidade = 150.0
	dano_ataque = 10
	tingir_no_lento = true
	impulso_no_ataque = 70.0
	_montar_visual()
	super._ready()


func _montar_visual() -> void:
	var sprite := AnimatedSprite2D.new()
	sprite.name = "AnimatedSprite2D"
	sprite.position = Vector2(-4, 13)
	sprite.scale = Vector2(0.74, 0.74)

	var quadros := SpriteFrames.new()
	quadros.remove_animation("default")

	var andando: Array[String] = []
	for i in range(1, 9):
		andando.append(PASTA + "andando/%d.png" % i)
	var parada := PASTA + "parada.png"

	_nova_animacao(quadros, "andando", 9.0, true, andando)
	_nova_animacao(quadros, "parado", 3.0, true, [parada])
	_nova_animacao(quadros, "atacando", 5.0, false, [parada, parada, parada, parada])
	_nova_animacao(quadros, "lentidao", 4.0, true, andando)

	sprite.sprite_frames = quadros
	sprite.animation = &"andando"
	add_child(sprite)

	# Mesmo tamanho de colisão da borracha
	var colisor := CollisionShape2D.new()
	colisor.name = "CollisionShape2D"
	colisor.position = Vector2(-4.9382715, -9.876544)
	colisor.scale = Vector2(0.74, 0.74)
	var forma := RectangleShape2D.new()
	forma.size = Vector2(285.3, 658.4)
	colisor.shape = forma
	add_child(colisor)


func _nova_animacao(quadros: SpriteFrames, nome: String, fps: float, repetir: bool, arquivos: Array) -> void:
	quadros.add_animation(nome)
	quadros.set_animation_speed(nome, fps)
	quadros.set_animation_loop(nome, repetir)
	for arquivo in arquivos:
		quadros.add_frame(nome, load(arquivo) as Texture2D)
