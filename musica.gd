extends Node
## Tocador global de música e efeitos sonoros do jogo.
##
## Este script é um Autoload chamado "Musica" (Projeto > Configurações do Projeto > Autoload).
## Por ser Autoload, ele NÃO é destruído quando a cena muda: a música continua
## tocando sem cortar quando o jogador passa pelo portal.
##
## COMO USAR EM OUTROS SCRIPTS:
##   Musica.efeito("disparo 1")      # toca sounds/disparo 1.mp3 uma vez
##   Musica.tocar_musica("res://sounds/musica 3.mp3")   # troca a música de fundo
##   Musica.tocar_musica("")         # para a música
##   Musica.passos(true)             # liga o som de passos em loop (false desliga)

# Volumes em decibéis (dB). 0 = volume original do arquivo; -6 = bem mais baixo.
# Se a música estiver alta demais, diminua (ex.: -12.0). Se estiver baixa, aumente.
const VOLUME_MUSICA_DB := -6.0
const VOLUME_EFEITOS_DB := 0.0

# Áudio de passos do jogador (toca em loop enquanto anda no chão)
const ARQUIVO_PASSOS := "res://sounds/passos 1.mp3"

# QUAL MÚSICA TOCA EM CADA CENA.
# Para trocar uma música, mude só o texto depois dos dois pontos.
# "" (vazio) = o Musica não toca nada; a própria cena cuida do som dela.
# Cenas que não estão nesta lista mantêm a música que já estava tocando.
const MUSICA_POR_CENA := {
	"res://aserprite.tscn": "",  # intro: o AudioStreamPlayer2D da própria cena toca "rock 3"
	"res://1.tscn": "res://sounds/musica 2.mp3",
	"res://cena2.tscn": "res://sounds/musica 2.mp3",
	"res://cena3.tscn": "res://sounds/musica 2.mp3",
	"res://cena_4.tscn": "res://sounds/musica 2.mp3",
	"res://cena5.tscn": "res://sounds/musica 2.mp3",
	"res://cenafinal.tscn": "res://sounds/musica 2.mp3",
}

var _player_musica: AudioStreamPlayer
var _player_passos: AudioStreamPlayer
var _cena_anterior := ""
var _musica_atual := ""


func _ready() -> void:
	_player_musica = AudioStreamPlayer.new()
	_player_musica.volume_db = VOLUME_MUSICA_DB
	add_child(_player_musica)

	# Os arquivos "passos" têm vários passos dentro de um áudio longo (7 a 11 s),
	# então tocam em loop enquanto o jogador anda, em vez de um som por passo.
	_player_passos = AudioStreamPlayer.new()
	_player_passos.volume_db = VOLUME_EFEITOS_DB
	var som_passos := load(ARQUIVO_PASSOS) as AudioStream
	if som_passos is AudioStreamMP3:
		(som_passos as AudioStreamMP3).loop = true
	_player_passos.stream = som_passos
	add_child(_player_passos)


# Vigia a troca de cena. Quando a cena muda, escolhe a música dela.
func _process(_delta: float) -> void:
	var cena := get_tree().current_scene
	if cena == null:
		return
	var caminho := cena.scene_file_path
	if caminho == _cena_anterior:
		return
	_cena_anterior = caminho
	_player_passos.stop()  # evita passos "presos" ao trocar de cena
	if MUSICA_POR_CENA.has(caminho):
		tocar_musica(MUSICA_POR_CENA[caminho])


# Toca uma música de fundo em loop. Se já for a que está tocando, não reinicia.
func tocar_musica(caminho: String) -> void:
	if caminho == _musica_atual:
		return
	_musica_atual = caminho
	if caminho == "":
		_player_musica.stop()
		return
	if not ResourceLoader.exists(caminho):
		push_warning("Musica: arquivo não encontrado: " + caminho)
		return
	var som := load(caminho) as AudioStream
	if som is AudioStreamMP3:
		(som as AudioStreamMP3).loop = true
	_player_musica.stream = som
	_player_musica.play()


# Toca um efeito sonoro uma vez. "nome" é o nome do arquivo em sounds/, sem ".mp3" nem ".wav".
# Vários efeitos podem tocar ao mesmo tempo.
func efeito(nome: String, volume_db: float = VOLUME_EFEITOS_DB) -> void:
	# Procura primeiro "nome.mp3" e depois "nome.wav" na pasta sounds/
	var caminho := "res://sounds/%s.mp3" % nome
	if not ResourceLoader.exists(caminho):
		caminho = "res://sounds/%s.wav" % nome
	if not ResourceLoader.exists(caminho):
		push_warning("Musica: efeito não encontrado: sounds/" + nome)
		return
	var tocador := AudioStreamPlayer.new()
	tocador.stream = load(caminho) as AudioStream
	tocador.volume_db = volume_db
	add_child(tocador)
	tocador.finished.connect(tocador.queue_free)
	tocador.play()


# Liga/desliga o som de passos (chamado pelo script do jogador).
func passos(ligado: bool) -> void:
	if ligado and not _player_passos.playing:
		_player_passos.play()
	elif not ligado and _player_passos.playing:
		_player_passos.stop()
