class_name IA
extends RefCounted
## Giocatore artificiale per Leaders.
##
## Come pensa (dai consigli dei giocatori esperti di Board Game Arena e delle recensioni):
##  - la mobilità vince: Lanciarampino, Vagabonda, Acrobata, Illusionista e Cavaliere valgono di più;
##  - aprire avanzando il Leader, controllare il centro, "inondare" la metà avversaria con due o tre pezzi;
##  - non chiudere il proprio Leader in un angolo o dietro i propri pezzi: si perde anche se è circondato da alleati;
##  - sinergie: Visir + Guardia Reale, Manipolatrice + Illusionista, Mastro Birraio + Nemesi;
##  - contromosse: Carceriere contro molte abilità attive, Protettore contro chi sposta i nemici;
##  - reclutare anche per togliere all'avversario il personaggio migliore per lui.
##
## La ricerca esplora le sequenze di azioni del turno (in ogni ordine), valuta la posizione finale
## e scarta le mosse che lasciano all'avversario una vittoria immediata.

const D := preload("res://scripts/dati.gd")
const RG := preload("res://scripts/regole.gd")

const INF := 1000000.0

## valore di base dei personaggi per il reclutamento
const VALORE := {
	D.RAMPINO: 9.0, D.VAGABONDA: 9.0, D.ACROBATA: 8.5, D.ILLUSIONISTA: 8.0, D.ASSASSINO: 8.0,
	D.CAVALIERE: 7.0, D.GUARDIA: 7.0, D.MANIPOLATRICE: 7.0, D.BRUTO: 6.5, D.ARCIERA: 6.5,
	D.CARCERIERE: 6.0, D.PROTETTORE: 6.0, D.EREMITA: 6.5, D.BIRRAIO: 5.0, D.VISIR: 5.5, D.NEMESI: 4.5,
}

var livello := 1          # 0 facile, 1 normale, 2 esperto
var rng := RandomNumberGenerator.new()

# parametri per livello
var budget := 900
var controlli := 5
var budget_controllo := 900
var rumore := 0.0

func _init(liv := 1, seme := 0) -> void:
	livello = liv
	rng.seed = seme if seme != 0 else int(Time.get_ticks_usec())
	match liv:
		0:
			budget = 120; controlli = 1; budget_controllo = 150; rumore = 70.0
		1:
			budget = 700; controlli = 12; budget_controllo = 900; rumore = 8.0
		_:
			budget = 1300; controlli = 40; budget_controllo = 1600; rumore = 0.0

# ============================================================================ valutazione
## quanti nemici "contano" per la cattura del Leader di g adesso
static func pressione(s, g: int) -> float:
	var l: int = s.pc[g]
	if l < 0:
		return 0.0
	var n := 0.0
	for d in 6:
		var v: int = RG.VIC[l * 6 + d]
		if v < 0:
			continue
		var j: int = s.occ[v]
		if j >= 0 and s.po[j] != g:
			var t: int = s.pt[j]
			if t == D.ASSASSINO:
				n += 2.0
			elif t != D.CUCCIOLO and t != D.ARCIERA:
				n += 1.0
		var v2: int = RG.VIC[v * 6 + d]
		if v2 >= 0:
			var k: int = s.occ[v2]
			if k >= 0 and s.po[k] != g and s.pt[k] == D.ARCIERA:
				n += 1.0
	return n

static func liberi(s, g: int) -> int:
	var l: int = s.pc[g]
	var n := 0
	for d in 6:
		var v: int = RG.VIC[l * 6 + d]
		if v >= 0 and s.occ[v] < 0:
			n += 1
	return n

static func vicini_tot(c: int) -> int:
	var n := 0
	for d in 6:
		if RG.VIC[c * 6 + d] >= 0:
			n += 1
	return n

## pezzi di "chi" che con una sola azione possono contribuire a catturare il Leader di "bersaglio"
static func minacce(s, chi: int, bersaglio: int) -> float:
	var l: int = s.pc[bersaglio]
	var tot := 0.0
	var vecchio_turno: int = s.turno
	for i in s.pt.size():
		if s.po[i] != chi or s.pc[i] < 0 or i == chi:
			continue
		var t: int = s.pt[i]
		if t == D.CUCCIOLO:
			continue
		var c: int = s.pc[i]
		var gia := false
		if t == D.ARCIERA:
			gia = RG.distanza(c, l) == 2 and _in_linea(c, l)
		elif RG.adiacenti(c, l):
			gia = true
		if gia:
			continue   # già contato nella pressione
		var arriva := false
		if t == D.NEMESI:
			arriva = RG.distanza(c, l) <= 3
		else:
			var raggio := 1
			if RG.distanza(c, l) <= 3 or D.CATEGORIA[t] == 0:
				for a in RG._azioni_grezze(s, i):
					var m: PackedInt32Array = a["m"]
					for k in range(0, m.size(), 2):
						if m[k] == i:
							var dst: int = m[k + 1]
							if t == D.ARCIERA:
								if RG.distanza(dst, l) == 2 and _in_linea(dst, l):
									arriva = true
							elif RG.adiacenti(dst, l):
								arriva = true
						elif m[k] == bersaglio:
							arriva = true   # sposta il Leader nemico: pericoloso
					if arriva:
						break
		if arriva:
			tot += 2.0 if t == D.ASSASSINO else 1.0
	s.turno = vecchio_turno
	return tot

static func _in_linea(a: int, b: int) -> bool:
	var dq: int = RG.Q[b] - RG.Q[a]
	var dr: int = RG.R[b] - RG.R[a]
	return dq == 0 or dr == 0 or dq + dr == 0

## valutazione statica dal punto di vista di g, dopo il turno di g (muove l'avversario)
func valuta(s, g: int) -> float:
	if s.vincitore == g:
		return INF
	if s.vincitore == 1 - g:
		return -INF
	if s.vincitore == 2:
		return -50.0
	var o := 1 - g
	var v := 0.0
	# --- difesa del mio Leader (l'avversario muove per primo: pesa di più)
	var p_me := pressione(s, g)
	var m_me := minacce(s, o, g)
	var pot_me := p_me + m_me
	v -= p_me * 120.0
	v -= m_me * 55.0
	if pot_me >= 2.0:
		v -= 260.0
	var lib := liberi(s, g)
	var tot := vicini_tot(s.pc[g])
	if lib <= 1:
		v -= 220.0
	elif lib == 2:
		v -= 70.0
	v -= (6 - tot) * 22.0   # Leader sul bordo o in un angolo
	# --- attacco al Leader avversario
	var p_lui := pressione(s, o)
	var m_lui := minacce(s, g, o)
	v += p_lui * 85.0
	v += m_lui * 35.0
	if p_lui + m_lui >= 2.0:
		v += 90.0
	var lib_o := liberi(s, o)
	v += (6 - lib_o) * 14.0
	v += (6 - vicini_tot(s.pc[o])) * 10.0
	# --- posizione dei pezzi: verso il Leader avversario e verso il centro
	var lo: int = s.pc[o]
	var lm: int = s.pc[g]
	for i in s.pt.size():
		if s.pc[i] < 0:
			continue
		var c: int = s.pc[i]
		var centro := 3 - RG.distanza(c, 18)
		if s.po[i] == g:
			if i == g:
				v += centro * 6.0
			else:
				v += (6 - RG.distanza(c, lo)) * 9.0 + centro * 4.0
				# un difensore vicino al proprio Leader è utile, ma non deve chiuderlo
				if RG.distanza(c, lm) == 1:
					v += 6.0
		else:
			if i != o:
				var dl := RG.distanza(c, lm)
				v -= (6 - dl) * 7.0
				if dl <= 2:
					v -= 14.0 if s.pt[i] != D.CUCCIOLO else 4.0
	# --- squadra
	v += (s.carte[g].size() - s.carte[o].size()) * 40.0
	return v

# ============================================================================ reclutamento
func valore_carta(s, carta: int, g: int) -> float:
	var v: float = VALORE.get(carta, 5.0)
	var mie: Array = s.carte[g]
	var sue: Array = s.carte[1 - g]
	if carta == D.VISIR and mie.has(D.GUARDIA): v += 2.0
	if carta == D.GUARDIA and mie.has(D.VISIR): v += 2.0
	if carta == D.MANIPOLATRICE and mie.has(D.ILLUSIONISTA): v += 1.0
	if carta == D.ILLUSIONISTA and mie.has(D.MANIPOLATRICE): v += 1.0
	if carta == D.BIRRAIO and mie.has(D.NEMESI): v += 1.5
	if carta == D.NEMESI and mie.has(D.BIRRAIO): v += 1.5
	var attive := 0
	var spostatori := 0
	for c in sue:
		if c > 0 and D.CATEGORIA[c] == 0:
			attive += 1
		if c in [D.BRUTO, D.RAMPINO, D.MANIPOLATRICE, D.ILLUSIONISTA]:
			spostatori += 1
	if carta == D.CARCERIERE: v += attive * 0.6
	if carta == D.PROTETTORE: v += spostatori * 0.8
	# due pezzi molto mobili insieme sono fortissimi
	var mobili := 0
	for c in mie:
		if c in [D.RAMPINO, D.VAGABONDA, D.ACROBATA, D.ILLUSIONISTA, D.CAVALIERE]:
			mobili += 1
	if carta in [D.RAMPINO, D.VAGABONDA, D.ACROBATA, D.ILLUSIONISTA, D.CAVALIERE] and mobili >= 1:
		v += 1.0
	return v

func scegli_reclutamento(s, g: int) -> Dictionary:
	var opz: Array = RG.reclutamenti(s)
	if opz.is_empty():
		return {}
	# carte migliori (per me e per togliere la migliore all'avversario)
	var punti := {}
	for c in s.mercato:
		punti[c] = valore_carta(s, c, g) + 0.45 * valore_carta(s, c, 1 - g) + rng.randf() * (0.8 if livello == 0 else 0.15)
	var migliori: Array = punti.keys()
	migliori.sort_custom(func(a, b): return punti[a] > punti[b])
	var prova := migliori.slice(0, 3 if livello > 0 else 1)
	var best := {}
	var bv := -INF * 2
	for r in opz:
		if not prova.has(int(r["c"])):
			continue
		var ns = s.copia()
		RG.esegui(ns, r)
		var v: float = punti[int(r["c"])] * 30.0
		if ns.vincitore == g:
			v = INF
		else:
			ns.turno = g
			v += valuta(ns, g)
		if v > bv:
			bv = v
			best = r
	return best if not best.is_empty() else opz[0]

func scegli_bando(s, g: int) -> Dictionary:
	var best := -1
	var bv := -INF
	for c in s.mercato:
		# toglie il personaggio che servirebbe di più all'avversario (e che non mi serve tanto)
		var v := valore_carta(s, c, 1 - g) - 0.3 * valore_carta(s, c, g) + rng.randf() * 0.3
		if v > bv:
			bv = v
			best = c
	return {"t": "bandisci", "c": best}

func scegli_nemesi(s, g: int) -> Dictionary:
	var best := -1
	var bv := -INF * 2
	for x in s.nemesi_opz:
		var ns = s.copia()
		RG.esegui(ns, {"t": "nemesi", "k": [x]})
		var v := valuta(ns, g) if ns.vincitore != g else INF
		if v > bv:
			bv = v
			best = x
	return {"t": "nemesi", "k": [best]}

# ============================================================================ ricerca del turno
## Ricerca passo passo (per non bloccare lo schermo): si crea, poi si chiama passo() finché finito è vero.
class Ricerca:
	var ia
	var g := 0
	var radice
	var pila := []          # [stato, sequenza]
	var visti := {}
	var nodi := 0
	var candidati := []     # [valore, sequenza, stato finale]
	var finito := false
	var vincente := []
	var fase_controllo := false
	var idx_controllo := 0
	var scelta := []
	var sicuri := []        # [valore, piano, stato dopo il turno]

	func _init(p_ia, s, p_g: int) -> void:
		ia = p_ia
		g = p_g
		radice = s
		pila.append([s, []])

	## esegue al massimo n nodi; restituisce true quando la scelta è pronta
	func passo(n: int) -> bool:
		if finito:
			return true
		var fatti := 0
		while fatti < n and not pila.is_empty() and not fase_controllo:
			var e = pila.pop_back()
			var s = e[0]
			var seq: Array = e[1]
			if e.size() > 2:
				# nodo da espandere: applica l'azione al padre
				s = s.copia()
				var a: Dictionary = e[2]
				var cmd := {"t": "azione", "p": a["p"], "k": a["k"], "_a": a}
				RG.esegui(s, cmd)
				seq = seq.duplicate()
				seq.append({"t": "azione", "p": a["p"], "k": a["k"]})
				if s.vincitore == g:
					scelta = seq
					finito = true
					return true
				if s.fase == "nemesi":
					var proprietario: int = s.po[s.nemesi_pezzo]
					var c2: Dictionary = ia.scegli_nemesi(s, g) if proprietario == g else _nemesi_peggiore(s)
					RG.esegui(s, c2)
					seq.append(c2)
					if s.vincitore == g:
						scelta = seq
						finito = true
						return true
					if s.vincitore == 1 - g:
						continue
			fatti += 1
			nodi += 1
			var k: String = s.chiave() + "#" + str(s.agito)
			if visti.has(k):
				continue
			visti[k] = true
			var v: float = ia.valuta(s, g) + (ia.rng.randf() - 0.5) * ia.rumore
			candidati.append([v, seq, s])
			if nodi >= ia.budget:
				pila.clear()
				break
			var azioni: Array = RG.tutte_le_azioni(s)
			var lo: int = s.pc[1 - g]
			var ordinate := []
			for a in azioni:
				ordinate.append([_punteggio_rapido(s, a, lo), a])
			ordinate.sort_custom(func(x, y): return x[0] < y[0])
			for o in ordinate:
				pila.append([s, seq, o[1]])
		if (pila.is_empty() or nodi >= ia.budget) and not fase_controllo:
			fase_controllo = true
			candidati.sort_custom(func(a, b): return a[0] > b[0])
			idx_controllo = 0
		if fase_controllo:
			# controlla i candidati dal migliore: il primo che non lascia una vittoria immediata all'avversario
			# (provando anche reclutamenti diversi, che possono bloccare la minaccia) è la scelta
			var controllati := 0
			var limite := mini(candidati.size(), ia.controlli)
			while idx_controllo < limite and controllati < maxi(1, n / 300):
				var cand = candidati[idx_controllo]
				idx_controllo += 1
				controllati += 1
				var esito := _sicuro(cand[2])
				if esito["ok"]:
					var piano_c: Array = cand[1].duplicate()
					piano_c.append({"t": "fine"})
					piano_c.append_array(esito["recluta"])
					sicuri.append([cand[0], piano_c, esito["stato"]])
					# Normale: basta la prima mossa sicura. Esperto: confronta le prime tre guardando la risposta avversaria
					if ia.livello < 2 or sicuri.size() >= 3:
						_scegli_tra_sicuri()
						return true
			if idx_controllo >= limite:
				if not sicuri.is_empty():
					_scegli_tra_sicuri()
					return true
				# nessuna mossa sicura tra quelle controllate: la migliore secondo la valutazione
				scelta = candidati[0][1].duplicate() if not candidati.is_empty() else []
				finito = true
		return finito

	## tra le mosse sicure: con una sola si prende quella; altrimenti si guarda la migliore risposta avversaria
	func _scegli_tra_sicuri() -> void:
		finito = true
		if sicuri.size() == 1 or ia.livello < 2:
			scelta = sicuri[0][1]
			return
		var best := -INF * 4
		for c in sicuri:
			var st = c[2]
			var v: float = -INF
			if st.vincitore == g:
				v = INF
			elif st.fase == "azioni" and st.turno == 1 - g:
				var avv = IA.new(1, 7)
				avv.budget = 160
				avv.controlli = 1
				avv.budget_controllo = 200
				var r = Ricerca.new(avv, st.copia(), 1 - g)
				while not r.passo(400):
					pass
				var dopo = st.copia()
				for cmd in r.scelta:
					if dopo.fase == "fine" or dopo.attore() != 1 - g:
						break
					if cmd["t"] == "nemesi" and dopo.fase != "nemesi":
						continue
					RG.esegui(dopo, cmd)
				# valore per me dopo la sua risposta: tocca a me (la mia valutazione è pensata dopo il mio turno, si inverte il segno della sua)
				v = -ia.valuta(dopo, 1 - g) * 0.7 + c[0] * 0.3
			else:
				v = c[0]
			if v > best:
				best = v
				scelta = c[1]

	## dopo questa posizione (fine azioni + reclutamento) l'avversario non può vincere subito?
	func _sicuro(st) -> Dictionary:
		var ns = st.copia()
		RG.esegui(ns, {"t": "fine"})
		if ns.fase != "recluta" or ns.turno != g:
			return {"ok": not ia.puo_vincere(ns, 1 - g, ia.budget_controllo), "recluta": [], "stato": ns}
		# prima il reclutamento preferito, poi gli altri (al massimo qualche prova)
		var pref: Dictionary = ia.scegli_reclutamento(ns, g)
		var prove := [pref]
		if ia.livello > 0:
			var tutte: Array = RG.reclutamenti(ns)
			var punti := []
			for r in tutte:
				if r == pref:
					continue
				punti.append([ia.valore_carta(ns, int(r["c"]), g) + ia.rng.randf() * 0.01, r])
			punti.sort_custom(func(x, y): return x[0] > y[0])
			for x in punti.slice(0, 5 if ia.livello == 1 else 10):
				prove.append(x[1])
		for r in prove:
			if r.is_empty():
				continue
			var n2 = ns.copia()
			var cmds := []
			RG.esegui(n2, r)
			cmds.append(r)
			var guard := 0
			while n2.fase == "recluta" and n2.turno == g and guard < 2:
				var r2: Dictionary = ia.scegli_reclutamento(n2, g)
				if r2.is_empty():
					break
				RG.esegui(n2, r2)
				cmds.append(r2)
				guard += 1
			if n2.vincitore == g or not ia.puo_vincere(n2, 1 - g, ia.budget_controllo):
				return {"ok": true, "recluta": cmds, "stato": n2}
		return {"ok": false, "recluta": [], "stato": ns}

	## ordine di esplorazione: prima le azioni che avvicinano i miei pezzi al Leader nemico o lo spostano
	func _punteggio_rapido(s, a: Dictionary, lo: int) -> float:
		var m: PackedInt32Array = a["m"]
		var p := 0.0
		for k in range(0, m.size(), 2):
			var i: int = m[k]
			if i == 1 - g:
				p += 4.0
			elif s.po[i] == g and i != g:
				p += float(RG.distanza(s.pc[i], lo) - RG.distanza(m[k + 1], lo))
		if a["a"]:
			p += 0.5
		return p

	func _nemesi_peggiore(s) -> Dictionary:
		var best := -1
		var bv := INF * 2
		for x in s.nemesi_opz:
			var ns = s.copia()
			RG.esegui(ns, {"t": "nemesi", "k": [x]})
			var v: float = ia.valuta(ns, g)
			if v < bv:
				bv = v
				best = x
		return {"t": "nemesi", "k": [best]}

	## stato dopo "fine" e il reclutamento scelto dall'IA (per controllare la risposta avversaria)
	func _dopo_reclutamento(s):
		var ns = s.copia()
		RG.esegui(ns, {"t": "fine"})
		var guard := 0
		while ns.fase == "recluta" and ns.turno == g and guard < 3:
			var r: Dictionary = ia.scegli_reclutamento(ns, g)
			if r.is_empty():
				break
			RG.esegui(ns, r)
			guard += 1
		return ns

## l'avversario (giocatore g, che ha il turno in s) può vincere in questo turno?
func puo_vincere(s, g: int, limite: int) -> bool:
	if s.vincitore == g:
		return true
	if s.vincitore >= 0:
		return false
	if s.fase == "bando":
		return false
	# in ampiezza: prima le combinazioni di una o due azioni (le minacce vere di solito sono lì)
	var pila := [s]
	var testa := 0
	var visti := {}
	var nodi := 0
	while testa < pila.size() and nodi < limite:
		var st = pila[testa]
		testa += 1
		nodi += 1
		var k: String = st.chiave() + "#" + str(st.agito)
		if visti.has(k):
			continue
		visti[k] = true
		if st.fase == "azioni" and _vince_reclutando(st, g):
			return true
		if st.fase != "azioni":
			continue
		for a in RG.tutte_le_azioni(st):
			var ns = st.copia()
			RG.esegui(ns, {"t": "azione", "p": a["p"], "k": a["k"], "_a": a})
			if ns.vincitore == g:
				return true
			if ns.fase == "nemesi":
				# la Nemesi la muove il suo proprietario: se è dell'avversario sceglie la difesa migliore
				var prop: int = ns.po[ns.nemesi_pezzo]
				var opz: PackedInt32Array = ns.nemesi_opz
				var tutte_vincono := prop != g
				var una_vince := false
				for x in opz:
					var n2 = ns.copia()
					RG.esegui(n2, {"t": "nemesi", "k": [x]})
					if n2.vincitore == g:
						una_vince = true
					else:
						tutte_vincono = false
				if (prop == g and una_vince) or (prop != g and tutte_vincono and not opz.is_empty()):
					return true
				RG.esegui(ns, {"t": "nemesi", "k": [opz[0]]})
				if ns.vincitore >= 0:
					continue
			# esplora solo le azioni che avvicinano qualcosa al Leader nemico o lo spostano
			pila.append(ns)
	return false

## g può vincere piazzando un nuovo personaggio accanto al Leader avversario?
func _vince_reclutando(s, g: int) -> bool:
	if s.carte[g].size() >= 5 or s.mercato.is_empty():
		return false
	var l: int = s.pc[1 - g]
	var vicine := false
	for c in RG.RECLUTA[g]:
		if s.occ[c] < 0 and RG.distanza(c, l) <= 2:
			vicine = true
	if not vicine:
		return false
	var ns = s.copia()
	ns.fase = "recluta"
	ns.reclute = 1
	ns.turno = g
	for r in RG.reclutamenti(ns):
		var n2 = ns.copia()
		RG.esegui(n2, r)
		if n2.vincitore == g:
			return true
	return false
