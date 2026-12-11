extends CharacterBody2D


const SPEED = 380.0              # velocidade andando (era 300)
# Altura do pulo, em pixels. A borracha tem ~270 px de altura; com 340 o
# protagonista passa por cima dela com folga. Para pular mais/menos, mude aqui.
const ALTURA_PULO := 340.0
var JUMP_VELOCITY := -800.0      # calculado em _ready() a partir da ALTURA_PULO

# ---------------------------------------------------------------------------
# QUEDA
# Se o jogador passar da borda de baixo da fase + esta margem (em pixels),
# ele renasce. A borda de baixo é o "Limit Bottom" do Camera2D de cada cena.
const MARGEM_QUEDA := 400.0

# ---------------------------------------------------------------------------
# VIDA
const VIDA_MAXIMA := 100
const DANO_CRISTAL := 20                # dano da armadilha de cristal
const TEMPO_INVULNERAVEL := 1.0         # segundos sem levar dano depois de ser atingido
const ESPERA_ANTES_DE_RENASCER := 1.4   # tempo da animação de morte antes de renascer

# "static": a vida fica guardada no script, e não na cena. Assim ela continua a
# mesma quando o jogador passa pelo portal para a próxima cena.
static var vida_atual: int = VIDA_MAXIMA

# Qualquer objeto do grupo abaixo causa dano ao encostar no jogador.
# Para uma nova armadilha: na Godot, selecione o nó > aba Nó (Node) > Grupos (Groups)
# e adicione o grupo "armadilha_cristal".
const GRUPO_ARMADILHA_CRISTAL := "armadilha_cristal"

# ---------------------------------------------------------------------------
# BARRA DE VIDA (fica fixa no canto da tela)
# Os arquivos de imagem têm o nome da vida PERDIDA: "-20hp.png" = perdeu 20.
const PASTA_BARRA := "res://protagonista/barra-de-vida-e-tinta/"
const PERDAS_DA_BARRA := [5, 10, 20, 30, 40, 50, 60, 70, 80, 90, 95]
const ESCALA_BARRA := 2.5               # tamanho da barra na tela (maior = mais larga)
const POSICAO_BARRA := Vector2(30, 30)  # distância do canto de cima, à esquerda
# As imagens são 150x150, mas a barra desenhada começa no pixel (7, 53) delas.
const TAMANHO_IMAGEM_BARRA := Vector2(150, 150)
const INICIO_BARRA_NA_IMAGEM := Vector2(7, 53)

var _barra: TextureRect

# ---------------------------------------------------------------------------
# ANIMAÇÕES
# As imagens reduzidas ficam em res://protagonista/anim/ (cópias menores dos
# desenhos de prota.andando, prota.pulando, prota.espirrando e prota.morrendo).
const PASTA_ANIM := "res://protagonista/anim/"
const ESCALA_SPRITE := 0.338            # tamanho do desenho na tela
const DISTANCIA_CENTRO_ATE_PES := 346.0 # pixels da imagem, do centro até os pés
const FPS_ESPIRRO := 14.0
const QUADRO_DO_ESPIRRO := 3            # o jato sai no 4º quadro (conta a partir de 0)
const BOCA_DO_PROTAGONISTA := Vector2(60.0, -29.0)  # de onde sai a tinta, em relação ao centro do desenho

const ProjetilTinta := preload("res://projetil_tinta.gd")

var _sprite: AnimatedSprite2D
var _direcao_olhar := 1.0               # 1 = olhando para a direita
var _espirrando := false
var _jato_lancado := false

# ---------------------------------------------------------------------------
# SONS
var _estava_no_chao := true

# ---------------------------------------------------------------------------
# ESTADO
# Onde o jogador renasce: a posição em que ele começa a cena.
var _posicao_inicial := Vector2.ZERO
var _limite_queda_y := 0.0
var _invulneravel_ate_ms := 0
var _morrendo := false
var _tween_piscar: Tween


func _ready() -> void:
	add_to_group("jogador")  # os inimigos e a tinta procuram o protagonista por este grupo
	JUMP_VELOCITY = -sqrt(2.0 * get_gravity().length() * ALTURA_PULO)
	_configurar_tecla_espirrar()
	_criar_animacoes()
	_posicao_inicial = global_position
	var camera := get_node_or_null("Camera2D") as Camera2D
	if camera:
		_limite_queda_y = camera.limit_bottom + MARGEM_QUEDA
	else:
		# Sem câmera na cena: usa um limite padrão abaixo do ponto inicial
		_limite_queda_y = _posicao_inicial.y + 2000.0
	_criar_barra_de_vida()


func _physics_process(delta: float) -> void:
	# Morrendo: não obedece aos botões, só cai se estiver no ar
	if _morrendo:
		if not is_on_floor():
			velocity += get_gravity() * delta
		velocity.x = 0.0
		move_and_slide()
		return

	# Add the gravity.
	if not is_on_floor():
		velocity += get_gravity() * delta

	# Handle jump.
	if Input.is_action_just_pressed("ui_accept") and is_on_floor() and not _espirrando:
		velocity.y = JUMP_VELOCITY
		Musica.efeito("pulo 1")

	# Get the input direction and handle the movement/deceleration.
	# As good practice, you should replace UI actions with custom gameplay actions.
	var direction := Input.get_axis("ui_left", "ui_right")

	# Tecla E: espirrar tinta (só no chão e uma vez por vez)
	if Input.is_action_just_pressed("espirrar") and is_on_floor() and not _espirrando:
		_comecar_espirro()

	# Espirrando: o protagonista fica parado
	if _espirrando:
		direction = 0.0

	if direction:
		velocity.x = direction * SPEED
		_direcao_olhar = signf(direction)
	else:
		velocity.x = move_toward(velocity.x, 0, SPEED)

	move_and_slide()

	# Caiu para fora da fase: volta ao início da cena com a vida cheia
	if global_position.y > _limite_queda_y:
		_renascer()
		return

	_verificar_armadilhas()
	_tocar_sons(direction)
	_atualizar_animacao(direction)


# ---------------------------------------------------------------------------
# DANO

# Olha em que o jogador encostou neste frame. Se for uma armadilha de cristal, leva dano.
func _verificar_armadilhas() -> void:
	for i in get_slide_collision_count():
		var corpo := get_slide_collision(i).get_collider() as Node
		if corpo and corpo.is_in_group(GRUPO_ARMADILHA_CRISTAL):
			levar_dano(DANO_CRISTAL)


# Tira vida do jogador. Outros scripts (inimigos, por exemplo) também podem chamar:
#   corpo.levar_dano(10)
func levar_dano(dano: int) -> void:
	if _morrendo or Time.get_ticks_msec() < _invulneravel_ate_ms:
		return  # ainda protegido do último golpe

	vida_atual = maxi(vida_atual - dano, 0)
	_invulneravel_ate_ms = Time.get_ticks_msec() + int(TEMPO_INVULNERAVEL * 1000.0)
	_atualizar_barra()
	Musica.efeito("atingido")
	_piscar()

	if vida_atual <= 0:
		_morrer()


# Vida zerada: mostra a barra vazia um instante e renasce.
func _morrer() -> void:
	_morrendo = true
	_espirrando = false
	velocity.x = 0.0
	Musica.passos(false)
	_tocar_animacao("morrendo")
	await get_tree().create_timer(ESPERA_ANTES_DE_RENASCER).timeout
	if not is_inside_tree():
		return
	_renascer()


# Leva o jogador de volta ao início da cena em que ele está, com a vida cheia.
func _renascer() -> void:
	global_position = _posicao_inicial
	velocity = Vector2.ZERO
	vida_atual = VIDA_MAXIMA
	_invulneravel_ate_ms = 0
	_morrendo = false
	_espirrando = false
	_tocar_animacao("parado")
	if _tween_piscar:
		_tween_piscar.kill()
	modulate.a = 1.0
	_atualizar_barra()
	var camera := get_node_or_null("Camera2D") as Camera2D
	if camera:
		camera.reset_smoothing()  # a câmera acompanha na hora, sem "deslizar"


# Faz o jogador piscar enquanto está protegido.
func _piscar() -> void:
	if _tween_piscar:
		_tween_piscar.kill()
	_tween_piscar = create_tween()
	_tween_piscar.set_loops(int(TEMPO_INVULNERAVEL / 0.2))
	_tween_piscar.tween_property(self, "modulate:a", 0.3, 0.1)
	_tween_piscar.tween_property(self, "modulate:a", 1.0, 0.1)


# ---------------------------------------------------------------------------
# ANIMAÇÕES

# Esconde o desenho antigo e monta um AnimatedSprite2D com todas as animações.
func _criar_animacoes() -> void:
	var antigo := get_node_or_null("Sprite2D")
	if antigo:
		antigo.visible = false

	var quadros := SpriteFrames.new()
	quadros.remove_animation("default")
	_nova_animacao(quadros, "parado", 1.0, true, ["parado"])
	_nova_animacao(quadros, "andando", 20.0, true, _nomes("andando_", 15))
	# Pulo: subindo para na bolinha; caindo para no último quadro
	_nova_animacao(quadros, "subindo", 20.0, false, _nomes("subindo_", 3))
	_nova_animacao(quadros, "caindo", 12.0, false, _nomes("caindo_", 2))
	_nova_animacao(quadros, "espirrando", FPS_ESPIRRO, false, _nomes("espirrando_", 9))
	_nova_animacao(quadros, "morrendo", 6.0, false, _nomes("morrendo_", 6))

	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = quadros
	_sprite.scale = Vector2(ESCALA_SPRITE, ESCALA_SPRITE)
	_sprite.position = _posicao_do_desenho()
	add_child(_sprite)
	_sprite.play("parado")
	_sprite.frame_changed.connect(_ao_mudar_quadro)
	_sprite.animation_finished.connect(_ao_terminar_animacao)


func _nomes(prefixo: String, quantidade: int) -> Array:
	var lista: Array = []
	for i in range(1, quantidade + 1):
		lista.append("%s%d" % [prefixo, i])
	return lista


func _nova_animacao(quadros: SpriteFrames, nome: String, fps: float, repetir: bool, arquivos: Array) -> void:
	quadros.add_animation(nome)
	quadros.set_animation_speed(nome, fps)
	quadros.set_animation_loop(nome, repetir)
	for arquivo in arquivos:
		quadros.add_frame(nome, load(PASTA_ANIM + arquivo + ".png") as Texture2D)


# Coloca o desenho com os pés na base do colisor (cada cena tem um colisor diferente).
func _posicao_do_desenho() -> Vector2:
	var base := -INF
	var centro_x := 0.0
	var achou := false
	for filho in get_children():
		var colisor := filho as CollisionShape2D
		if colisor == null or colisor.shape == null:
			continue
		if not achou:
			centro_x = colisor.position.x
			achou = true
		base = maxf(base, colisor.position.y + _meia_altura_da_forma(colisor.shape) * colisor.scale.y)
	if not achou:
		return Vector2(-249.0, 149.0)
	return Vector2(centro_x, base - DISTANCIA_CENTRO_ATE_PES * ESCALA_SPRITE + 6.0)


func _meia_altura_da_forma(forma: Shape2D) -> float:
	if forma is CircleShape2D:
		return (forma as CircleShape2D).radius
	if forma is RectangleShape2D:
		return (forma as RectangleShape2D).size.y * 0.5
	if forma is CapsuleShape2D:
		return (forma as CapsuleShape2D).height * 0.5
	if forma is ConvexPolygonShape2D:
		var maior := 0.0
		for ponto in (forma as ConvexPolygonShape2D).points:
			maior = maxf(maior, ponto.y)
		return maior
	return 80.0


func _tocar_animacao(nome: String) -> void:
	if _sprite and (_sprite.animation != nome or not _sprite.is_playing()):
		_sprite.play(nome)


# Escolhe qual animação mostrar neste momento.
func _atualizar_animacao(direction: float) -> void:
	if _sprite == null:
		return
	_sprite.flip_h = _direcao_olhar < 0.0
	if _espirrando:
		return  # a animação de espirro toca até o fim
	if not is_on_floor():
		_tocar_animacao("subindo" if velocity.y < 0.0 else "caindo")
	elif direction != 0.0:
		_tocar_animacao("andando")
	else:
		_tocar_animacao("parado")


# ---------------------------------------------------------------------------
# ESPIRRAR TINTA (tecla E)

# Cria a ação "espirrar" ligada à tecla E (assim não precisa mexer no project.godot).
func _configurar_tecla_espirrar() -> void:
	if InputMap.has_action("espirrar"):
		return
	InputMap.add_action("espirrar")
	var evento := InputEventKey.new()
	evento.physical_keycode = KEY_E
	InputMap.action_add_event("espirrar", evento)


func _comecar_espirro() -> void:
	_espirrando = true
	_jato_lancado = false
	velocity.x = 0.0
	Musica.passos(false)
	_sprite.play("espirrando")


# Chamado a cada troca de quadro: quando chega no quadro do jato, lança a tinta.
func _ao_mudar_quadro() -> void:
	if _sprite.animation == "espirrando" and _sprite.frame >= QUADRO_DO_ESPIRRO and not _jato_lancado:
		_jato_lancado = true
		_lancar_tinta()


func _ao_terminar_animacao() -> void:
	if _sprite.animation == "espirrando":
		_espirrando = false


func _lancar_tinta() -> void:
	var tinta := ProjetilTinta.new()
	tinta.direcao = _direcao_olhar
	var boca := Vector2(BOCA_DO_PROTAGONISTA.x * _direcao_olhar, BOCA_DO_PROTAGONISTA.y)
	tinta.global_position = to_global(_sprite.position + boca)
	get_parent().add_child(tinta)


# Posição do centro do corpo (os inimigos usam para medir a distância).
func centro() -> Vector2:
	var colisor := get_node_or_null("CollisionShape2D") as Node2D
	return colisor.global_position if colisor else global_position


# ---------------------------------------------------------------------------
# BARRA DE VIDA

func _criar_barra_de_vida() -> void:
	var camada := CanvasLayer.new()  # CanvasLayer = desenha fixo na tela, sem seguir a câmera
	camada.layer = 10
	add_child(camada)

	_barra = TextureRect.new()
	_barra.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_barra.stretch_mode = TextureRect.STRETCH_SCALE
	_barra.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_barra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_barra.size = TAMANHO_IMAGEM_BARRA * ESCALA_BARRA
	_barra.position = POSICAO_BARRA - INICIO_BARRA_NA_IMAGEM * ESCALA_BARRA
	camada.add_child(_barra)
	_atualizar_barra()


func _atualizar_barra() -> void:
	_barra.texture = load(_arquivo_da_barra(vida_atual)) as Texture2D


# Escolhe a imagem pela vida perdida: usa o maior valor da lista que já foi atingido.
# Ex.: perdeu 20 -> "-20hp.png"; perdeu 100 (vida 0) -> "sem vida.png".
func _arquivo_da_barra(vida: int) -> String:
	if vida <= 0:
		return PASTA_BARRA + "sem vida.png"
	var perdida := VIDA_MAXIMA - vida
	var escolhida := 0
	for passo in PERDAS_DA_BARRA:
		if perdida >= passo:
			escolhida = passo
	if escolhida == 0:
		return PASTA_BARRA + "vida cheia.png"
	if escolhida == 90:
		return PASTA_BARRA + "-90.png"  # este arquivo não tem "hp" no nome
	return PASTA_BARRA + "-%dhp.png" % escolhida


# ---------------------------------------------------------------------------
# SONS

# Aterrissagem e passos. Fica separado para não misturar com o movimento.
func _tocar_sons(direction: float) -> void:
	var no_chao := is_on_floor()

	# Som ao pousar no chão (aterrissar 2 tem ~1 s; o "aterrissar" tem 18 s)
	if no_chao and not _estava_no_chao:
		Musica.efeito("aterrissar 2")
	_estava_no_chao = no_chao

	# Passos em loop enquanto anda no chão; para ao parar ou ao pular
	Musica.passos(no_chao and direction != 0.0)


# Se a cena for trocada ou fechada enquanto o jogador anda, desliga os passos.
func _exit_tree() -> void:
	Musica.passos(false)
