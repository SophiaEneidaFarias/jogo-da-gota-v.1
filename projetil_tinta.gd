extends Area2D
# Tinta que o protagonista espirra (tecla E).
# Voa em linha reta. Se acertar um inimigo (grupo "inimigos"), chama ficar_lento() nele.
# É criada pelo character_body_2d.gd — não precisa colocar em nenhuma cena.

const VELOCIDADE := 950.0     # pixels por segundo
const TEMPO_DE_VIDA := 1.1    # segundos até sumir sozinha
const ESCALA := 0.9           # tamanho da mancha na tela
const PASTA := "res://protagonista/anim/"

var direcao := 1.0            # 1 = direita, -1 = esquerda (definido por quem cria)
var _tempo := 0.0


func _ready() -> void:
	collision_layer = 0       # a tinta em si não bloqueia ninguém
	collision_mask = 1        # só enxerga o que está na camada 1 (inimigos e chão)
	monitoring = true

	var forma := CollisionShape2D.new()
	var circulo := CircleShape2D.new()
	circulo.radius = 34.0
	forma.shape = circulo
	add_child(forma)

	var quadros := SpriteFrames.new()  # já vem com a animação "default"
	quadros.set_animation_speed("default", 18.0)
	quadros.set_animation_loop("default", true)
	for i in range(1, 6):
		quadros.add_frame("default", load(PASTA + "projetil_%d.png" % i) as Texture2D)
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = quadros
	sprite.scale = Vector2(ESCALA, ESCALA)
	sprite.flip_h = direcao < 0.0
	add_child(sprite)
	sprite.play("default")

	body_entered.connect(_ao_encostar)


func _physics_process(delta: float) -> void:
	position.x += direcao * VELOCIDADE * delta
	_revelar_blocos()
	_tempo += delta
	if _tempo >= TEMPO_DE_VIDA:
		queue_free()


# Se a cena tem blocos ocultos (cena 2), avisa que a tinta passou por aqui.
func _revelar_blocos() -> void:
	var gerente := get_tree().get_first_node_in_group("gerente_blocos")
	if gerente:
		gerente.tinta_passou(global_position, 40.0)


func _ao_encostar(corpo: Node) -> void:
	if corpo.is_in_group("jogador"):
		return  # a tinta não pega no próprio protagonista
	if corpo.is_in_group("inimigos"):
		Musica.efeito("impacto")
		if corpo.has_method("ficar_lento"):
			corpo.ficar_lento()
		queue_free()
		return
	if corpo is CharacterBody2D:
		return  # ignora outros personagens
	_revelar_blocos()  # bateu num bloco: ele aparece
	queue_free()  # bateu no chão ou numa parede
