extends Control
# Barra de TINTA / VIDA desenhada por código (fica no canto da tela).
# É criada pelo character_body_2d.gd. Tem linhas de graduação a cada 10 pontos
# (as maiores a cada 50), números 0 / 50 / 100 e o valor exato escrito dentro dela.

const LARGURA_BARRA := 440.0
const ALTURA_BARRA := 30.0
const PASSO_LINHA := 10.0       # uma linha de graduação a cada 10 pontos
const PASSO_LINHA_GRANDE := 50.0

const COR_FUNDO := Color(0.05, 0.05, 0.09, 0.85)
const COR_BORDA := Color(0.95, 0.95, 1.0, 1.0)
const COR_TINTA := Color(0.18, 0.32, 0.9, 1.0)
const COR_TINTA_BAIXA := Color(0.9, 0.2, 0.2, 1.0)
const COR_AVISO := Color(1.0, 0.85, 0.2, 1.0)

var valor := 100.0
var maximo := 100.0
var _aviso := 0.0  # > 0 = a borda pisca em amarelo ("sem tinta!")


func _ready() -> void:
	custom_minimum_size = Vector2(LARGURA_BARRA + 8.0, 78.0)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func definir(novo_valor: float, novo_maximo: float) -> void:
	valor = novo_valor
	maximo = novo_maximo
	queue_redraw()


# Faz a borda piscar (usado quando falta tinta para espirrar ou dar o pulo duplo).
func avisar() -> void:
	_aviso = 0.5
	queue_redraw()


func _process(delta: float) -> void:
	if _aviso > 0.0:
		_aviso = maxf(_aviso - delta, 0.0)
		queue_redraw()


func _draw() -> void:
	var fonte := ThemeDB.fallback_font
	var area := Rect2(4.0, 4.0, LARGURA_BARRA, ALTURA_BARRA)
	var proporcao := clampf(valor / maximo, 0.0, 1.0)

	# fundo e tinta
	draw_rect(area, COR_FUNDO)
	var cor := COR_TINTA.lerp(COR_TINTA_BAIXA, clampf((0.3 - proporcao) / 0.3, 0.0, 1.0))
	draw_rect(Rect2(area.position, Vector2(area.size.x * proporcao, area.size.y)), cor)
	# brilho no topo da tinta
	draw_rect(Rect2(area.position, Vector2(area.size.x * proporcao, 6.0)), Color(1, 1, 1, 0.18))

	# linhas de graduação
	var passos := int(maximo / PASSO_LINHA)
	for i in range(0, passos + 1):
		var x := area.position.x + area.size.x * float(i) / float(passos)
		var grande := is_equal_approx(fmod(float(i) * PASSO_LINHA, PASSO_LINHA_GRANDE), 0.0)
		# marcas dentro da barra
		if i > 0 and i < passos:
			draw_line(Vector2(x, area.position.y), Vector2(x, area.end.y), Color(0, 0, 0, 0.55), 1.0)
		# marcas embaixo da barra
		var comprimento := 14.0 if grande else 7.0
		draw_line(Vector2(x, area.end.y), Vector2(x, area.end.y + comprimento), COR_BORDA, 2.0 if grande else 1.0)
		if grande:
			var texto := str(int(float(i) * PASSO_LINHA))
			var largura := fonte.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			draw_string(fonte, Vector2(x - largura * 0.5, area.end.y + 32.0), texto, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, COR_BORDA)

	# borda (pisca em amarelo no aviso)
	var cor_borda := COR_AVISO if _aviso > 0.0 and int(_aviso * 12.0) % 2 == 0 else COR_BORDA
	draw_rect(area, cor_borda, false, 2.0)

	# valor escrito dentro da barra
	var escrito := "TINTA  %d / %d" % [int(round(valor)), int(maximo)]
	draw_string(fonte, Vector2(area.position.x + 10.0, area.position.y + 21.0), escrito, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE, 1)
