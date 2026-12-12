class_name Mappa2D
extends Control
## Il tabellone visto dall'alto: l'immagine originale, i segnalini rotondi dei personaggi, le caselle evidenziate.
## Mouse: rotella = zoom, trascina = sposta. Tocco: un dito sposta, due dita zoom e rotazione.

signal casella_cliccata(c: int)
signal casella_sopra(c: int)

const D := preload("res://scripts/dati.gd")
const RG := preload("res://scripts/regole.gd")

var tex_tab: Texture2D
var tex_ped := {}
var stato = null
var evid := {}            # casella -> Color (anelli delle mosse possibili)
var selezionata := -1     # casella del pezzo scelto
var capovolta := false    # vista dal lato del Nero
var zoom := 1.0
var spost := Vector2.ZERO
var rot := 0.0
var tocco := ToccoMappa.new()
var premuto := Vector2.ZERO
var trascinato := false
var pos_anim := {}        # pezzo -> posizione attuale in pixel del tabellone (per le animazioni)
var t := 0.0
var font: Font
var sopra := -1
var pericolo := {}        # caselle dei Leader in pericolo (anello rosso)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	tex_tab = load("res://assets/img/tabellone.webp")

func _tex(tipo: int, g: int) -> Texture2D:
	var k := "%d_%d" % [tipo, g]
	if not tex_ped.has(k):
		tex_ped[k] = load(D.immagine_pedina(tipo, g))
	return tex_ped[k]

static func centro_casella(c: int) -> Vector2:
	RG.prepara()
	var s := D.TAB_LATO
	return D.TAB_CENTRO + Vector2(1.5 * s * RG.Q[c], sqrt(3.0) * s * (RG.R[c] + RG.Q[c] / 2.0))

## trasformazione tabellone (pixel dell'immagine) -> schermo
func _scala() -> float:
	var sc := minf(size.x / D.TAB_DIM.x, size.y / D.TAB_DIM.y) * 0.98
	return sc * zoom

func _xf() -> Transform2D:
	var sc := _scala()
	var r := rot + (PI if capovolta else 0.0)
	var x := Transform2D(r, Vector2(sc, sc), 0.0, size / 2.0 + spost)
	return x * Transform2D(0.0, -D.TAB_CENTRO)

func a_schermo(p: Vector2) -> Vector2:
	return _xf() * p

func da_schermo(p: Vector2) -> Vector2:
	return _xf().affine_inverse() * p

func casella_a(p_schermo: Vector2) -> int:
	var p := da_schermo(p_schermo)
	var best := -1
	var bd := D.TAB_LATO * 0.9
	for c in RG.N:
		var d := p.distance_to(centro_casella(c))
		if d < bd:
			bd = d
			best = c
	return best

func aggiorna(s) -> void:
	stato = s
	if s == null:
		return
	for i in s.pc.size():
		if s.pc[i] >= 0 and not pos_anim.has(i):
			pos_anim[i] = centro_casella(s.pc[i])
	queue_redraw()

func azzera_vista() -> void:
	zoom = 1.0
	spost = Vector2.ZERO
	rot = 0.0
	queue_redraw()

func _process(d: float) -> void:
	t += d
	var mosso := false
	if stato != null:
		for i in stato.pc.size():
			if stato.pc[i] < 0:
				continue
			var dest := centro_casella(stato.pc[i])
			var p: Vector2 = pos_anim.get(i, dest)
			if p.distance_to(dest) > 0.5:
				p = p.lerp(dest, minf(1.0, d * 7.0))
				pos_anim[i] = p
				mosso = true
			else:
				pos_anim[i] = dest
	if mosso or not evid.is_empty() or not pericolo.is_empty():
		queue_redraw()

func in_movimento() -> bool:
	if stato == null:
		return false
	for i in stato.pc.size():
		if stato.pc[i] >= 0 and pos_anim.has(i) and (pos_anim[i] as Vector2).distance_to(centro_casella(stato.pc[i])) > 2.0:
			return true
	return false

func _draw() -> void:
	draw_set_transform_matrix(_xf())
	if tex_tab:
		draw_texture(tex_tab, Vector2.ZERO)
	var s := D.TAB_LATO
	var puls := 0.5 + 0.5 * sin(t * 4.0)
	# caselle evidenziate
	for c in evid:
		var col: Color = evid[c]
		var p := centro_casella(c)
		draw_circle(p, s * 0.62, Color(col.r, col.g, col.b, 0.22 + 0.12 * puls))
		draw_arc(p, s * 0.62, 0, TAU, 48, col, 9.0, true)
	if sopra >= 0 and evid.has(sopra):
		draw_arc(centro_casella(sopra), s * 0.7, 0, TAU, 48, Color(1, 1, 1, 0.9), 5.0, true)
	for c in pericolo:
		draw_arc(centro_casella(c), s * 0.74, 0, TAU, 48, Color(1, 0.25, 0.2, 0.55 + 0.4 * puls), 8.0, true)
	if stato == null:
		return
	# pezzi
	for i in stato.pc.size():
		if stato.pc[i] < 0:
			continue
		var p: Vector2 = pos_anim.get(i, centro_casella(stato.pc[i]))
		var g: int = stato.po[i]
		var tx := _tex(stato.pt[i], g)
		var r := s * 0.6
		# ombra
		draw_circle(p + Vector2(6, 9), r, Color(0, 0, 0, 0.35))
		# per la vista capovolta l'immagine deve restare dritta
		var rr := -(rot + (PI if capovolta else 0.0))
		draw_set_transform_matrix(_xf() * Transform2D(rr, p))
		if tx:
			draw_texture_rect(tx, Rect2(Vector2(-r, -r), Vector2(r * 2, r * 2)), false)
		draw_arc(Vector2.ZERO, r, 0, TAU, 48, Color(0.96, 0.93, 0.85) if g == 0 else Color(0.12, 0.11, 0.13), 7.0, true)
		draw_arc(Vector2.ZERO, r + 5, 0, TAU, 48, Color(0.86, 0.69, 0.33), 3.0, true)
		var agito: bool = stato.fase == "azioni" and stato.turno == g and (stato.agito >> i) & 1
		if agito:
			draw_circle(Vector2.ZERO, r, Color(0, 0, 0, 0.45))
		draw_set_transform_matrix(_xf())
		if stato.pc[i] == selezionata:
			draw_arc(p, r + 14, 0, TAU, 48, Color(1, 1, 1, 0.6 + 0.4 * puls), 7.0, true)

func _gui_input(e: InputEvent) -> void:
	var g := tocco.evento(e)
	if not g.is_empty():
		if g["zoom"] != 1.0:
			zoom = clampf(zoom * g["zoom"], 0.6, 3.0)
		rot += g["ruota"]
		spost += g["sposta"]
		if g["clic"]:
			var c := casella_a(g["centro"])
			if c >= 0:
				casella_cliccata.emit(c)
		queue_redraw()
		accept_event()
		return
	if ToccoMappa.mouse_finto(e):
		return
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			zoom = clampf(zoom * 1.1, 0.6, 3.0)
			queue_redraw()
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			zoom = clampf(zoom / 1.1, 0.6, 3.0)
			queue_redraw()
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				premuto = e.position
				trascinato = false
			else:
				if not trascinato:
					var c := casella_a(e.position)
					if c >= 0:
						casella_cliccata.emit(c)
		elif e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
			pass
	elif e is InputEventMouseMotion:
		if e.button_mask & MOUSE_BUTTON_MASK_LEFT:
			if e.position.distance_to(premuto) > 10:
				trascinato = true
			if trascinato:
				spost += e.relative
				queue_redraw()
		elif e.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			rot += e.relative.x * 0.01
			queue_redraw()
		else:
			var c := casella_a(e.position)
			if c != sopra:
				sopra = c
				casella_sopra.emit(c)
				queue_redraw()
