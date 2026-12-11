extends Area2D
# POÇA DE TINTA: enquanto o protagonista fica em cima dela, a tinta/vida sobe.
#
# É criada automaticamente em todas as fases pelo character_body_2d.gd
# (veja _espalhar_pocas). Para colocar uma poça NO LUGAR que você quiser:
#   1. Adicione um nó Area2D na cena e arraste este script para ele.
#   2. Posicione o nó no chão (o ponto do nó é a superfície do chão, no meio da poça).

const TAXA_RECARGA := 15.0   # pontos de tinta recuperados por segundo
const LARGURA := 280.0       # largura da poça em pixels
const ALTURA := 22.0         # altura do desenho
const CURA_TOTAL := 60.0     # a poça cura 60 no total e depois some

var _reserva := CURA_TOTAL
var _sumindo := false


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1       # enxerga o protagonista (camada 1)
	monitoring = true

	# área que "recarrega": um retângulo logo acima da superfície do chão
	var forma := CollisionShape2D.new()
	var retangulo := RectangleShape2D.new()
	retangulo.size = Vector2(LARGURA * 0.8, 70.0)
	forma.shape = retangulo
	forma.position = Vector2(0.0, -30.0)
	add_child(forma)

	_desenhar()


func _physics_process(delta: float) -> void:
	if _sumindo:
		return
	for corpo in get_overlapping_bodies():
		if corpo.is_in_group("jogador") and corpo.has_method("recarregar"):
			# recarregar() devolve quanto realmente foi curado (0 se a vida já está cheia)
			_reserva -= float(corpo.recarregar(minf(TAXA_RECARGA * delta, _reserva)))
	# a poça vai encolhendo conforme é usada
	scale.x = lerpf(0.35, 1.0, clampf(_reserva / CURA_TOTAL, 0.0, 1.0))
	if _reserva <= 0.01:
		_sumir()


func _sumir() -> void:
	_sumindo = true
	monitoring = false
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.5)
	tween.tween_callback(queue_free)


func _desenhar() -> void:
	# borda azulada, poça escura e um brilho: três elipses achatadas
	add_child(_elipse(LARGURA * 0.54, ALTURA * 0.62, Color(0.2, 0.3, 0.75, 0.95), Vector2(0, -2)))
	add_child(_elipse(LARGURA * 0.50, ALTURA * 0.50, Color(0.03, 0.03, 0.09, 1.0), Vector2(0, -2)))
	add_child(_elipse(LARGURA * 0.22, ALTURA * 0.16, Color(0.75, 0.85, 1.0, 0.35), Vector2(-LARGURA * 0.12, -6)))

	# a poça "respira" bem de leve
	var tween := create_tween().set_loops()
	tween.tween_property(self, "scale:y", 1.12, 0.9).set_trans(Tween.TRANS_SINE)
	tween.tween_property(self, "scale:y", 1.0, 0.9).set_trans(Tween.TRANS_SINE)


func _elipse(raio_x: float, raio_y: float, cor: Color, deslocamento: Vector2) -> Polygon2D:
	var pontos := PackedVector2Array()
	for i in range(32):
		var angulo := TAU * float(i) / 32.0
		pontos.append(Vector2(cos(angulo) * raio_x, sin(angulo) * raio_y) + deslocamento)
	var poligono := Polygon2D.new()
	poligono.polygon = pontos
	poligono.color = cor
	return poligono
