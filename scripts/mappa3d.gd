class_name Mappa3D
extends Control
## Il tabellone in 3D: l'esagono di marmo con la sua grafica originale, i due Leader e il Bruto scolpiti
## (le miniature di Stefano), gli altri personaggi come medaglioni in piedi sulle loro basi.
## Le pedine restano ferme con il loro orientamento: non girano verso la camera.
## Mouse: trascina = sposta, tasto destro = ruota e inclina, rotella = zoom.
## Tocco: un dito sposta, due dita zoom, rotazione (nel verso delle dita) e inclinazione.

signal casella_cliccata(c: int)
signal casella_sopra(c: int)

const D := preload("res://scripts/dati.gd")
const RG := preload("res://scripts/regole.gd")
const U := 1.0 / 139.32             # unità 3D per pixel del tabellone (lato della casella = 1)
const SCALA_MINI := 0.82          # le miniature di Stefano, in proporzione tra loro

var vp: SubViewport
var cam: Camera3D
var radice: Node3D
var centro := Vector3.ZERO
var dist := 17.0
var yaw := 0.0
var pitch := 0.92
var capovolta := false
var tocco := ToccoMappa.new()
var premuto := Vector2.ZERO
var trascinato := false
var stato = null
var nodi := {}              # pezzo -> Node3D
var firme := {}
var mat := {}
var anelli: Array = []
var evid := {}
var selezionata := -1
var pericolo := {}
var t := 0.0
var scene_modelli := {}
var salti := {}             # pezzo -> [da, a, tempo] per le animazioni ad arco

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var cont := SubViewportContainer.new()
	cont.stretch = true
	cont.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cont)
	cont.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.gui_disable_input = true
	cont.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.055, 0.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.86, 0.84, 0.8)
	env.ambient_light_energy = 0.3
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.85
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	# luce morbida, calda, senza bianchi bruciati
	var sole := DirectionalLight3D.new()
	sole.rotation_degrees = Vector3(-55, 32, 0)
	sole.light_energy = 0.6
	sole.light_color = Color(1.0, 0.95, 0.88)
	sole.shadow_enabled = true
	sole.shadow_opacity = 0.5
	sole.shadow_blur = 2.0
	vp.add_child(sole)
	var contro := DirectionalLight3D.new()
	contro.rotation_degrees = Vector3(-35, 200, 0)
	contro.light_energy = 0.14
	contro.light_color = Color(0.8, 0.85, 1.0)
	vp.add_child(contro)
	_tavolo()
	_tabellone()
	radice = Node3D.new()
	vp.add_child(radice)
	for nome in D.ID + ["leader_b", "leader_n"]:
		var p := "res://assets/modelli/%s.glb" % nome
		if ResourceLoader.exists(p):
			scene_modelli[nome] = load(p)
	cam = Camera3D.new()
	cam.fov = 38
	vp.add_child(cam)
	_camera()

func _mat(nome: String, col: Color, rough := 0.7, metal := 0.0, trasp := false, unshaded := false) -> StandardMaterial3D:
	if not mat.has(nome):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = rough
		m.metallic = metal
		if trasp:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if unshaded:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat[nome] = m
	return mat[nome]

func _tavolo() -> void:
	var tavolo := MeshInstance3D.new()
	var pl := PlaneMesh.new()
	pl.size = Vector2(70, 70)
	tavolo.mesh = pl
	var mt := StandardMaterial3D.new()
	mt.albedo_texture = load("res://assets/img/pietra.webp")
	mt.uv1_scale = Vector3(8, 8, 1)
	mt.albedo_color = Color(0.42, 0.41, 0.4)
	mt.roughness = 1.0
	tavolo.material_override = mt
	tavolo.position.y = -0.32
	vp.add_child(tavolo)

## esagono di marmo: faccia superiore con la grafica originale, bordi dorati
func _tabellone() -> void:
	var R := 913.0
	var c := D.TAB_CENTRO
	var vert := []
	for k in 6:
		vert.append(c + Vector2(R * sin(deg_to_rad(60 * k)), -R * cos(deg_to_rad(60 * k))))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 6:
		var a: Vector2 = vert[k]
		var b: Vector2 = vert[(k + 1) % 6]
		for p in [c, a, b]:
			st.set_normal(Vector3.UP)
			st.set_uv(p / D.TAB_DIM)
			st.add_vertex(Vector3((p.x - c.x) * U, 0.0, (p.y - c.y) * U))
	var top := MeshInstance3D.new()
	top.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/img/tabellone.webp")
	m.albedo_color = Color(0.64, 0.63, 0.6)
	m.roughness = 0.85
	m.metallic_specular = 0.08
	top.material_override = m
	vp.add_child(top)
	# bordi
	var sb := SurfaceTool.new()
	sb.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 6:
		var a: Vector2 = vert[k]
		var b: Vector2 = vert[(k + 1) % 6]
		var A := Vector3((a.x - c.x) * U, 0.0, (a.y - c.y) * U)
		var B := Vector3((b.x - c.x) * U, 0.0, (b.y - c.y) * U)
		var A2 := A + Vector3(0, -0.32, 0)
		var B2 := B + Vector3(0, -0.32, 0)
		var n := (A + B).normalized()
		n.y = 0
		for p in [A, B, A2, B, B2, A2]:
			sb.set_normal(n.normalized())
			sb.add_vertex(p)
	var lati := MeshInstance3D.new()
	lati.mesh = sb.commit()
	lati.material_override = _mat("bordo", Color(0.62, 0.48, 0.24), 0.45, 0.55)
	vp.add_child(lati)

func px3(p: Vector2) -> Vector3:
	return Vector3((p.x - D.TAB_CENTRO.x) * U, 0.0, (p.y - D.TAB_CENTRO.y) * U)

func casella3(c: int) -> Vector3:
	return px3(Mappa2D.centro_casella(c))

func _camera() -> void:
	pitch = clampf(pitch, 0.35, 1.45)
	dist = clampf(dist, 5.0, 36.0)
	var y := yaw + (PI if capovolta else 0.0)
	var dir := Vector3(sin(y) * cos(pitch), sin(pitch), cos(y) * cos(pitch))
	cam.position = centro + dir * dist
	cam.look_at(centro, Vector3.UP)

func azzera_vista() -> void:
	centro = Vector3(0, 0, 0.4)
	# distanza perché tutto il tabellone stia nella finestra
	var asp := size.x / maxf(1.0, size.y) if size.y > 0 else 1.0
	dist = 19.5 if asp >= 0.95 else 19.5 / maxf(0.55, asp) * 0.95
	yaw = 0.0
	pitch = 0.92
	_camera()

# ============================================================================ pezzi
func _base(g: int) -> Node3D:
	var n := Node3D.new()
	var b := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = 0.49
	cy.bottom_radius = 0.51
	cy.height = 0.09
	cy.radial_segments = 40
	b.mesh = cy
	b.material_override = _mat("base%d" % g, Color(0.74, 0.71, 0.64) if g == 0 else Color(0.1, 0.09, 0.11), 0.6, 0.0)
	b.position.y = 0.045
	n.add_child(b)
	var anello := MeshInstance3D.new()
	var to := TorusMesh.new()
	to.inner_radius = 0.47
	to.outer_radius = 0.53
	to.rings = 40
	anello.mesh = to
	anello.material_override = _mat("oro", Color(0.82, 0.64, 0.3), 0.35, 0.7)
	anello.position.y = 0.09
	anello.scale = Vector3(1, 0.4, 1)
	n.add_child(anello)
	return n

func _crea_pezzo(tipo: int, g: int) -> Node3D:
	var n := _base(g)
	var nome: String = D.ID[tipo]
	if tipo == D.LEADER:
		nome = "leader_b" if g == 0 else "leader_n"
	if scene_modelli.has(nome):
		var sc: Node3D = scene_modelli[nome].instantiate()
		# miniatura dipinta: texture di Meshy se c'è, altrimenti i colori dei vertici
		var mm := StandardMaterial3D.new()
		var tex := _texture_modello(sc)
		if tex:
			mm.albedo_texture = tex
		else:
			mm.vertex_color_use_as_albedo = true
			mm.vertex_color_is_srgb = true
		mm.albedo_color = Color(1, 1, 1)
		mm.roughness = 0.68
		mm.metallic_specular = 0.3
		_applica_materiale(sc, mm)
		# le miniature sono già in scala (la base di 38 mm = una casella): solo un po' più piccole
		sc.scale = Vector3.ONE * SCALA_MINI
		sc.position.y = 0.05
		# rivolta verso l'avversario (i modelli guardano verso +z); quando salta si gira verso dove va
		sc.rotation.y = _verso_avversario(g)
		n.add_child(sc)
		n.set_meta("mini", sc)
		n.set_meta("g", g)
		n.set_meta("mat", mm)
		n.set_meta("col", mm.albedo_color)
	else:
		# medaglione in piedi con l'illustrazione del segnalino (davanti e dietro)
		var tx: Texture2D = load(D.immagine_pedina(tipo, g))
		var m := StandardMaterial3D.new()
		m.albedo_texture = tx
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.roughness = 0.75
		m.albedo_color = Color(0.8, 0.8, 0.8)
		for verso in [0.0, PI]:
			var q := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(0.86, 0.86)
			q.mesh = qm
			q.material_override = m
			q.position = Vector3(0, 0.62, 0.012 if verso == 0.0 else -0.012)
			q.rotation.y = verso + (0.0 if g == 0 else PI)
			q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			n.add_child(q)
		# bordo del medaglione e piedistallo
		var bordo := MeshInstance3D.new()
		var to := TorusMesh.new()
		to.inner_radius = 0.42
		to.outer_radius = 0.46
		to.rings = 48
		bordo.mesh = to
		bordo.material_override = _mat("oro", Color(0.82, 0.64, 0.3), 0.35, 0.7)
		bordo.rotation.x = PI / 2
		bordo.position.y = 0.62
		n.add_child(bordo)
		var piede := MeshInstance3D.new()
		var bx := BoxMesh.new()
		bx.size = Vector3(0.36, 0.14, 0.12)
		piede.mesh = bx
		piede.material_override = _mat("oro", Color(0.82, 0.64, 0.3), 0.35, 0.7)
		piede.position.y = 0.15
		n.add_child(piede)
		n.set_meta("mat", m)
		n.set_meta("col", m.albedo_color)
	return n

func _texture_modello(n: Node) -> Texture2D:
	if n is MeshInstance3D and n.mesh and n.mesh.get_surface_count() > 0:
		var m = n.mesh.surface_get_material(0)
		if m is BaseMaterial3D and m.albedo_texture:
			return m.albedo_texture
	for c in n.get_children():
		var t := _texture_modello(c)
		if t:
			return t
	return null

func _applica_materiale(n: Node, m: Material) -> void:
	if n is MeshInstance3D:
		n.material_override = m
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for c in n.get_children():
		_applica_materiale(c, m)

func aggiorna(s) -> void:
	stato = s
	if s == null:
		return
	var visti := {}
	for i in s.pc.size():
		if s.pc[i] < 0:
			continue
		visti[i] = true
		var firma := "%d_%d" % [s.pt[i], s.po[i]]
		if nodi.has(i) and firme.get(i, "") != firma:
			nodi[i].queue_free()
			nodi.erase(i)
		if not nodi.has(i):
			var n := _crea_pezzo(s.pt[i], s.po[i])
			n.position = casella3(s.pc[i])
			radice.add_child(n)
			nodi[i] = n
			firme[i] = firma
		var dest := casella3(s.pc[i])
		var n3: Node3D = nodi[i]
		if n3.get_meta("dest", dest) != dest:
			salti[i] = [n3.position, dest, 0.0]
		n3.set_meta("dest", dest)
		var agito: bool = s.fase == "azioni" and s.turno == s.po[i] and (s.agito >> i) & 1
		var m = n3.get_meta("mat")
		if m is StandardMaterial3D:
			var base_col: Color = n3.get_meta("col", Color(0.95, 0.95, 0.95))
			m.albedo_color = base_col.darkened(0.45) if agito else base_col
	for k in nodi.keys():
		if not visti.has(k):
			nodi[k].queue_free()
			nodi.erase(k)
	_anelli()

func in_movimento() -> bool:
	return not salti.is_empty()

func _anelli() -> void:
	for a in anelli:
		a.queue_free()
	anelli = []
	for c in evid:
		_anello(c, evid[c], 0.5, 0.64)
	for c in pericolo:
		_anello(c, Color(1, 0.25, 0.2), 0.66, 0.74)
	if selezionata >= 0:
		_anello(selezionata, Color(1, 1, 1), 0.5, 0.58)

func _anello(c: int, col: Color, ri: float, ro: float) -> void:
	var a := MeshInstance3D.new()
	var to := TorusMesh.new()
	to.inner_radius = ri
	to.outer_radius = ro
	to.rings = 40
	a.mesh = to
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b, 0.85)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	a.material_override = m
	a.position = casella3(c) + Vector3(0, 0.03, 0)
	a.scale = Vector3(1, 0.25, 1)
	radice.add_child(a)
	anelli.append(a)
	# disco trasparente sotto l'anello
	if ri < 0.6:
		var dsk := MeshInstance3D.new()
		var cy := CylinderMesh.new()
		cy.top_radius = ri
		cy.bottom_radius = ri
		cy.height = 0.01
		dsk.mesh = cy
		var m2 := StandardMaterial3D.new()
		m2.albedo_color = Color(col.r, col.g, col.b, 0.22)
		m2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dsk.material_override = m2
		dsk.position = casella3(c) + Vector3(0, 0.012, 0)
		radice.add_child(dsk)
		anelli.append(dsk)

func _verso_avversario(g: int) -> float:
	return PI if g == 0 else 0.0

func _process(d: float) -> void:
	t += d
	# le miniature guardano dove si muovono, poi tornano a guardare l'avversario
	for i in nodi.keys():
		var nd: Node3D = nodi[i]
		if not nd.has_meta("mini"):
			continue
		var mini: Node3D = nd.get_meta("mini")
		var voluto := _verso_avversario(int(nd.get_meta("g")))
		var vel := 5.0
		if salti.has(i):
			var dv: Vector3 = (salti[i][1] as Vector3) - (salti[i][0] as Vector3)
			if Vector2(dv.x, dv.z).length() > 0.05:
				voluto = atan2(dv.x, dv.z)
				vel = 14.0
		mini.rotation.y = lerp_angle(mini.rotation.y, voluto, minf(1.0, d * vel))
	for i in salti.keys():
		if not nodi.has(i):
			salti.erase(i)
			continue
		var s: Array = salti[i]
		s[2] += d * 2.6
		var k := minf(1.0, s[2])
		var e := k * k * (3.0 - 2.0 * k)
		var p: Vector3 = (s[0] as Vector3).lerp(s[1], e)
		var lun := (s[0] as Vector3).distance_to(s[1])
		p.y = sin(k * PI) * minf(1.2, 0.25 + lun * 0.18)
		nodi[i].position = p
		if k >= 1.0:
			nodi[i].position = s[1]
			salti.erase(i)
	var puls := 0.7 + 0.3 * sin(t * 4.0)
	for a in anelli:
		var m = a.material_override
		if m is StandardMaterial3D:
			var c: Color = m.albedo_color
			if c.a > 0.5:
				c.a = 0.55 + 0.4 * puls
				m.albedo_color = c

# ============================================================================ input
func _casella_da_schermo(p: Vector2) -> int:
	var lp := p / size * Vector2(vp.size)
	var o := cam.project_ray_origin(lp)
	var dir := cam.project_ray_normal(lp)
	if absf(dir.y) < 0.0001:
		return -1
	var tt := -o.y / dir.y
	var hit := o + dir * tt
	var best := -1
	var bd := 0.9
	for c in RG.N:
		var dd := hit.distance_to(casella3(c))
		if dd < bd:
			bd = dd
			best = c
	return best

func _gui_input(e: InputEvent) -> void:
	var g := tocco.evento(e)
	if not g.is_empty():
		if g["clic"]:
			var c := _casella_da_schermo(g["centro"])
			if c >= 0:
				casella_cliccata.emit(c)
		dist /= g["zoom"]
		yaw += g["ruota"]              # la mappa gira come le dita
		pitch += g["inclina"] * 0.004  # due dita che salgono: vista più radente
		_sposta(g["sposta"])
		_camera()
		accept_event()
		return
	if ToccoMappa.mouse_finto(e):
		return
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			dist /= 1.1
			_camera()
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			dist *= 1.1
			_camera()
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				premuto = e.position
				trascinato = false
			elif not trascinato:
				var c := _casella_da_schermo(e.position)
				if c >= 0:
					casella_cliccata.emit(c)
	elif e is InputEventMouseMotion:
		if e.button_mask & MOUSE_BUTTON_MASK_LEFT:
			if e.position.distance_to(premuto) > 10:
				trascinato = true
			if trascinato:
				_sposta(e.relative)
				_camera()
		elif e.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			yaw -= e.relative.x * 0.008
			pitch += e.relative.y * 0.006
			_camera()
		else:
			casella_sopra.emit(_casella_da_schermo(e.position))

func _sposta(rel: Vector2) -> void:
	var y := yaw + (PI if capovolta else 0.0)
	var k := dist * 0.0016
	var destra := Vector3(cos(y), 0, -sin(y))
	var avanti := Vector3(sin(y), 0, cos(y))
	centro -= destra * rel.x * k
	centro -= avanti * rel.y * k
	centro.x = clampf(centro.x, -8, 8)
	centro.z = clampf(centro.z, -8, 8)
