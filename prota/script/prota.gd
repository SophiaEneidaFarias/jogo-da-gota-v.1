extends CharacterBody2D  # o script controla um corpo que se move e colide

# Referência ao sprite animado (preenchida quando o nó entra na cena)
@onready var anim: AnimatedSprite2D = $AnimatedSprite2D

const SPEED = 300.0            # velocidade ao andar (pixels por segundo)
const JUMP_VELOCITY = -400.0   # força do pulo (negativo = para cima)
const SLIDE_SPEED = 500.0      # velocidade do deslize
const SLIDE_TIME = 0.5         # duração do deslize em segundos
const SNEEZE_TIME = 0.8        # duração do espirro em segundos

# Indicam se o personagem está no meio de uma ação
var is_sliding := false
var is_sneezing := false


# Roda a cada quadro de física (60 vezes por segundo, por padrão)
func _physics_process(delta: float) -> void:
	# Aplica a gravidade enquanto está no ar
	if not is_on_floor():
		velocity += get_gravity() * delta

	# Durante o deslize ou espirro, só move o corpo e ignora os comandos
	if is_sliding or is_sneezing:
		move_and_slide()
		return  # sai da função aqui

	# Tecla Q: desliza, apenas se estiver no chão
	if Input.is_action_just_pressed("slide") and is_on_floor():
		slide()
		return

	# Tecla E: espirra, apenas se estiver no chão
	if Input.is_action_just_pressed("sneeze") and is_on_floor():
		sneeze()
		return

	# Pulo, apenas se estiver no chão
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY

	# Direção: -1 (esquerda), 0 (parado) ou 1 (direita) no teclado
	var direction := Input.get_axis("left", "right")
	if direction:
		velocity.x = direction * SPEED
		anim.flip_h = direction < 0  # espelha o sprite ao ir para a esquerda
	else:
		velocity.x = move_toward(velocity.x, 0, SPEED)  # para o personagem

	# Escolhe a animação conforme o estado
	if not is_on_floor():
		anim.play("jump")
	elif direction:
		anim.play("walk")
	else:
		anim.play("idle")

	# Move o personagem e trata as colisões
	move_and_slide()


# Executa o deslize
func slide() -> void:
	is_sliding = true  # bloqueia outros comandos
	# Desliza para o lado em que o personagem está olhando
	velocity.x = -SLIDE_SPEED if anim.flip_h else SLIDE_SPEED
	anim.play("slide")
	# Espera o tempo do deslize sem travar o jogo
	await get_tree().create_timer(SLIDE_TIME).timeout
	is_sliding = false  # libera os comandos


# Executa o espirro
func sneeze() -> void:
	is_sneezing = true  # bloqueia outros comandos
	velocity.x = 0      # fica parado enquanto espirra
	anim.play("sneeze")
	# Espera o tempo do espirro
	await get_tree().create_timer(SNEEZE_TIME).timeout
	is_sneezing = false  # libera os comandos
