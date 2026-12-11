extends Node
# BLOCOS OCULTOS (cena 2)
# Deixa os blocos marrom, vermelho e verde invisíveis. Quando a tinta do protagonista
# encosta num deles, o bloco aparece (na versão da pasta "blocos com tinta") por 1 segundo.
# Os blocos continuam sólidos o tempo todo: só a imagem some.
#
# É criado pelo character_body_2d.gd, só nas cenas listadas em CENAS_COM_BLOCOS_OCULTOS lá.

const TEMPO_VISIVEL := 1.0  # segundos que o bloco fica aparecendo
const PASTA := "res://krita/blocos e armadilhas/"
# imagem normal  ->  imagem com tinta
const BLOCOS := {
	"blocos/marrom.png": "blocos com tinta/marrrom.tinta.png",
	"blocos/vermelho.png": "blocos com tinta/vermelho.tinta.png",
	"blocos/verde.png": "blocos com tinta/verde.tinta.png",
}

var _blocos: Array[Dictionary] = []


func _ready() -> void:
	add_to_group("gerente_blocos")
	_procurar(get_parent())


func _procurar(no: Node) -> void:
	var desenho := no as Sprite2D
	if desenho and desenho.texture:
		for normal in BLOCOS:
			if desenho.texture.resource_path == PASTA + normal:
				_esconder(desenho, load(PASTA + BLOCOS[normal]) as Texture2D)
	for filho in no.get_children():
		_procurar(filho)


func _esconder(desenho: Sprite2D, com_tinta: Texture2D) -> void:
	_blocos.append({
		"sprite": desenho,
		"normal": desenho.texture,
		"tinta": com_tinta,
		"area": _area_desenhada(desenho),
		"restante": 0.0,
	})
	desenho.visible = false


# Parte da imagem que realmente tem desenho (a imagem inteira tem muita margem transparente).
func _area_desenhada(desenho: Sprite2D) -> Rect2:
	var tamanho := desenho.texture.get_size()
	var usado := Rect2i(Vector2i.ZERO, Vector2i(tamanho))
	var imagem := desenho.texture.get_image()
	if imagem:
		usado = imagem.get_used_rect()
	var origem := -tamanho * 0.5 if desenho.centered else Vector2.ZERO
	return Rect2(Vector2(usado.position) + origem + desenho.offset, Vector2(usado.size))


# Chamado pela tinta: se o ponto está em cima de um bloco oculto, ele aparece.
func tinta_passou(ponto: Vector2, raio: float) -> void:
	for bloco in _blocos:
		var desenho := bloco["sprite"] as Sprite2D
		if not is_instance_valid(desenho):
			continue
		var caixa: Rect2 = desenho.get_global_transform() * (bloco["area"] as Rect2)
		if caixa.grow(raio).has_point(ponto):
			desenho.texture = bloco["tinta"]
			desenho.visible = true
			bloco["restante"] = TEMPO_VISIVEL  # tinta de novo = recomeça a contar


func _process(delta: float) -> void:
	for bloco in _blocos:
		if bloco["restante"] <= 0.0:
			continue
		bloco["restante"] -= delta
		if bloco["restante"] <= 0.0:
			var desenho := bloco["sprite"] as Sprite2D
			if is_instance_valid(desenho):
				desenho.visible = false
				desenho.texture = bloco["normal"]
