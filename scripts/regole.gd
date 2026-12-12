class_name Regole
extends RefCounted
## Motore delle regole di Leaders (Hugo Frénoy, Studio H): stato della partita, azioni legali, esecuzione,
## fine partita. Non sa nulla di grafica: lo usano l'interfaccia, l'IA, la rete e i test.
##
## Ogni decisione è un "comando" (dizionario serializzabile in JSON):
##   {"t": "azione", "p": pezzo, "k": [clic...]}   azione di un personaggio (k = caselle o scelte da cliccare)
##   {"t": "fine"}                                  fine della fase azioni (si passa al reclutamento)
##   {"t": "recluta", "c": tipo carta, "k": [caselle]}  recluta una carta e piazza il personaggio (2 caselle per Eremita e Cucciolo)
##   {"t": "bandisci", "c": tipo carta}             modalità Esperto: bandisce un personaggio
##   {"t": "nemesi", "k": [casella]}                movimento obbligato della Nemesi

const D := preload("res://scripts/dati.gd")

const N := 37
const MAX_TURNI := 120   # oltre: patta

static var _pronto := false
static var Q := PackedInt32Array()
static var R := PackedInt32Array()
static var VIC := PackedInt32Array()          # N*6: casella vicina in ogni direzione (-1 = fuori)
static var RECLUTA := [PackedInt32Array(), PackedInt32Array()]   # caselle di reclutamento di ogni giocatore
static var PARTENZA := PackedInt32Array([0, 0])
static var _indice := {}

static func prepara() -> void:
	if _pronto:
		return
	_pronto = true
	Q.clear(); R.clear()
	for q in range(-3, 4):
		for r in range(maxi(-3, -3 - q), mini(3, 3 - q) + 1):
			_indice[Vector2i(q, r)] = Q.size()
			Q.append(q)
			R.append(r)
	VIC.resize(N * 6)
	for c in N:
		for d in 6:
			var v: Vector2i = Vector2i(Q[c], R[c]) + D.DIREZIONI[d]
			VIC[c * 6 + d] = _indice.get(v, -1)
	var rb := PackedInt32Array()
	var rn := PackedInt32Array()
	for q in range(-3, 4):
		if q == 0:
			continue
		rb.append(_indice[Vector2i(q, mini(3, 3 - q))])
		rn.append(_indice[Vector2i(q, maxi(-3, -3 - q))])
	RECLUTA = [rb, rn]
	PARTENZA = PackedInt32Array([_indice[Vector2i(0, 3)], _indice[Vector2i(0, -3)]])

static func casella(q: int, r: int) -> int:
	prepara()
	return _indice.get(Vector2i(q, r), -1)

static func vicino(c: int, d: int) -> int:
	return VIC[c * 6 + d]

static func adiacenti(a: int, b: int) -> bool:
	for d in 6:
		if VIC[a * 6 + d] == b:
			return true
	return false

static func distanza(a: int, b: int) -> int:
	var dq := Q[a] - Q[b]
	var dr := R[a] - R[b]
	return (absi(dq) + absi(dr) + absi(dq + dr)) / 2

static func e_reclutamento(c: int, g: int) -> bool:
	return RECLUTA[g].has(c)

# ============================================================================ stato
class Stato:
	var pc := PackedInt32Array()     # casella di ogni pezzo (-1 = non in gioco)
	var pt := PackedInt32Array()     # tipo del pezzo (Dati.LEADER ...)
	var po := PackedInt32Array()     # proprietario (0 Bianco, 1 Nero)
	var occ := PackedInt32Array()    # per casella: pezzo che la occupa o -1
	var agito := 0                   # bit dei pezzi che hanno già agito in questo turno
	var turno := 0                   # giocatore di turno
	var n_turno := 1                 # numero del turno (contato per giocatore: 1, 1, 2, 2, ...)
	var mosse := 0                   # turni giocati in tutto
	var primo := 0
	var fase := "azioni"             # bando, azioni, recluta, nemesi, fine
	var carte := [[0], [0]]          # carte di ogni giocatore (tipi; il Leader è 0)
	var mercato: Array = []          # carte disponibili
	var mazzo: Array = []            # carte coperte (modalità base)
	var banditi: Array = []
	var esperto := false
	var reclute := 0                 # reclutamenti ancora da fare in questa fase
	var bandi := 0                   # bandi fatti (Esperto: 4 in tutto, due per volta)
	var chi_banda := 0
	var nemesi_pezzo := -1
	var nemesi_opz := PackedInt32Array()
	var vincitore := -1              # 0, 1; 2 = patta
	var motivo := ""
	var storia := {}                 # posizioni già viste (per la patta per ripetizione)
	var ultimo := {}                 # ultima azione eseguita (per animazioni e diario)
	var sim := false                 # copia usata dall'IA per provare le mosse: non scrive nella storia

	func copia() -> Stato:
		var s := Stato.new()
		s.pc = pc.duplicate(); s.pt = pt.duplicate(); s.po = po.duplicate(); s.occ = occ.duplicate()
		s.agito = agito; s.turno = turno; s.n_turno = n_turno; s.mosse = mosse; s.primo = primo; s.fase = fase
		s.carte = [carte[0].duplicate(), carte[1].duplicate()]
		s.mercato = mercato.duplicate(); s.mazzo = mazzo.duplicate(); s.banditi = banditi.duplicate()
		s.esperto = esperto; s.reclute = reclute; s.bandi = bandi; s.chi_banda = chi_banda
		s.nemesi_pezzo = nemesi_pezzo; s.nemesi_opz = nemesi_opz.duplicate()
		s.vincitore = vincitore; s.motivo = motivo
		s.storia = storia   # condivisa e solo letta: le copie non la cambiano
		s.sim = true
		s.ultimo = ultimo
		return s

	## giocatore che deve decidere adesso
	func attore() -> int:
		match fase:
			"bando":
				return chi_banda
			"nemesi":
				return po[nemesi_pezzo]
			_:
				return turno

	func leader(g: int) -> int:
		return g   # i pezzi 0 e 1 sono i due Leader

	func ha_tipo(g: int, tipo: int) -> int:
		for i in pt.size():
			if pt[i] == tipo and po[i] == g and pc[i] >= 0:
				return i
		return -1

	func pezzi_di(g: int) -> Array:
		var a := []
		for i in pt.size():
			if po[i] == g and pc[i] >= 0:
				a.append(i)
		return a

	func chiave() -> String:
		var a := []
		for i in pt.size():
			a.append("%d:%d:%d" % [pt[i], po[i], pc[i]])
		a.sort()
		return str(turno) + "|" + ",".join(a)

	func a_dizionario() -> Dictionary:
		return {
			"pc": Array(pc), "pt": Array(pt), "po": Array(po), "agito": agito, "turno": turno, "n_turno": n_turno,
			"mosse": mosse, "primo": primo, "fase": fase, "carte": carte, "mercato": mercato, "mazzo": mazzo,
			"banditi": banditi, "esperto": esperto, "reclute": reclute, "bandi": bandi, "chi_banda": chi_banda,
			"nemesi_pezzo": nemesi_pezzo, "nemesi_opz": Array(nemesi_opz), "vincitore": vincitore,
			"motivo": motivo, "storia": storia, "ultimo": ultimo,
		}

	static func da_dizionario(d: Dictionary) -> Stato:
		var s := Stato.new()
		s.pc = PackedInt32Array(d["pc"]); s.pt = PackedInt32Array(d["pt"]); s.po = PackedInt32Array(d["po"])
		s.occ = PackedInt32Array(); s.occ.resize(37); s.occ.fill(-1)
		for i in s.pc.size():
			if s.pc[i] >= 0:
				s.occ[s.pc[i]] = i
		s.agito = int(d.get("agito", 0)); s.turno = int(d["turno"]); s.n_turno = int(d.get("n_turno", 1))
		s.mosse = int(d.get("mosse", 0)); s.primo = int(d.get("primo", 0)); s.fase = str(d["fase"])
		s.carte = []
		for a in d["carte"]:
			var l := []
			for x in a:
				l.append(int(x))
			s.carte.append(l)
		s.mercato = _interi(d.get("mercato", [])); s.mazzo = _interi(d.get("mazzo", []))
		s.banditi = _interi(d.get("banditi", []))
		s.esperto = bool(d.get("esperto", false)); s.reclute = int(d.get("reclute", 0))
		s.bandi = int(d.get("bandi", 0)); s.chi_banda = int(d.get("chi_banda", 0))
		s.nemesi_pezzo = int(d.get("nemesi_pezzo", -1)); s.nemesi_opz = PackedInt32Array(d.get("nemesi_opz", []))
		s.vincitore = int(d.get("vincitore", -1)); s.motivo = str(d.get("motivo", ""))
		s.storia = d.get("storia", {}); s.ultimo = d.get("ultimo", {})
		return s

	static func _interi(a) -> Array:
		var l := []
		for x in a:
			l.append(int(x))
		return l

# ============================================================================ partita nuova
static func nuova(esperto: bool, primo: int, seme: int) -> Stato:
	prepara()
	var s := Stato.new()
	s.occ.resize(N)
	s.occ.fill(-1)
	s.esperto = esperto
	s.primo = primo
	s.turno = primo
	for g in 2:
		s.pt.append(D.LEADER); s.po.append(g); s.pc.append(PARTENZA[g])
		s.occ[PARTENZA[g]] = g
	var rng := RandomNumberGenerator.new()
	rng.seed = seme
	if esperto:
		s.mercato = D.MAZZO.duplicate()
		s.fase = "bando"
		s.chi_banda = primo
	else:
		var m: Array = D.MAZZO.duplicate()
		for i in range(m.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var t = m[i]; m[i] = m[j]; m[j] = t
		s.mazzo = m
		for i in 3:
			s.mercato.append(s.mazzo.pop_back())
		s.fase = "azioni"
	s.storia[s.chiave()] = 1
	return s

# ============================================================================ condizioni
## il Leader del giocatore g è catturato (due nemici adiacenti, Assassino, Arciera a due caselle)
static func catturato(s: Stato, g: int) -> bool:
	var l: int = s.pc[g]
	if l < 0:
		return false
	var n := 0
	for d in 6:
		var v := VIC[l * 6 + d]
		if v < 0:
			continue
		var j := s.occ[v]
		if j >= 0 and s.po[j] != g:
			var t := s.pt[j]
			if t == D.ASSASSINO:
				return true
			if t != D.CUCCIOLO and t != D.ARCIERA:
				n += 1
		if v >= 0:
			var v2 := VIC[v * 6 + d]
			if v2 >= 0:
				var k := s.occ[v2]
				if k >= 0 and s.po[k] != g and s.pt[k] == D.ARCIERA:
					n += 1
	return n >= 2

## il Leader del giocatore g è circondato (tutte le caselle vicine occupate)
static func circondato(s: Stato, g: int) -> bool:
	var l: int = s.pc[g]
	if l < 0:
		return false
	for d in 6:
		var v := VIC[l * 6 + d]
		if v >= 0 and s.occ[v] < 0:
			return false
	return true

static func perso(s: Stato, g: int) -> bool:
	return catturato(s, g) or circondato(s, g)

## il pezzo i è accanto a un Carceriere nemico (non può usare l'abilità attiva)
static func imprigionato(s: Stato, i: int) -> bool:
	var c := s.pc[i]
	for d in 6:
		var v := VIC[c * 6 + d]
		if v >= 0:
			var j := s.occ[v]
			if j >= 0 and s.po[j] != s.po[i] and s.pt[j] == D.CARCERIERE:
				return true
	return false

## il pezzo j non può essere spostato da abilità del giocatore g (Protettore o alleato adiacente al Protettore)
static func protetto(s: Stato, j: int, g: int) -> bool:
	if s.po[j] == g:
		return false
	if s.pt[j] == D.PROTETTORE:
		return true
	var c := s.pc[j]
	for d in 6:
		var v := VIC[c * 6 + d]
		if v >= 0:
			var k := s.occ[v]
			if k >= 0 and s.po[k] == s.po[j] and s.pt[k] == D.PROTETTORE:
				return true
	return false

static func adiacente_a_nemico(s: Stato, c: int, g: int) -> bool:
	for d in 6:
		var v := VIC[c * 6 + d]
		if v >= 0:
			var j := s.occ[v]
			if j >= 0 and s.po[j] != g:
				return true
	return false

## il pezzo ha un'abilità attiva che può usare adesso
static func ha_attiva(s: Stato, i: int) -> bool:
	return D.CATEGORIA[s.pt[i]] == 0 and not imprigionato(s, i)

# ============================================================================ azioni dei personaggi
## Sposta pezzi: m = [pezzo, casella, pezzo, casella, ...]. Restituisce le caselle vecchie per annullare.
static func _sposta(s: Stato, m: PackedInt32Array) -> PackedInt32Array:
	var vecchie := PackedInt32Array()
	for k in range(0, m.size(), 2):
		var i := m[k]
		vecchie.append(i); vecchie.append(s.pc[i])
	for k in range(0, m.size(), 2):
		var i := m[k]
		if s.pc[i] >= 0 and s.occ[s.pc[i]] == i:
			s.occ[s.pc[i]] = -1
	for k in range(0, m.size(), 2):
		s.pc[m[k]] = m[k + 1]
		s.occ[m[k + 1]] = m[k]
	return vecchie

static func _annulla(s: Stato, vecchie: PackedInt32Array) -> void:
	for k in range(0, vecchie.size(), 2):
		var i := vecchie[k]
		if s.occ[s.pc[i]] == i:
			s.occ[s.pc[i]] = -1
	for k in range(0, vecchie.size(), 2):
		s.pc[vecchie[k]] = vecchie[k + 1]
		if vecchie[k + 1] >= 0:
			s.occ[vecchie[k + 1]] = vecchie[k]

## Tutte le azioni del pezzo i (senza controllare se mettono in pericolo il proprio Leader).
## Ogni azione: {"p": i, "k": [clic], "m": PackedInt32Array, "a": true se è l'abilità}
static func _azioni_grezze(s: Stato, i: int) -> Array:
	var out := []
	var c := s.pc[i]
	var g := s.po[i]
	var t := s.pt[i]
	if c < 0 or t == D.NEMESI:
		return out
	# --- movimento di una casella (Leader con il Visir: fino a due)
	var visir := t == D.LEADER and s.ha_tipo(g, D.VISIR) >= 0
	for d in 6:
		var v := VIC[c * 6 + d]
		if v >= 0 and s.occ[v] < 0:
			out.append({"p": i, "k": [v], "m": PackedInt32Array([i, v]), "a": false})
	if visir:
		var viste := {c: true}
		for d in 6:
			var v := VIC[c * 6 + d]
			if v >= 0 and s.occ[v] < 0:
				viste[v] = true
		for d in 6:
			var v := VIC[c * 6 + d]
			if v < 0 or s.occ[v] >= 0:
				continue
			for e in 6:
				var w := VIC[v * 6 + e]
				if w >= 0 and s.occ[w] < 0 and not viste.has(w):
					viste[w] = true
					out.append({"p": i, "k": [w], "m": PackedInt32Array([i, w]), "a": false})
	if D.CATEGORIA[t] != 0 or imprigionato(s, i):
		return out
	# --- abilità attive
	match t:
		D.ACROBATA:
			for d in 6:
				var v := VIC[c * 6 + d]
				if v < 0 or s.occ[v] < 0:
					continue
				var a := VIC[v * 6 + d]
				if a < 0 or s.occ[a] >= 0:
					continue
				out.append({"p": i, "k": [a], "m": PackedInt32Array([i, a]), "a": true})
				# secondo salto, dalla nuova posizione (la casella di partenza ora è vuota)
				for e in 6:
					var v2 := VIC[a * 6 + e]
					if v2 < 0 or v2 == c or s.occ[v2] < 0:
						continue
					var a2 := VIC[v2 * 6 + e]
					if a2 < 0 or a2 == a:
						continue
					if a2 != c and s.occ[a2] >= 0:
						continue
					if a2 == c:
						continue   # tornare al punto di partenza non cambia nulla
					out.append({"p": i, "k": [a, a2], "m": PackedInt32Array([i, a2]), "a": true})
		D.CAVALIERE:
			for d in 6:
				var v := VIC[c * 6 + d]
				if v < 0 or s.occ[v] >= 0:
					continue
				var a := VIC[v * 6 + d]
				if a >= 0 and s.occ[a] < 0:
					out.append({"p": i, "k": [a], "m": PackedInt32Array([i, a]), "a": true})
		D.BRUTO:
			for d in 6:
				var v := VIC[c * 6 + d]
				if v < 0:
					continue
				var j := s.occ[v]
				if j < 0 or s.po[j] == g or protetto(s, j, g):
					continue
				for e in [(d + 5) % 6, d, (d + 1) % 6]:
					var w := VIC[v * 6 + e]
					if w >= 0 and s.occ[w] < 0:
						out.append({"p": i, "k": [v, w], "m": PackedInt32Array([i, v, j, w]), "a": true})
		D.GUARDIA:
			var l: int = s.pc[g]
			for d in 6:
				var x := VIC[l * 6 + d]
				if x < 0 or (s.occ[x] >= 0 and x != c):
					continue
				if x != c:
					out.append({"p": i, "k": [x], "m": PackedInt32Array([i, x]), "a": true})
				for e in 6:
					var y := VIC[x * 6 + e]
					if y < 0 or y == x:
						continue
					if y != c and s.occ[y] >= 0:
						continue
					if y == c:
						continue
					out.append({"p": i, "k": [x, y], "m": PackedInt32Array([i, y]), "a": true})
		D.ILLUSIONISTA:
			for d in 6:
				var v := VIC[c * 6 + d]
				var dist := 1
				while v >= 0 and s.occ[v] < 0:
					v = VIC[v * 6 + d]
					dist += 1
				if v < 0 or dist < 2:
					continue
				var j := s.occ[v]
				if protetto(s, j, g):
					continue
				out.append({"p": i, "k": [v], "m": PackedInt32Array([i, v, j, c]), "a": true})
		D.RAMPINO:
			for d in 6:
				var v := VIC[c * 6 + d]
				var prima := c
				var dist := 1
				while v >= 0 and s.occ[v] < 0:
					prima = v
					v = VIC[v * 6 + d]
					dist += 1
				if v < 0 or dist < 2:
					continue
				var j := s.occ[v]
				out.append({"p": i, "k": [v, "vai"], "m": PackedInt32Array([i, prima]), "a": true})
				if not protetto(s, j, g):
					var accanto := VIC[c * 6 + d]
					out.append({"p": i, "k": [v, "trascina"], "m": PackedInt32Array([j, accanto]), "a": true})
		D.MANIPOLATRICE:
			for d in 6:
				var v := VIC[c * 6 + d]
				var dist := 1
				while v >= 0 and s.occ[v] < 0:
					v = VIC[v * 6 + d]
					dist += 1
				if v < 0 or dist < 2:
					continue
				var j := s.occ[v]
				if s.po[j] == g or protetto(s, j, g):
					continue
				for e in 6:
					var w := VIC[v * 6 + e]
					if w >= 0 and s.occ[w] < 0:
						out.append({"p": i, "k": [v, w], "m": PackedInt32Array([j, w]), "a": true})
		D.VAGABONDA:
			for x in N:
				if s.occ[x] < 0 and not adiacente_a_nemico(s, x, g):
					out.append({"p": i, "k": [x], "m": PackedInt32Array([i, x]), "a": true})
		D.BIRRAIO:
			for d in 6:
				var v := VIC[c * 6 + d]
				if v < 0:
					continue
				var j := s.occ[v]
				if j < 0 or s.po[j] != g:
					continue
				for e in 6:
					var w := VIC[v * 6 + e]
					if w >= 0 and s.occ[w] < 0:
						out.append({"p": i, "k": [v, w], "m": PackedInt32Array([j, w]), "a": true})
	return out

## Azioni legali del pezzo i: non possono far catturare o circondare il proprio Leader.
## Le azioni con lo stesso risultato si tengono una volta sola (quella con meno clic).
static func azioni_pezzo(s: Stato, i: int) -> Array:
	if s.fase != "azioni" or s.po[i] != s.turno or (s.agito >> i) & 1:
		return []
	var g := s.po[i]
	var grezze := _azioni_grezze(s, i)
	var visti := {}
	var out := []
	for a in grezze:
		var m: PackedInt32Array = a["m"]
		var firma := str(m)
		if m.size() == 2:
			firma = "%d>%d" % [m[0], m[1]]
		if visti.has(firma):
			var b: Dictionary = visti[firma]
			if b["k"].size() <= a["k"].size():
				continue
		var vecchie := _sposta(s, m)
		var ok := not perso(s, g)
		_annulla(s, vecchie)
		if not ok:
			continue
		if visti.has(firma):
			out.erase(visti[firma])
		visti[firma] = a
		out.append(a)
	return out

static func tutte_le_azioni(s: Stato) -> Array:
	var out := []
	for i in s.pt.size():
		if s.po[i] == s.turno and s.pc[i] >= 0:
			out.append_array(azioni_pezzo(s, i))
	return out

## caselle in cui può finire la Nemesi i (due passi senza tornare indietro; altrimenti uno; altrimenti nessuno)
static func opzioni_nemesi(s: Stato, i: int) -> PackedInt32Array:
	var c := s.pc[i]
	var due := {}
	var uno := {}
	for d in 6:
		var v := VIC[c * 6 + d]
		if v < 0 or s.occ[v] >= 0:
			continue
		uno[v] = true
		for e in 6:
			var w := VIC[v * 6 + e]
			if w >= 0 and w != c and s.occ[w] < 0:
				due[w] = true
	var scelte: Array = due.keys() if not due.is_empty() else uno.keys()
	# la Nemesi evita, se può, di circondare il proprio Leader
	var g := s.po[i]
	var buone := PackedInt32Array()
	var tutte := PackedInt32Array()
	for x in scelte:
		tutte.append(x)
		var vecchie := _sposta(s, PackedInt32Array([i, x]))
		if not perso(s, g):
			buone.append(x)
		_annulla(s, vecchie)
	return buone if not buone.is_empty() else tutte

# ============================================================================ reclutamento
static func caselle_libere_reclutamento(s: Stato, g: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for c in RECLUTA[g]:
		if s.occ[c] < 0:
			out.append(c)
	return out

## reclutamenti legali: {"t":"recluta","c":carta,"k":[caselle]}
static func reclutamenti(s: Stato) -> Array:
	var out := []
	var g := s.turno
	var libere := caselle_libere_reclutamento(s, g)
	for carta in s.mercato:
		if carta == D.EREMITA:
			for a in libere.size():
				for b in libere.size():
					if a == b:
						continue
					var ka := [libere[a], libere[b]]
					if _piazzamento_ok(s, g, ka):
						out.append({"t": "recluta", "c": carta, "k": ka})
		else:
			for x in libere:
				if _piazzamento_ok(s, g, [x]):
					out.append({"t": "recluta", "c": carta, "k": [x]})
	return out

static func _piazzamento_ok(s: Stato, g: int, caselle: Array) -> bool:
	# piazzare non può far perdere il proprio Leader
	var tmp := s.copia()
	for x in caselle:
		tmp.pt.append(D.ACROBATA); tmp.po.append(g); tmp.pc.append(x); tmp.occ[x] = tmp.pt.size() - 1
	return not perso(tmp, g)

static func puo_reclutare(s: Stato) -> bool:
	return s.carte[s.turno].size() < 5 and not s.mercato.is_empty() and not reclutamenti(s).is_empty()

# ============================================================================ comandi legali
static func comandi(s: Stato) -> Array:
	var out := []
	match s.fase:
		"bando":
			for c in s.mercato:
				out.append({"t": "bandisci", "c": c})
		"azioni":
			for a in tutte_le_azioni(s):
				out.append({"t": "azione", "p": a["p"], "k": a["k"]})
			out.append({"t": "fine"})
		"recluta":
			out = reclutamenti(s)
		"nemesi":
			for x in s.nemesi_opz:
				out.append({"t": "nemesi", "k": [x]})
	return out

## trova l'azione corrispondente a un comando {"t":"azione","p","k"}
static func trova_azione(s: Stato, cmd: Dictionary) -> Dictionary:
	var p := int(cmd.get("p", -1))
	if p < 0 or p >= s.pt.size():
		return {}
	var k: Array = cmd.get("k", [])
	for a in azioni_pezzo(s, p):
		if _stessi_clic(a["k"], k):
			return a
	return {}

static func _stessi_clic(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for n in a.size():
		if typeof(a[n]) == TYPE_STRING or typeof(b[n]) == TYPE_STRING:
			if str(a[n]) != str(b[n]):
				return false
		elif int(a[n]) != int(b[n]):
			return false
	return true

# ============================================================================ esecuzione
## Esegue un comando. Restituisce le righe di diario (vuoto se il comando non è legale).
static func esegui(s: Stato, cmd: Dictionary) -> Array:
	var log := []
	if s.fase == "fine":
		return log
	var t := str(cmd.get("t", ""))
	match t:
		"bandisci":
			if s.fase != "bando":
				return log
			var c := int(cmd["c"])
			if not s.mercato.has(c):
				return log
			s.mercato.erase(c)
			s.banditi.append(c)
			s.bandi += 1
			log.append("%s bandisce: %s." % [D.COLORE_GIOCATORE[s.chi_banda], D.NOME_CARTA[c]])
			s.ultimo = {"t": "bandisci", "c": c, "g": s.chi_banda}
			if s.bandi % 2 == 1:
				s.chi_banda = 1 - s.chi_banda
			else:
				s.fase = "azioni"
				s.agito = 0
		"azione":
			if s.fase != "azioni":
				return log
			var a: Dictionary = cmd["_a"] if cmd.has("_a") else trova_azione(s, cmd)
			if a.is_empty():
				return log
			var i: int = a["p"]
			var g: int = s.po[i]
			var prima := [s.pc[0], s.pc[1]]
			var desc := _descrivi(s, a)
			_sposta(s, a["m"])
			s.agito |= 1 << i
			log.append(desc)
			s.ultimo = {"t": "azione", "p": i, "k": a["k"], "m": Array(a["m"]), "da": prima, "a": a["a"]}
			if perso(s, 1 - g):
				_vittoria(s, g, log)
				return log
			_controlla_nemesi(s, prima, log)
		"fine":
			if s.fase != "azioni":
				return log
			log.append("%s termina le azioni." % D.COLORE_GIOCATORE[s.turno])
			s.ultimo = {"t": "fine", "g": s.turno}
			_fine_azioni(s, log)
		"recluta":
			if s.fase != "recluta":
				return log
			var ok := false
			for r in reclutamenti(s):
				if int(r["c"]) == int(cmd["c"]) and _stessi_clic(r["k"], cmd["k"]):
					ok = true
			if not ok:
				return log
			var c := int(cmd["c"])
			var g := s.turno
			s.mercato.erase(c)
			s.carte[g].append(c)
			var k: Array = cmd["k"]
			var tipi := [c] if c != D.EREMITA else [D.EREMITA, D.CUCCIOLO]
			var nuovi := []
			for n in tipi.size():
				s.pt.append(tipi[n]); s.po.append(g); s.pc.append(int(k[n]))
				s.occ[int(k[n])] = s.pt.size() - 1
				nuovi.append(s.pt.size() - 1)
			for p in nuovi:   # i nuovi arrivati agiranno dal prossimo turno
				s.agito |= 1 << p
			log.append("%s recluta %s." % [D.COLORE_GIOCATORE[g], D.NOME_CARTA[c]])
			s.ultimo = {"t": "recluta", "c": c, "g": g, "nuovi": nuovi}
			if not s.esperto and not s.mazzo.is_empty():
				s.mercato.append(s.mazzo.pop_back())
			if perso(s, 1 - g):
				_vittoria(s, g, log)
				return log
			s.reclute -= 1
			if s.reclute <= 0 or not puo_reclutare(s):
				_fine_turno(s, log)
		"nemesi":
			if s.fase != "nemesi":
				return log
			var x := int(cmd["k"][0])
			if not s.nemesi_opz.has(x):
				return log
			var i := s.nemesi_pezzo
			var da := s.pc[i]
			_sposta(s, PackedInt32Array([i, x]))
			log.append("La Nemesi %s insegue il Leader." % D.AGG_GIOCATORE_F[s.po[i]])
			s.ultimo = {"t": "nemesi", "p": i, "m": [i, x], "da_casella": da}
			s.nemesi_pezzo = -1
			s.nemesi_opz = PackedInt32Array()
			s.fase = "azioni"
			var g := s.po[i]
			if perso(s, 1 - g):
				_vittoria(s, g, log)
			elif perso(s, g):
				_vittoria(s, 1 - g, log)
	return log

static func _nessuna_azione(s: Stato) -> bool:
	return tutte_le_azioni(s).is_empty()

static func _vittoria(s: Stato, g: int, log: Array) -> void:
	s.vincitore = g
	s.fase = "fine"
	if catturato(s, 1 - g):
		s.motivo = "Il Leader %s è catturato!" % D.AGG_GIOCATORE[1 - g]
	else:
		s.motivo = "Il Leader %s è circondato!" % D.AGG_GIOCATORE[1 - g]
	log.append(s.motivo + " Vince il " + D.COLORE_GIOCATORE[g] + ".")

static func _controlla_nemesi(s: Stato, prima: Array, log: Array) -> void:
	for g in 2:
		if s.pc[g] == prima[g]:
			continue
		# si è mosso il Leader di g: si muove la Nemesi dell'avversario
		var n := s.ha_tipo(1 - g, D.NEMESI)
		if n < 0:
			continue
		var opz := opzioni_nemesi(s, n)
		if opz.is_empty():
			log.append("La Nemesi %s non ha spazio per muoversi." % D.AGG_GIOCATORE_F[1 - g])
			continue
		s.fase = "nemesi"
		s.nemesi_pezzo = n
		s.nemesi_opz = opz
		return

static func _fine_azioni(s: Stato, log: Array) -> void:
	var g := s.turno
	if s.carte[g].size() < 5 and not s.mercato.is_empty():
		s.reclute = 2 if (g != s.primo and s.n_turno == 1) else 1
		s.fase = "recluta"
		if not puo_reclutare(s):
			log.append("%s non ha caselle di reclutamento libere: niente reclutamento." % D.COLORE_GIOCATORE[g])
			_fine_turno(s, log)
		return
	_fine_turno(s, log)

static func _fine_turno(s: Stato, log: Array) -> void:
	s.mosse += 1
	if s.turno != s.primo:
		s.n_turno += 1
	s.turno = 1 - s.turno
	s.agito = 0
	s.reclute = 0
	s.fase = "azioni"
	# Esperto: secondo bando quando entrambi hanno tre personaggi
	if s.esperto and s.bandi == 2 and s.carte[0].size() >= 3 and s.carte[1].size() >= 3:
		s.fase = "bando"
		s.chi_banda = s.primo
	# patta per ripetizione o durata
	var k := s.chiave()
	var n := int(s.storia.get(k, 0)) + 1
	if not s.sim:
		s.storia[k] = n
	if n >= 3:
		s.vincitore = 2
		s.fase = "fine"
		s.motivo = "La stessa posizione si è ripetuta tre volte: patta."
		log.append(s.motivo)
	elif s.mosse >= MAX_TURNI:
		s.vincitore = 2
		s.fase = "fine"
		s.motivo = "Troppi turni senza vincitore: patta."
		log.append(s.motivo)

# ============================================================================ descrizioni per il diario
static func _descrivi(s: Stato, a: Dictionary) -> String:
	var i: int = a["p"]
	var g: int = s.po[i]
	var t: int = s.pt[i]
	var chi := D.nome_pezzo(t, g)
	chi = chi.substr(0, 1).to_upper() + chi.substr(1)
	var k: Array = a["k"]
	if not a["a"]:
		return chi + " si muove."
	match t:
		D.ACROBATA:
			return chi + (" salta due volte." if k.size() > 1 else " salta.")
		D.CAVALIERE:
			return chi + " galoppa di due caselle."
		D.BRUTO:
			var j := s.occ[int(k[0])]
			return chi + " spinge " + D.nome_pezzo(s.pt[j], s.po[j]) + "."
		D.GUARDIA:
			return chi + " corre accanto al suo Leader."
		D.ILLUSIONISTA:
			var j := s.occ[int(k[0])]
			return chi + " scambia di posto con " + D.nome_pezzo(s.pt[j], s.po[j]) + "."
		D.RAMPINO:
			var j := s.occ[int(k[0])]
			if str(k[1]) == "vai":
				return chi + " si lancia fino a " + D.nome_pezzo(s.pt[j], s.po[j]) + "."
			return chi + " trascina a sé " + D.nome_pezzo(s.pt[j], s.po[j]) + "."
		D.MANIPOLATRICE:
			var j := s.occ[int(k[0])]
			return chi + " sposta " + D.nome_pezzo(s.pt[j], s.po[j]) + "."
		D.VAGABONDA:
			return chi + " vaga lontano dai nemici."
		D.BIRRAIO:
			var j := s.occ[int(k[0])]
			return chi + " sposta " + D.nome_pezzo(s.pt[j], s.po[j]) + "."
	return chi + " usa la sua abilità."
