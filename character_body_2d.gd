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
const GOLPES_PARA_ATRAVESSAR := 2       # depois de levar dano 2 vezes do mesmo cristal, passa por ele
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
# TINTA = VIDA (é a mesma barra)
const CUSTO_ESPIRRO := 5                # tinta gasta a cada espirro (tecla E)
const CUSTO_PULO_DUPLO := 5             # tinta gasta no pulo duplo
const POSICAO_BARRA := Vector2(30, 30)  # distância do canto de cima, à esquerda
const BarraTinta := preload("res://barra_tinta.gd")

# ---------------------------------------------------------------------------
# DASH (tecla Ctrl)
const DASH_VELOCIDADE := 1100.0
const DASH_DURACAO := 0.18      # segundos
const DASH_ESPERA := 0.6        # tempo até poder usar de novo

# ---------------------------------------------------------------------------
# POÇAS DE TINTA (criadas sozinhas em cada fase)
const PocaDeTinta := preload("res://poca_tinta.gd")
const BlocosOcultos := preload("res://blocos_ocultos.gd")
# Cenas em que os blocos marrom, vermelho e verde ficam invisíveis até a tinta passar
const CENAS_COM_BLOCOS_OCULTOS := ["res://cena2.tscn"]
const DISTANCIA_ENTRE_POCAS := 1700.0   # distância mínima entre duas poças
const PASSO_BUSCA_POCA := 150.0         # de quanto em quanto tenta achar chão

var _barra: Control
var _pulo_duplo_usado := false
var _dash_restante := 0.0
var _dash_direcao := 1.0
var _espera_dash := 0.0
var _acumulo_recarga := 0.0
var _proximo_som_recarga_ms := 0
var _zonas_cristal: Array[Sprite2D] = []
var _golpes_por_cristal := {}  # quantas vezes cada cristal já machucou (reinicia ao trocar de cena)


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
	# (get_gravity() ainda vale 0 no _ready, por isso lemos a gravidade direto das configurações)
	var gravidade := float(ProjectSettings.get_setting("physics/2d/default_gravity", 980.0))
	JUMP_VELOCITY = -sqrt(2.0 * gravidade * ALTURA_PULO)
	_configurar_teclas()
	_criar_animacoes()
	_posicao_inicial = global_position
	var camera := get_node_or_null("Camera2D") as Camera2D
	if camera:
		_limite_queda_y = camera.limit_bottom + MARGEM_QUEDA
	else:
		# Sem câmera na cena: usa um limite padrão abaixo do ponto inicial
		_limite_queda_y = _posicao_inicial.y + 2000.0
	_criar_barra_de_vida()
	_procurar_cristais()
	_espalhar_pocas()
	if get_parent().scene_file_path in CENAS_COM_BLOCOS_OCULTOS:
		get_parent().add_child.call_deferred(BlocosOcultos.new())


func _physics_process(delta: float) -> void:
	# Morrendo: não obedece aos botões, só cai se estiver no ar
	if _morrendo:
		if not is_on_floor():
			velocity += get_gravity() * delta
		velocity.x = 0.0
		move_and_slide()
		return

	_espera_dash = maxf(_espera_dash - delta, 0.0)
	if is_on_floor():
		_pulo_duplo_usado = false

	# Gravidade (não vale durante o dash)
	if not is_on_floor() and _dash_restante <= 0.0:
		velocity += get_gravity() * delta

	var direction := Input.get_axis("ui_left", "ui_right")

	# Pulo (barra de espaço) e pulo duplo
	if (Input.is_action_just_pressed("pular") or Input.is_action_just_pressed("ui_accept")) and not _espirrando:
		if is_on_floor():
			velocity.y = JUMP_VELOCITY
			Musica.efeito("pulo 1")
		elif not _pulo_duplo_usado:
			if _gastar_tinta(CUSTO_PULO_DUPLO):
				_pulo_duplo_usado = true
				velocity.y = JUMP_VELOCITY
				Musica.efeito("jump 2")
				if _sprite:
					_sprite.play("subindo")

	# Tecla E: espirrar tinta (só no chão e uma vez por vez). Gasta tinta.
	if Input.is_action_just_pressed("espirrar") and is_on_floor() and not _espirrando:
		if _gastar_tinta(CUSTO_ESPIRRO):
			_comecar_espirro()

	# Tecla Ctrl: dash para o lado em que está indo
	if Input.is_action_just_pressed("dash") and _espera_dash <= 0.0 and _dash_restante <= 0.0 and not _espirrando:
		_comecar_dash(direction)

	# Espirrando: o protagonista fica parado
	if _espirrando:
		direction = 0.0

	if _dash_restante > 0.0:
		_dash_restante -= delta
		velocity.x = _dash_direcao * DASH_VELOCIDADE
		velocity.y = 0.0
		direction = _dash_direcao
	elif direction:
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
		var colisao := get_slide_collision(i)
		var corpo := colisao.get_collider() as CollisionObject2D
		if corpo and corpo.is_in_group(GRUPO_ARMADILHA_CRISTAL):
			if levar_dano(DANO_CRISTAL):
				_registrar_golpe_de_cristal(corpo, colisao.get_collider_shape_index())
	# Cristais que são só desenho (sem colisão) também machucam ao encostar
	var meu_retangulo := Rect2(centro() - Vector2(30.0, 55.0), Vector2(60.0, 110.0))
	for cristal in _zonas_cristal:
		if not is_instance_valid(cristal):
			continue
		if _area_do_cristal(cristal).intersects(meu_retangulo):
			if levar_dano(DANO_CRISTAL):
				_golpes_por_cristal[cristal.get_instance_id()] = int(_golpes_por_cristal.get(cristal.get_instance_id(), 0)) + 1
				if _golpes_por_cristal[cristal.get_instance_id()] >= GOLPES_PARA_ATRAVESSAR:
					_zonas_cristal.erase(cristal)  # já pode atravessar este
			break


# Conta os golpes de cada cristal. No 2º golpe do MESMO cristal, a colisão dele é desligada
# e o protagonista passa a atravessá-lo.
func _registrar_golpe_de_cristal(corpo: CollisionObject2D, indice_da_forma: int) -> void:
	var dono := corpo.shape_find_owner(indice_da_forma)
	var chave := "%d_%d" % [corpo.get_instance_id(), dono]
	_golpes_por_cristal[chave] = int(_golpes_por_cristal.get(chave, 0)) + 1
	if _golpes_por_cristal[chave] >= GOLPES_PARA_ATRAVESSAR:
		corpo.shape_owner_set_disabled.call_deferred(dono, true)


# Procura os cristais da cena. Os que já têm colisão própria (um StaticBody2D filho ou pai)
# passam a causar dano pelo contato real; só os que são puro desenho entram na lista
# _zonas_cristal, que usa uma área pequena no meio do cristal.
func _procurar_cristais() -> void:
	_zonas_cristal.clear()
	_coletar_cristais(get_parent())


func _coletar_cristais(no: Node) -> void:
	if no == null:
		return
	var desenho := no as Sprite2D
	if desenho and desenho.texture and desenho.texture.resource_path.contains("armadilha.cristal"):
		if not _cristal_tem_colisao(desenho):
			_zonas_cristal.append(desenho)
	for filho in no.get_children():
		_coletar_cristais(filho)


# true se o cristal já tem corpo de colisão (e, nesse caso, marca o corpo como armadilha).
func _cristal_tem_colisao(desenho: Sprite2D) -> bool:
	var tem := false
	var ancestral := desenho.get_parent()
	while ancestral != null and ancestral != get_parent():
		if ancestral is StaticBody2D:
			ancestral.add_to_group(GRUPO_ARMADILHA_CRISTAL)
			tem = true
		ancestral = ancestral.get_parent()
	for filho in desenho.get_children():
		if filho is StaticBody2D:
			filho.add_to_group(GRUPO_ARMADILHA_CRISTAL)
			tem = true
	return tem


# Área de dano do cristal sem colisão: só a parte realmente desenhada da imagem (cerca de
# 27% x 28% dela, no meio), um pouco apertada. O resto da imagem é transparente.
const AREA_DESENHADA_DO_CRISTAL := Rect2(0.4325, 0.3149, 0.2711, 0.2754)  # fração da imagem

func _area_do_cristal(cristal: Sprite2D) -> Rect2:
	var tamanho := cristal.texture.get_size()
	var local := Rect2(
		-tamanho * 0.5 + AREA_DESENHADA_DO_CRISTAL.position * tamanho,
		AREA_DESENHADA_DO_CRISTAL.size * tamanho)
	var caixa: Rect2 = cristal.get_global_transform() * local
	return caixa.grow_individual(-caixa.size.x * 0.1, -caixa.size.y * 0.15, -caixa.size.x * 0.1, 0.0)


# Tira vida do jogador. Outros scripts (inimigos, por exemplo) também podem chamar:
#   corpo.levar_dano(10)
# Devolve true se o dano foi aplicado (false se estava protegido).
func levar_dano(dano: int) -> bool:
	if _morrendo or Time.get_ticks_msec() < _invulneravel_ate_ms:
		return false  # ainda protegido do último golpe

	vida_atual = maxi(vida_atual - dano, 0)
	_invulneravel_ate_ms = Time.get_ticks_msec() + int(TEMPO_INVULNERAVEL * 1000.0)
	_atualizar_barra()
	Musica.efeito("atingido")
	_piscar()

	if vida_atual <= 0:
		_morrer()
	return true


# Vida zerada: mostra a barra vazia um instante e renasce.
func _morrer() -> void:
	_morrendo = true
	_espirrando = false
	_dash_restante = 0.0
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
	_sprite.speed_scale = 2.2 if _dash_restante > 0.0 else 1.0
	if _dash_restante > 0.0:
		_tocar_animacao("andando")
		return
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

# Cria as ações de teclado por código (assim não precisa mexer no project.godot):
#   pular = barra de espaço | espirrar = E | dash = Ctrl
func _configurar_teclas() -> void:
	_criar_acao("pular", KEY_SPACE)
	_criar_acao("espirrar", KEY_E)
	_criar_acao("dash", KEY_CTRL)


func _criar_acao(nome: String, tecla: Key) -> void:
	if InputMap.has_action(nome):
		return
	InputMap.add_action(nome)
	var evento := InputEventKey.new()
	evento.physical_keycode = tecla
	InputMap.action_add_event(nome, evento)


# Tira tinta. Se não sobrar pelo menos 1 ponto de vida depois, não deixa (não se mata sozinho).
func _gastar_tinta(custo: int) -> bool:
	if vida_atual <= custo:
		if _barra:
			_barra.avisar()
		return false
	vida_atual -= custo
	_atualizar_barra()
	return true


# Chamado pelas poças de tinta enquanto o protagonista está em cima delas.
# Devolve quanto de tinta realmente entrou (a poça usa isso para saber quanto ainda tem).
func recarregar(quantidade: float) -> float:
	if _morrendo or vida_atual >= VIDA_MAXIMA:
		return 0.0
	quantidade = minf(quantidade, float(VIDA_MAXIMA - vida_atual))
	_acumulo_recarga += quantidade
	var inteiros := int(_acumulo_recarga)
	if inteiros > 0:
		_acumulo_recarga -= inteiros
		vida_atual = mini(vida_atual + inteiros, VIDA_MAXIMA)
		_atualizar_barra()
	if Time.get_ticks_msec() >= _proximo_som_recarga_ms:
		_proximo_som_recarga_ms = Time.get_ticks_msec() + 450
		Musica.efeito("recarga")
	return quantidade


func _comecar_dash(direction: float) -> void:
	# direção: a que está apertando; senão a que já estava indo; senão para onde olha
	if direction != 0.0:
		_dash_direcao = signf(direction)
	elif absf(velocity.x) > 10.0:
		_dash_direcao = signf(velocity.x)
	else:
		_dash_direcao = _direcao_olhar
	_direcao_olhar = _dash_direcao
	_dash_restante = DASH_DURACAO
	_espera_dash = DASH_ESPERA
	Musica.passos(false)
	Musica.efeito("dash")


# Procura chão em vários pontos da fase e coloca poças de tinta nele.
func _espalhar_pocas() -> void:
	# espera a física da cena "assentar" para os raios enxergarem o chão
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	var camera := get_node_or_null("Camera2D") as Camera2D
	var x := centro().x + 500.0
	var x_fim := (camera.limit_right if camera else int(x) + 4000) - 400.0
	var altura_busca := centro().y - 100.0
	var ultimo_x := -INF
	var espaco := get_world_2d().direct_space_state

	while x <= x_fim:
		if x - ultimo_x >= DISTANCIA_ENTRE_POCAS:
			var ponto := _achar_chao_livre(espaco, x, altura_busca)
			if ponto != Vector2.INF:
				var poca := PocaDeTinta.new()
				poca.position = ponto
				var cena := get_parent()
				cena.add_child(poca)
				cena.move_child(poca, get_index())  # desenha logo atrás do protagonista
				ultimo_x = x
		x += PASSO_BUSCA_POCA


# Retorna o ponto do chão em x (ou Vector2.INF se não der para colocar poça ali).
func _achar_chao_livre(espaco: PhysicsDirectSpaceState2D, x: float, y_inicial: float) -> Vector2:
	var inicio := Vector2(x, y_inicial)
	# o ponto de partida não pode estar dentro de uma rocha
	var consulta_ponto := PhysicsPointQueryParameters2D.new()
	consulta_ponto.position = inicio
	consulta_ponto.collision_mask = 1
	consulta_ponto.exclude = [get_rid()]
	if not espaco.intersect_point(consulta_ponto, 1).is_empty():
		return Vector2.INF
	var raio := PhysicsRayQueryParameters2D.create(inicio, inicio + Vector2(0.0, 1500.0))
	raio.collision_mask = 1
	raio.exclude = [get_rid()]
	var acerto := espaco.intersect_ray(raio)
	if acerto.is_empty():
		return Vector2.INF  # buraco
	if not (acerto.collider is StaticBody2D):
		return Vector2.INF
	if (acerto.normal as Vector2).y > -0.85:
		return Vector2.INF  # chão inclinado ou parede
	var ponto: Vector2 = acerto.position
	# longe de cristais
	for cristal in _zonas_cristal:
		if is_instance_valid(cristal) and _area_do_cristal(cristal).grow(220.0).has_point(ponto):
			return Vector2.INF
	return ponto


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
	Musica.efeito("disparo")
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

	_barra = BarraTinta.new()
	_barra.position = POSICAO_BARRA
	camada.add_child(_barra)
	_atualizar_barra()


func _atualizar_barra() -> void:
	_barra.definir(float(vida_atual), float(VIDA_MAXIMA))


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
