extends CharacterBody2D
# Comportamento comum dos inimigos (borracha e vampira).
#
# Os scripts de cada inimigo só dizem "extends" deste e ajustam os números.
# O nó que tem o script precisa ter dois filhos:
#   - AnimatedSprite2D com as animações "andando", "atacando", "lentidao" (e, se quiser, "parado")
#   - CollisionShape2D com um RectangleShape2D
#
# COMO FUNCIONA
#   ANDANDO  -> anda de um lado para o outro; se o protagonista chega perto, persegue.
#   ATACANDO -> chegou a "distancia_ataque": para e faz a animação de ataque.
#   LENTO    -> levou tinta: fica lento por "tempo_lento" segundos e o protagonista
#               pode atravessá-lo. Depois volta ao normal.

enum Estado { ANDANDO, ATACANDO, LENTO }

# ----- Números que você pode mudar (também aparecem no painel Inspetor da Godot) -----
@export var velocidade := 120.0           # pixels por segundo andando
@export var distancia_perseguir := 900.0  # a partir de que distância ele corre atrás do protagonista
@export var distancia_ataque := 250.0     # distância (horizontal) para atacar. ~ "7 cm"
@export var dano_ataque := 10             # vida que o golpe tira do protagonista
@export var quadro_do_golpe := 7          # em que quadro do ataque o golpe "acerta"
@export var tempo_entre_ataques := 1.0    # pausa entre um ataque e outro (segundos)
@export var tempo_lento := 1.0            # quanto tempo fica lento (segundos)
@export var fator_lento := 0.3            # 0.3 = anda a 30% da velocidade normal
@export var distancia_patrulha := 400.0   # quanto anda para cada lado quando não vê ninguém
@export var arte_olha_para_esquerda := true  # a arte original está virada para a esquerda?
@export var tingir_no_lento := false      # escurece o inimigo ao ficar lento (p/ quem não tem arte de lentidão)
@export var impulso_no_ataque := 0.0      # pixels que o desenho avança ao atacar (p/ quem não tem arte de ataque)

var estado: Estado = Estado.ANDANDO

var _sprite: AnimatedSprite2D
var _colisor: CollisionShape2D
var _jogador: CharacterBody2D
var _direcao := -1.0              # direção em que está andando (1 = direita)
var _x_inicial := 0.0
var _tempo_no_estado := 0.0
var _golpeou := false
var _pausa_ataque := 0.0
var _fim_lento := 0.0
var _atravessando := false        # true enquanto o protagonista pode passar por ele
var _posicao_sprite := Vector2.ZERO
var _tween_ataque: Tween


func _ready() -> void:
	add_to_group("inimigos")
	_sprite = get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
	_colisor = get_node_or_null("CollisionShape2D") as CollisionShape2D
	_x_inicial = global_position.x
	if _sprite:
		_posicao_sprite = _sprite.position
		_tocar("andando")


func _physics_process(delta: float) -> void:
	# Caiu para fora do mundo: some
	if global_position.y > 5000.0:
		queue_free()
		return

	if not is_on_floor():
		velocity += get_gravity() * delta

	_pausa_ataque = maxf(_pausa_ataque - delta, 0.0)
	_tempo_no_estado += delta
	var jogador := _achar_jogador()

	match estado:
		Estado.ANDANDO:
			_andar(jogador)
		Estado.ATACANDO:
			_atacar(jogador)
		Estado.LENTO:
			_ficar_lento_andando(jogador)

	move_and_slide()
	if estado != Estado.LENTO:
		_devolver_colisao_se_afastou(jogador)
	if is_on_wall() and estado != Estado.ATACANDO:
		_direcao = -_direcao


# ---------------------------------------------------------------------------
# Chamado pela tinta do protagonista (projetil_tinta.gd).
# Se levar outra tinta enquanto está lento, o tempo recomeça.
func ficar_lento() -> void:
	var jogador := _achar_jogador()
	if estado == Estado.ATACANDO:
		_resetar_visual_ataque()
	estado = Estado.LENTO
	_tempo_no_estado = 0.0
	_fim_lento = tempo_lento
	_atravessando = true
	if jogador:
		# "exceção de colisão": os dois deixam de se bloquear, então dá para passar
		add_collision_exception_with(jogador)
		jogador.add_collision_exception_with(self)
	_tocar("lentidao")
	if _sprite and tingir_no_lento:
		_sprite.modulate = Color(0.5, 0.5, 0.65)


# ---------------------------------------------------------------------------
# ESTADOS

func _andar(jogador: CharacterBody2D) -> void:
	var dx := 0.0
	var dy := 0.0
	if jogador:
		dx = _centro_do(jogador).x - _centro().x
		dy = _centro_do(jogador).y - _centro().y

	# Perto o bastante e no mesmo nível: ataca
	if jogador and absf(dx) <= distancia_ataque and absf(dy) <= 180.0 and _pausa_ataque <= 0.0:
		_comecar_ataque(signf(dx))
		return

	# Decide a direção: perseguir ou patrulhar
	if jogador and absf(dx) <= distancia_perseguir and absf(dy) <= 300.0:
		if absf(dx) > 20.0:
			_direcao = signf(dx)
	else:
		if global_position.x > _x_inicial + distancia_patrulha:
			_direcao = -1.0
		elif global_position.x < _x_inicial - distancia_patrulha:
			_direcao = 1.0

	# Não anda para dentro de um buraco
	if is_on_floor() and not _tem_chao_a_frente(_direcao):
		velocity.x = 0.0
		_tocar("parado" if _tem_animacao("parado") else "andando")
		_virar(_direcao)
		return

	velocity.x = _direcao * velocidade
	_virar(_direcao)
	_tocar("andando")


func _comecar_ataque(direcao: float) -> void:
	estado = Estado.ATACANDO
	_tempo_no_estado = 0.0
	_golpeou = false
	velocity.x = 0.0
	if direcao != 0.0:
		_direcao = direcao
	_virar(_direcao)
	_tocar("atacando")
	if _sprite and impulso_no_ataque != 0.0:
		# Sem arte de ataque: o desenho dá um "bote" para frente e volta
		var duracao := _duracao_do_ataque()
		if _tween_ataque:
			_tween_ataque.kill()
		_tween_ataque = create_tween()
		_tween_ataque.tween_property(_sprite, "position:x", _posicao_sprite.x + impulso_no_ataque * _direcao, duracao * 0.4)
		_tween_ataque.tween_property(_sprite, "position:x", _posicao_sprite.x, duracao * 0.4)


func _atacar(jogador: CharacterBody2D) -> void:
	velocity.x = 0.0
	var duracao := _duracao_do_ataque()
	var tempo_golpe := minf(_tempo_do_quadro(quadro_do_golpe), duracao)

	if not _golpeou and _tempo_no_estado >= tempo_golpe:
		_golpeou = true
		# Só machuca se o protagonista ainda estiver ao alcance (dá para fugir/pular)
		if jogador:
			var dx := absf(_centro_do(jogador).x - _centro().x)
			var dy := absf(_centro_do(jogador).y - _centro().y)
			if dx <= distancia_ataque * 1.2 and dy <= 180.0 and jogador.has_method("levar_dano"):
				jogador.levar_dano(dano_ataque)

	if _tempo_no_estado >= duracao:
		estado = Estado.ANDANDO
		_tempo_no_estado = 0.0
		_pausa_ataque = tempo_entre_ataques
		_resetar_visual_ataque()


func _ficar_lento_andando(jogador: CharacterBody2D) -> void:
	# Continua andando na direção do protagonista, bem devagar
	if jogador:
		var dx := _centro_do(jogador).x - _centro().x
		if absf(dx) > 20.0:
			_direcao = signf(dx)
	_virar(_direcao)
	velocity.x = _direcao * velocidade * fator_lento
	if _tempo_no_estado >= _fim_lento:
		estado = Estado.ANDANDO
		_tempo_no_estado = 0.0
		if _sprite:
			_sprite.modulate = Color.WHITE
		_tocar("andando")


# ---------------------------------------------------------------------------
# ATRAVESSAR O PROTAGONISTA

# Depois que a lentidão acaba, só volta a bloquear quando o protagonista já saiu de dentro
# do inimigo (senão os dois ficariam "presos" um no outro).
func _devolver_colisao_se_afastou(jogador: CharacterBody2D) -> void:
	if not _atravessando:
		return
	if jogador == null:
		_atravessando = false
		return
	var dx := absf(_centro_do(jogador).x - _centro().x)
	var dy := absf(_centro_do(jogador).y - _centro().y)
	if dx > 170.0 or dy > 230.0:
		remove_collision_exception_with(jogador)
		jogador.remove_collision_exception_with(self)
		_atravessando = false


# ---------------------------------------------------------------------------
# AUXILIARES

func _achar_jogador() -> CharacterBody2D:
	if is_instance_valid(_jogador):
		return _jogador
	_jogador = get_tree().get_first_node_in_group("jogador") as CharacterBody2D
	return _jogador


func _centro() -> Vector2:
	return _colisor.global_position if _colisor else global_position


func _centro_do(jogador: CharacterBody2D) -> Vector2:
	if jogador.has_method("centro"):
		return jogador.centro()
	return jogador.global_position


# Há chão logo à frente? (evita cair em buracos ao perseguir)
func _tem_chao_a_frente(direcao: float) -> bool:
	if _colisor == null or not (_colisor.shape is RectangleShape2D):
		return true
	var forma := _colisor.shape as RectangleShape2D
	var meia_largura := forma.size.x * 0.5 * absf(_colisor.global_scale.x)
	var meia_altura := forma.size.y * 0.5 * absf(_colisor.global_scale.y)
	var origem := _colisor.global_position + Vector2(direcao * (meia_largura + 30.0), meia_altura - 10.0)
	var consulta := PhysicsRayQueryParameters2D.create(origem, origem + Vector2(0.0, 120.0))
	consulta.exclude = [get_rid()]
	consulta.collision_mask = 1
	return not get_world_2d().direct_space_state.intersect_ray(consulta).is_empty()


func _virar(direcao: float) -> void:
	if _sprite == null or direcao == 0.0:
		return
	if arte_olha_para_esquerda:
		_sprite.flip_h = direcao > 0.0
	else:
		_sprite.flip_h = direcao < 0.0


func _tem_animacao(nome: String) -> bool:
	return _sprite != null and _sprite.sprite_frames != null and _sprite.sprite_frames.has_animation(nome)


func _tocar(nome: String) -> void:
	if not _tem_animacao(nome):
		return
	if _sprite.animation != nome or not _sprite.is_playing():
		_sprite.play(nome)


func _duracao_do_ataque() -> float:
	if not _tem_animacao("atacando"):
		return 0.8
	var quadros := _sprite.sprite_frames
	return float(quadros.get_frame_count("atacando")) / maxf(quadros.get_animation_speed("atacando"), 0.1)


func _tempo_do_quadro(quadro: int) -> float:
	if not _tem_animacao("atacando"):
		return 0.4
	return float(quadro) / maxf(_sprite.sprite_frames.get_animation_speed("atacando"), 0.1)


func _resetar_visual_ataque() -> void:
	if _tween_ataque:
		_tween_ataque.kill()
	if _sprite:
		_sprite.position = _posicao_sprite
