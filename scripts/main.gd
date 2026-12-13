extends Control
## Leaders: menu, partita (tabellone 2D/3D, squadre, personaggi disponibili), IA, partita online,
## TV e telefoni, tutorial, partita guidata, regolamento, replay finale.

const D := preload("res://scripts/dati.gd")
const RG := preload("res://scripts/regole.gd")
const IAC := preload("res://scripts/ia.gd")
const GU := preload("res://scripts/guida.gd")

# colori art déco: nero, oro, avorio
const NOTTE := Color(0.07, 0.065, 0.06)
const PANNELLO := Color(0.1, 0.092, 0.085)
const PANNELLO2 := Color(0.16, 0.145, 0.13)
const ORO := Color(0.86, 0.69, 0.33)
const ORO2 := Color(1.0, 0.86, 0.52)
const AVORIO := Color(0.95, 0.92, 0.85)
const GRIGIO := Color(0.62, 0.6, 0.56)
const ROSSO := Color(0.66, 0.2, 0.16)
const VERDE := Color(0.25, 0.5, 0.36)
const C_MUOVI := Color(0.45, 0.88, 0.62)
const C_ABIL := Color(1.0, 0.76, 0.3)
const C_BERS := Color(1.0, 0.45, 0.4)
const C_NEMESI := Color(0.78, 0.52, 1.0)
const C_RECL := Color(1.0, 0.82, 0.35)

var font_t: Font      # Federo (titoli art déco)
var font_b: Font      # Barlow Semi Condensed
var font_m: Font
var radice: Control
var strato_mappa: Control
var mappa2d: Mappa2D
var mappa3d: Mappa3D
var vista3d := true
var rete: Rete
var schermo := "menu"
var sporco := true
var par := {}

# impostazioni della nuova partita
var modo := "ia"            # ia, locale, online, tv
var esperto := false
var colore := 0             # colore del giocatore umano (vs IA / online): 0 Bianco, 1 Nero, 2 a caso
var chi_inizia := 2         # 0 Bianco, 1 Nero, 2 a caso
var livello := 1
var guidata := false

# partita
var S = null                # Regole.Stato
var posti: Array = []       # per giocatore: {tipo: umano/ia/online/telefono, nome, slot}
var ia: Array = [null, null]
var ricerca = null
var piano: Array = []
var attesa_ia := 0.0
var sel_pezzo := -1
var prefisso: Array = []
var sel_carta := -1
var recl_k: Array = []
var annulla: Array = []
var diario: Array = []
var storia_stati: Array = []
var zoom_carta := ""
var mostra_mercato := false
var mostra_diario := false
var consiglio := ""
var consiglio_cmd := {}
var ricerca_consiglio = null
var salvato := ""
var versione := 0
var banner := ""
var banner_t := 0.0
var fine_vista := false
var replay := {}
var tutorial := -1          # lezione del tutorial in corso
var tut_fatto := false
var pagina_regole := 0

# online / TV
var stanza_posti := {}      # slot -> {uid, nome}
var ospite := false         # questo schermo è un giocatore online collegato alla stanza di un altro
var ospite_codice := ""
var ospite_nome := ""
var ospite_stato := ""
var ospite_slot := -1
var ospite_g := -1
var ospite_v := -1
var inviato := false

func _ready() -> void:
	RG.prepara()
	font_t = load("res://assets/font/Federo-Regular.ttf")
	font_b = load("res://assets/font/BarlowSemiCondensed-Medium.ttf")
	font_m = load("res://assets/font/BarlowSemiCondensed-SemiBold.ttf")
	var th := Theme.new()
	th.default_font = font_b
	th.default_font_size = 20
	theme = th
	strato_mappa = Control.new()
	strato_mappa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(strato_mappa)
	mappa2d = Mappa2D.new()
	mappa2d.font = font_m
	strato_mappa.add_child(mappa2d)
	mappa2d.casella_cliccata.connect(_casella)
	mappa3d = Mappa3D.new()
	strato_mappa.add_child(mappa3d)
	mappa3d.casella_cliccata.connect(_casella)
	radice = Control.new()
	radice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(radice)
	rete = Rete.new()
	add_child(rete)
	rete.evento.connect(_evento)
	par = rete.parametri()
	for a in OS.get_cmdline_user_args():
		if a.contains("="):
			par[a.get_slice("=", 0)] = a.get_slice("=", 1)
		else:
			par[a] = "1"
	salvato = rete.carica("leaders_salvato") if rete.web else _leggi_file("user://salvato.json")
	var v := rete.carica("leaders_vista") if rete.web else ""
	if v == "2d":
		vista3d = false
	if par.has("s"):
		ospite_codice = str(par["s"]).to_upper().left(4)
		ospite_nome = rete.carica("leaders_nome")
		schermo = "entra"
	if rete.web:
		rete.inizia()
	get_viewport().size_changed.connect(func(): sporco = true)
	if par.has("prova"):
		_prova.call_deferred(str(par["prova"]))
	if par.has("s") and par.has("nome"):
		_entra_subito.call_deferred()

## entra direttamente nella stanza del link (?s=CODICE&nome=...)
func _entra_subito() -> void:
	ospite_nome = str(par["nome"]).left(16)
	while rete.web and not rete.pronto_rete():
		await get_tree().create_timer(0.3).timeout
	ospite = true
	ospite_stato = "entro"
	rete.entra(ospite_codice, ospite_nome, 1)
	sporco = true

func _leggi_file(p: String) -> String:
	if not FileAccess.file_exists(p):
		return ""
	return FileAccess.open(p, FileAccess.READ).get_as_text()

func _scrivi_file(p: String, t: String) -> void:
	var f := FileAccess.open(p, FileAccess.WRITE)
	if f:
		f.store_string(t)

# ============================================================================ ciclo
func _process(d: float) -> void:
	if banner_t > 0.0:
		banner_t -= d
		if banner_t <= 0.0:
			banner = ""
			sporco = true
	if not replay.is_empty():
		_passo_replay(d)
	elif schermo == "tavolo" and S != null and not ospite and tutorial < 0:
		_turno_ia(d)
		_calcola_consiglio()
	if sporco:
		sporco = false
		ridisegna()

func _mappe_ferme() -> bool:
	return not mappa2d.in_movimento() and not mappa3d.in_movimento()

## il giocatore che deve decidere è il computer?
func _attore_ia() -> bool:
	if S == null or S.fase == "fine":
		return false
	return posti[S.attore()]["tipo"] == "ia"

func _turno_ia(d: float) -> void:
	if not _attore_ia():
		ricerca = null
		piano = []
		return
	if not _mappe_ferme():
		return
	attesa_ia -= d
	if attesa_ia > 0.0:
		return
	var g: int = S.attore()
	var mia = ia[g]
	match S.fase:
		"bando":
			_esegui(mia.scegli_bando(S, g))
			attesa_ia = 0.9
		"nemesi":
			_esegui(mia.scegli_nemesi(S, g))
			attesa_ia = 0.7
		"recluta":
			# il reclutamento deciso insieme alle azioni (può servire a bloccare una minaccia)
			if not piano.is_empty() and piano[0]["t"] == "recluta":
				var c: Dictionary = piano.pop_front()
				if _esegui(c):
					attesa_ia = 0.9
					return
			piano = []
			var r: Dictionary = mia.scegli_reclutamento(S, g)
			if not r.is_empty():
				_esegui(r)
			attesa_ia = 0.9
		"azioni":
			if not piano.is_empty():
				var c: Dictionary = piano.pop_front()
				if c["t"] == "nemesi":
					return   # la Nemesi si sceglie quando tocca davvero
				var ok := _esegui(c)
				if not ok:
					piano = []   # la posizione è cambiata: si ripensa
				attesa_ia = 0.85
				return
			if ricerca == null:
				ricerca = IAC.Ricerca.new(mia, S.copia(), g)
				banner = "%s pensa..." % posti[g]["nome"]
				banner_t = 30.0
				sporco = true
			var fine: bool = ricerca.passo(90)
			if fine:
				piano = ricerca.scelta.duplicate()
				if piano.is_empty() or not piano.any(func(c): return c["t"] == "fine"):
					piano.append({"t": "fine"})
				ricerca = null
				banner_t = 0.01
				attesa_ia = 0.3

## esegue un comando (dell'umano, dell'IA o arrivato dalla rete). Restituisce false se non è legale.
func _esegui(cmd: Dictionary) -> bool:
	if S == null:
		return false
	var g_prima: int = S.attore()
	var umano: bool = posti[g_prima]["tipo"] == "umano"
	if umano and cmd["t"] == "azione" and modo != "online" and tutorial < 0:
		annulla.append(S.a_dizionario())
	var log: Array = RG.esegui(S, cmd)
	if log.is_empty():
		if umano and not annulla.is_empty() and cmd["t"] == "azione":
			annulla.pop_back()
		return false
	for r in log:
		diario.append(r)
	storia_stati.append(S.a_dizionario())
	_suono_comando(cmd)
	sel_pezzo = -1
	prefisso = []
	sel_carta = -1
	recl_k = []
	consiglio = ""
	consiglio_cmd = {}
	ricerca_consiglio = null
	if S.turno != g_prima and S.fase != "nemesi":
		annulla = []
	if S.fase == "fine":
		_fine_partita()
	elif S.attore() != g_prima:
		if posti[S.attore()]["tipo"] == "umano":
			rete.suono("turno")
	if tutorial >= 0:
		_controlla_lezione(cmd)
	else:
		_salva()
	versione += 1
	_aggiorna_mappe()
	_pubblica()
	sporco = true
	return true

func _suono_comando(cmd: Dictionary) -> void:
	match cmd["t"]:
		"azione":
			var u: Dictionary = S.ultimo
			if u.get("a", false):
				var t: int = S.pt[int(u.get("p", 0))]
				rete.suono("spinta" if t == D.BRUTO else "abilita")
			else:
				rete.suono("passo")
		"recluta":
			rete.suono("recluta")
		"nemesi":
			rete.suono("passo")
		"bandisci":
			rete.suono("tocca")

func _fine_partita() -> void:
	fine_vista = true
	var vince: int = S.vincitore
	if vince == 2:
		rete.suono("sconfitta")
	elif posti[vince]["tipo"] == "umano" or modo == "locale" or modo == "tv":
		rete.suono("vittoria")
	else:
		rete.suono("sconfitta")
	if tutorial < 0:
		_salva(true)

func _aggiorna_mappe() -> void:
	var s = S
	if not replay.is_empty():
		s = replay["s"]
	var ev := _evidenziate()
	mappa2d.evid = ev
	mappa3d.evid = ev
	var sp := -1
	if sel_pezzo >= 0 and S != null:
		sp = S.pc[sel_pezzo]
	mappa2d.selezionata = sp
	mappa3d.selezionata = sp
	var per := {}
	if s != null and s.fase != "fine" and replay.is_empty():
		for g in 2:
			if s.pc[g] >= 0 and IAC.pressione(s, g) >= 1.0:
				per[s.pc[g]] = true
	mappa2d.pericolo = per
	mappa3d.pericolo = per
	mappa2d.aggiorna(s)
	mappa3d.aggiorna(s)

# ============================================================================ chi decide su questo schermo
## il giocatore che questo schermo controlla adesso (-1 se nessuno)
func _io() -> int:
	if S == null or S.fase == "fine" or not replay.is_empty():
		return -1
	if ospite:
		return ospite_g if S.attore() == ospite_g else -1
	var g: int = S.attore()
	if posti[g]["tipo"] == "umano":
		return g
	return -1

## il lato da cui si guarda il tabellone (in basso)
func _lato() -> int:
	if ospite:
		return maxi(0, ospite_g)
	if modo == "ia" or modo == "online":
		for g in 2:
			if posti[g]["tipo"] == "umano":
				return g
	return 0

# ============================================================================ clic sul tabellone
func _azioni_sel() -> Array:
	if sel_pezzo < 0 or S == null:
		return []
	var out := []
	for a in RG.azioni_pezzo(S, sel_pezzo):
		var k: Array = a["k"]
		if k.size() < prefisso.size():
			continue
		var ok := true
		for n in prefisso.size():
			if str(k[n]) != str(prefisso[n]):
				ok = false
				break
		if ok:
			out.append(a)
	return out

func _evidenziate() -> Dictionary:
	var ev := {}
	if S == null or not replay.is_empty():
		return ev
	if tutorial >= 0 and GU.LEZIONI[tutorial].get("evidenzia_reclutamento", false):
		for c in RG.RECLUTA[0]:
			ev[c] = C_RECL
		return ev
	var io := _io()
	if io < 0:
		return ev
	match S.fase:
		"azioni":
			if sel_pezzo >= 0:
				var n := prefisso.size()
				for a in _azioni_sel():
					var k: Array = a["k"]
					if k.size() <= n or typeof(k[n]) == TYPE_STRING:
						continue
					var c := int(k[n])
					var col: Color = C_ABIL if a["a"] else C_MUOVI
					if S.occ[c] >= 0 and S.occ[c] != sel_pezzo:
						col = C_BERS
					if not ev.has(c) or ev[c] == C_MUOVI:
						ev[c] = col
		"recluta":
			if sel_carta >= 0:
				for r in RG.reclutamenti(S):
					if int(r["c"]) != sel_carta:
						continue
					var k: Array = r["k"]
					var ok := true
					for n in recl_k.size():
						if int(k[n]) != int(recl_k[n]):
							ok = false
					if ok and k.size() > recl_k.size():
						ev[int(k[recl_k.size()])] = C_RECL
		"nemesi":
			for c in S.nemesi_opz:
				ev[c] = C_NEMESI
	return ev

func _casella(c: int) -> void:
	if S == null or schermo != "tavolo" or zoom_carta != "":
		return
	if tutorial >= 0 and tut_fatto:
		return
	var io := _io()
	if io < 0:
		return
	match S.fase:
		"azioni":
			if sel_pezzo >= 0:
				var ev := _evidenziate()
				if ev.has(c):
					prefisso.append(c)
					_avanza()
					return
				if S.pc[sel_pezzo] == c:
					sel_pezzo = -1
					prefisso = []
					_ridisegna_tavolo()
					return
			var j: int = S.occ[c]
			if j >= 0 and S.po[j] == io:
				_seleziona(j)
			else:
				sel_pezzo = -1
				prefisso = []
				_ridisegna_tavolo()
		"recluta":
			if sel_carta >= 0 and _evidenziate().has(c):
				recl_k.append(c)
				for r in RG.reclutamenti(S):
					if int(r["c"]) == sel_carta and r["k"].size() == recl_k.size():
						var ok := true
						for n in recl_k.size():
							if int(r["k"][n]) != int(recl_k[n]):
								ok = false
						if ok:
							_comando(r)
							return
				_ridisegna_tavolo()
		"nemesi":
			if S.nemesi_opz.has(c):
				_comando({"t": "nemesi", "k": [c]})

func _seleziona(j: int) -> void:
	if tutorial >= 0:
		var l: Dictionary = GU.LEZIONI[tutorial]
		var pt := int(l.get("pezzo", -1))
		if l["obiettivo"] in ["muovi", "abilita"] and pt >= 0 and S.pt[j] != pt:
			banner = "In questa lezione usa: %s." % D.NOME[pt]
			banner_t = 2.5
			sporco = true
			return
	if (S.agito >> j) & 1:
		banner = "%s ha già agito in questo turno." % D.NOME[S.pt[j]]
		banner_t = 2.0
		sporco = true
		return
	if S.pt[j] == D.NEMESI:
		banner = "La Nemesi non agisce nella fase azioni: si muove da sola quando si muove il Leader avversario."
		banner_t = 3.5
		sporco = true
		return
	if RG.azioni_pezzo(S, j).is_empty():
		banner = "%s non ha azioni possibili." % D.NOME[S.pt[j]]
		banner_t = 2.0
		sporco = true
		return
	sel_pezzo = j
	prefisso = []
	rete.suono("tocca")
	_ridisegna_tavolo()

## dopo un clic: se l'azione è completa e unica la esegue, altrimenti mostra le scelte successive
func _avanza() -> void:
	var cand := _azioni_sel()
	var complete := []
	var lunghe := []
	for a in cand:
		if a["k"].size() == prefisso.size():
			complete.append(a)
		else:
			lunghe.append(a)
	if lunghe.is_empty() and complete.size() >= 1:
		var a: Dictionary = complete[0]
		_comando({"t": "azione", "p": a["p"], "k": a["k"]})
		return
	if cand.is_empty():
		prefisso = []
	_ridisegna_tavolo()

## scelte a parole per il passo successivo (Lanciarampino) e "Termina qui"
func _scelte_testo() -> Array:
	var out := []
	var n := prefisso.size()
	var viste := {}
	for a in _azioni_sel():
		var k: Array = a["k"]
		if k.size() > n and typeof(k[n]) == TYPE_STRING and not viste.has(k[n]):
			viste[k[n]] = true
			out.append(k[n])
	return out

func _puo_terminare() -> bool:
	if prefisso.is_empty():
		return false
	for a in _azioni_sel():
		if a["k"].size() == prefisso.size():
			return true
	return false

func _termina_qui() -> void:
	for a in _azioni_sel():
		if a["k"].size() == prefisso.size():
			_comando({"t": "azione", "p": a["p"], "k": a["k"]})
			return

func _scelta_testo(v: String) -> void:
	prefisso.append(v)
	_avanza()

## un comando deciso su questo schermo: in locale si esegue, online si manda a chi ospita
func _comando(cmd: Dictionary) -> void:
	if ospite:
		if inviato:
			return
		inviato = true
		rete.atto(ospite_slot, "c", JSON.stringify(cmd))
		sel_pezzo = -1
		prefisso = []
		sel_carta = -1
		recl_k = []
		sporco = true
		return
	if not _esegui(cmd):
		banner = "Questa mossa non è permessa."
		banner_t = 2.0
		sel_pezzo = -1
		prefisso = []
		sporco = true

func _ridisegna_tavolo() -> void:
	_aggiorna_mappe()
	sporco = true

func _annulla() -> void:
	if annulla.is_empty():
		return
	S = RG.Stato.da_dizionario(annulla.pop_back())
	if not diario.is_empty():
		diario.append("(azione annullata)")
	sel_pezzo = -1
	prefisso = []
	mappa2d.pos_anim = {}
	_aggiorna_mappe()
	sporco = true

func _fine_azioni() -> void:
	if S == null or S.fase != "azioni" or _io() < 0:
		return
	_comando({"t": "fine"})

func _clic_carta_squadra(g: int, tipo: int) -> void:
	# le carte sono i comandi: toccarla sceglie il personaggio (una seconda volta la ingrandisce)
	var io := _io()
	if io == g and S.fase == "azioni":
		var trovati := []
		for i in S.pt.size():
			if S.po[i] == g and S.pc[i] >= 0 and (S.pt[i] == tipo or (tipo == D.EREMITA and S.pt[i] == D.CUCCIOLO)):
				trovati.append(i)
		if trovati.is_empty():
			return
		var j: int = trovati[0]
		if trovati.size() > 1 and (sel_pezzo == trovati[0] or (S.agito >> trovati[0]) & 1):
			j = trovati[1]
		if sel_pezzo == j:
			zoom_carta = D.immagine_carta(tipo, g)
			sporco = true
			return
		_seleziona(j)
		return
	zoom_carta = D.immagine_carta(tipo, g)
	sporco = true

func _clic_carta_mercato(c: int) -> void:
	var io := _io()
	if io < 0:
		zoom_carta = D.immagine_carta(c)
		sporco = true
		return
	match S.fase:
		"bando":
			if sel_carta == c:
				zoom_carta = D.immagine_carta(c)
			else:
				sel_carta = c
				rete.suono("tocca")
			sporco = true
		"recluta":
			if sel_carta == c:
				zoom_carta = D.immagine_carta(c)
			else:
				var ok := false
				for r in RG.reclutamenti(S):
					if int(r["c"]) == c:
						ok = true
				if not ok:
					banner = "Non ci sono abbastanza caselle dorate libere per %s." % D.NOME_CARTA[c]
					banner_t = 2.5
				else:
					sel_carta = c
					recl_k = []
					rete.suono("tocca")
			_ridisegna_tavolo()
		_:
			zoom_carta = D.immagine_carta(c)
			sporco = true

# ============================================================================ partita guidata: consiglio del computer
func _calcola_consiglio() -> void:
	if not guidata or S == null or _io() < 0 or tutorial >= 0:
		return
	if consiglio != "" or not _mappe_ferme():
		return
	var g := _io()
	match S.fase:
		"recluta":
			var r: Dictionary = IAC.new(1, 5).scegli_reclutamento(S, g)
			if not r.is_empty():
				consiglio = "il computer reclutarebbe %s." % D.NOME_CARTA[int(r["c"])]
				consiglio = consiglio.replace("reclutarebbe", "recluterebbe")
				consiglio_cmd = r
		"bando":
			var b: Dictionary = IAC.new(1, 5).scegli_bando(S, g)
			consiglio = "il computer bandirebbe %s." % D.NOME_CARTA[int(b["c"])]
			consiglio_cmd = b
		"azioni":
			if ricerca_consiglio == null:
				ricerca_consiglio = IAC.Ricerca.new(IAC.new(1, 9), S.copia(), g)
			if ricerca_consiglio.passo(60):
				var sc: Array = ricerca_consiglio.scelta
				ricerca_consiglio = null
				if sc.is_empty():
					consiglio = "il computer qui finirebbe le azioni."
				else:
					var c: Dictionary = sc[0]
					if c["t"] == "azione":
						var a: Dictionary = RG.trova_azione(S, c)
						var t: int = S.pt[int(c["p"])]
						consiglio = "il computer comincerebbe con %s (%s)%s." % [D.NOME[t], "abilità" if a.get("a", false) else "movimento", ", poi altre %d azioni" % (sc.size() - 1) if sc.size() > 1 else ""]
						consiglio_cmd = c
				sporco = true
		"nemesi":
			var n: Dictionary = IAC.new(1, 5).scegli_nemesi(S, g)
			consiglio = "il computer metterebbe la Nemesi nella casella più minacciosa."
			consiglio_cmd = n
	if consiglio != "":
		sporco = true

func _segui_consiglio() -> void:
	if consiglio_cmd.is_empty():
		return
	var c := consiglio_cmd
	consiglio_cmd = {}
	_comando(c)

# ============================================================================ salvataggio
func _salva(finita := false) -> void:
	if ospite or S == null or tutorial >= 0:
		return
	var testo := ""
	if not finita:
		var p := []
		for x in posti:
			p.append({"tipo": x["tipo"], "nome": x["nome"]})
		testo = JSON.stringify({"stato": S.a_dizionario(), "posti": p, "modo": modo, "livello": livello, "guidata": guidata,
			"diario": diario.slice(maxi(0, diario.size() - 40)), "codice": rete.codice})
	salvato = testo
	if rete.web:
		rete.salva("leaders_salvato", testo)
		rete.salva_remoto(testo)
	else:
		_scrivi_file("user://salvato.json", testo)

func _riprendi() -> void:
	var d = JSON.parse_string(salvato)
	if not (d is Dictionary) or not d.has("stato"):
		return
	S = RG.Stato.da_dizionario(d["stato"])
	modo = str(d.get("modo", "ia"))
	livello = int(d.get("livello", 1))
	guidata = bool(d.get("guidata", false))
	posti = []
	for x in d.get("posti", []):
		var t := str(x.get("tipo", "umano"))
		if t == "online" or t == "telefono":
			t = "ia"   # chi era collegato rientra solo in una nuova stanza: intanto gioca il computer
		posti.append({"tipo": t, "nome": str(x.get("nome", "")), "slot": -1})
	if modo == "online" or modo == "tv":
		modo = "ia" if posti.any(func(p): return p["tipo"] == "umano") else "locale"
	diario = []
	for r in d.get("diario", []):
		diario.append(str(r))
	diario.append("(partita ripresa)")
	_prepara_tavolo()

# ============================================================================ avvio delle partite
func _nuova_partita() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var primo := chi_inizia if chi_inizia < 2 else rng.randi_range(0, 1)
	var mio := colore if colore < 2 else rng.randi_range(0, 1)
	S = RG.nuova(esperto, primo, rng.randi())
	posti = [{}, {}]
	match modo:
		"ia":
			posti[mio] = {"tipo": "umano", "nome": "Tu", "slot": -1}
			posti[1 - mio] = {"tipo": "ia", "nome": "Computer", "slot": -1}
		"locale":
			posti[0] = {"tipo": "umano", "nome": "Bianco", "slot": -1}
			posti[1] = {"tipo": "umano", "nome": "Nero", "slot": -1}
		"online":
			posti[mio] = {"tipo": "umano", "nome": "Tu", "slot": -1}
			var s: Array = stanza_posti.keys()
			if s.is_empty():
				posti[1 - mio] = {"tipo": "ia", "nome": "Computer", "slot": -1}
			else:
				posti[1 - mio] = {"tipo": "online", "nome": str(stanza_posti[s[0]]["nome"]), "slot": int(s[0])}
		"tv":
			for g in 2:
				if stanza_posti.has(g):
					posti[g] = {"tipo": "telefono", "nome": str(stanza_posti[g]["nome"]), "slot": g}
				else:
					posti[g] = {"tipo": "ia", "nome": "Computer", "slot": -1}
	diario = ["Comincia il %s." % D.COLORE_GIOCATORE[primo]]
	if esperto:
		diario.append("Modalità Esperto: tutte le carte sono disponibili. Prima si bandiscono due personaggi.")
	_prepara_tavolo()

func _prepara_tavolo() -> void:
	ia = [IAC.new(livello, 101), IAC.new(livello, 202)]
	ricerca = null
	piano = []
	annulla = []
	storia_stati = [S.a_dizionario()]
	sel_pezzo = -1
	prefisso = []
	sel_carta = -1
	fine_vista = false
	replay = {}
	tutorial = -1
	zoom_carta = ""
	mappa2d.pos_anim = {}
	for n in mappa3d.nodi.values():
		n.queue_free()
	mappa3d.nodi = {}
	var lato := _lato()
	mappa2d.capovolta = lato == 1
	mappa3d.capovolta = lato == 1
	mappa2d.azzera_vista()
	mappa3d.azzera_vista()
	schermo = "tavolo"
	attesa_ia = 1.0
	_azzera_dopo.call_deferred()
	_aggiorna_mappe()
	_pubblica()
	sporco = true

func _azzera_dopo() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	mappa3d.azzera_vista()
	mappa2d.azzera_vista()

func _cambia_vista() -> void:
	vista3d = not vista3d
	rete.salva("leaders_vista", "3d" if vista3d else "2d")
	_aggiorna_mappe()
	sporco = true

# ============================================================================ tutorial
func _inizia_tutorial(n := 0) -> void:
	tutorial = n
	tut_fatto = false
	S = GU.stato_lezione(n)
	posti = [{"tipo": "umano", "nome": "Tu", "slot": -1}, {"tipo": "ia", "nome": "Nero", "slot": -1}]
	modo = "ia"
	diario = []
	annulla = []
	sel_pezzo = -1
	prefisso = []
	sel_carta = -1
	zoom_carta = ""
	fine_vista = false
	replay = {}
	mappa2d.pos_anim = {}
	for nn in mappa3d.nodi.values():
		nn.queue_free()
	mappa3d.nodi = {}
	mappa2d.capovolta = false
	mappa3d.capovolta = false
	mappa2d.azzera_vista()
	mappa3d.azzera_vista()
	schermo = "tavolo"
	_azzera_dopo.call_deferred()
	_aggiorna_mappe()
	sporco = true

func _controlla_lezione(cmd: Dictionary) -> void:
	var l: Dictionary = GU.LEZIONI[tutorial]
	var ok := false
	match l["obiettivo"]:
		"muovi":
			ok = cmd["t"] == "azione" and S.pt[int(cmd["p"])] == int(l["pezzo"])
		"abilita":
			ok = cmd["t"] == "azione" and S.ultimo.get("a", false) and (int(l["pezzo"]) < 0 or S.pt[int(cmd["p"])] == int(l["pezzo"]))
		"recluta":
			ok = cmd["t"] == "recluta"
		"vittoria":
			ok = S.vincitore == 0
	if ok:
		tut_fatto = true
		rete.suono("vittoria" if l["obiettivo"] == "vittoria" else "abilita")
	elif S.fase != "fine" and S.turno != 0:
		# la lezione non prevede il turno del Nero: si ricomincia
		S = GU.stato_lezione(tutorial)
		banner = "Riprova: segui le indicazioni della lezione."
		banner_t = 3.0
	if S.fase == "fine" and not ok:
		S = GU.stato_lezione(tutorial)
	fine_vista = false

# ============================================================================ replay finale continuo
func _avvia_replay() -> void:
	if storia_stati.size() < 2:
		return
	replay = {"i": 0, "t": 0.0, "s": RG.Stato.da_dizionario(storia_stati[0])}
	mappa2d.pos_anim = {}
	for n in mappa3d.nodi.values():
		n.queue_free()
	mappa3d.nodi = {}
	fine_vista = false
	_aggiorna_mappe()
	sporco = true

func _passo_replay(d: float) -> void:
	replay["t"] += d
	# movimento continuo: si passa allo stato successivo appena le pedine sono quasi arrivate
	if replay["t"] < 0.55:
		return
	replay["t"] = 0.0
	replay["i"] += 1
	if replay["i"] >= storia_stati.size():
		replay = {}
		fine_vista = S != null and S.fase == "fine"
		_aggiorna_mappe()
		sporco = true
		return
	replay["s"] = RG.Stato.da_dizionario(storia_stati[replay["i"]])
	_aggiorna_mappe()
	sporco = true

# ============================================================================ mattoncini dell'interfaccia
func W() -> float:
	return get_viewport_rect().size.x

func H() -> float:
	return get_viewport_rect().size.y

func _stile(bg: Color, bordo := Color(0, 0, 0, 0), spessore := 0, raggio := 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = bordo
	s.set_border_width_all(spessore)
	s.set_corner_radius_all(raggio)
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	return s

func _pan(p: Control, x: float, y: float, w: float, h: float, bg := PANNELLO, bordo := Color(0, 0, 0, 0), sp := 0, rag := 6) -> Panel:
	var n := Panel.new()
	n.position = Vector2(x, y)
	n.size = Vector2(w, h)
	n.add_theme_stylebox_override("panel", _stile(bg, bordo, sp, rag))
	n.mouse_filter = Control.MOUSE_FILTER_STOP
	p.add_child(n)
	return n

func _et(p: Control, t: String, fs: int, col: Color, x: float, y: float, w: float, f: Font = null, centro := false, a_capo := true, h := 0.0) -> Label:
	var l := Label.new()
	l.text = t
	l.custom_minimum_size = Vector2(w, 0)
	l.add_theme_font_override("font", f if f else font_b)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 4 if fs >= 20 else 2)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if a_capo else TextServer.AUTOWRAP_OFF
	if not a_capo:
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.clip_text = true
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if centro else HORIZONTAL_ALIGNMENT_LEFT
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.position = Vector2(x, y)
	l.size = Vector2(w, h)
	p.add_child(l)
	return l

func _rtl(p: Control, bb: String, fs: int, x: float, y: float, w: float, h: float, col := AVORIO) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.text = bb
	r.position = Vector2(x, y)
	r.size = Vector2(w, h)
	r.custom_minimum_size = Vector2(w, 0)
	r.scroll_active = false
	r.fit_content = false
	r.clip_contents = true
	r.add_theme_font_override("normal_font", font_b)
	r.add_theme_font_override("bold_font", font_m)
	r.add_theme_font_size_override("normal_font_size", fs)
	r.add_theme_font_size_override("bold_font_size", fs)
	r.add_theme_color_override("default_color", col)
	r.add_theme_constant_override("line_separation", 2)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(r)
	r.position = Vector2(x, y)
	r.size = Vector2(w, h)
	return r

func _pulito(bb: String) -> String:
	var re := RegEx.new()
	re.compile("\\[[^\\]]*\\]")
	return re.sub(bb, "", true)

## il testo più grande possibile che entra nel riquadro (stima: niente barre di scorrimento)
func _rtl_adatta(p: Control, bb: String, fs_max: int, x: float, y: float, w: float, h: float, col := AVORIO) -> RichTextLabel:
	var testo := _pulito(bb)
	var fs := fs_max
	var f: Font = font_b
	while fs > 11:
		var alt := 0.0
		for par_ in testo.split("\n"):
			if par_.strip_edges() == "":
				alt += fs * 0.7
				continue
			var lw := f.get_string_size(par_, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			alt += ceil(lw / maxf(1.0, w - 16.0) + 0.05) * (fs * 1.2 + 2.0)
		if alt <= h - 4:
			break
		fs -= 1
	return _rtl(p, bb, fs, x, y, w, h, col)

func _btn(p: Control, t: String, fs: int, x: float, y: float, w: float, h: float, cb: Callable, attivo := true, col := PANNELLO2, f: Font = null) -> Button:
	var b := Button.new()
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.clip_text = true
	b.text = t
	b.custom_minimum_size = Vector2(w, h)
	b.position = Vector2(x, y)
	b.size = Vector2(w, h)
	b.add_theme_font_override("font", f if f else font_m)
	b.add_theme_font_size_override("font_size", fs)
	b.add_theme_color_override("font_color", AVORIO)
	b.add_theme_color_override("font_hover_color", ORO2)
	b.add_theme_color_override("font_pressed_color", ORO2)
	b.add_theme_color_override("font_disabled_color", Color(0.5, 0.48, 0.45))
	b.add_theme_stylebox_override("normal", _stile(col, ORO.darkened(0.25), 2, 6))
	b.add_theme_stylebox_override("hover", _stile(col.lightened(0.1), ORO2, 2, 6))
	b.add_theme_stylebox_override("pressed", _stile(col.darkened(0.2), ORO2, 3, 6))
	b.add_theme_stylebox_override("disabled", _stile(Color(0.12, 0.11, 0.1), Color(0.3, 0.28, 0.25), 1, 6))
	b.add_theme_stylebox_override("focus", _stile(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 6))
	b.disabled = not attivo
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func():
		rete.suono("tocca")
		cb.call())
	p.add_child(b)
	return b

func _tocco(e: InputEvent) -> bool:
	if e is InputEventScreenTouch:
		return not e.pressed
	return e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed and e.device != InputEvent.DEVICE_ID_EMULATION

func _img(p: Control, percorso: String, x: float, y: float, w: float, h: float, cb := Callable(), modo_ := TextureRect.STRETCH_KEEP_ASPECT_CENTERED) -> TextureRect:
	var r := TextureRect.new()
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = modo_
	r.texture = load(percorso) if ResourceLoader.exists(percorso) else null
	r.position = Vector2(x, y)
	r.size = Vector2(w, h)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if cb.is_valid():
		r.mouse_filter = Control.MOUSE_FILTER_STOP
		r.gui_input.connect(func(e):
			if _tocco(e):
				cb.call())
	p.add_child(r)
	return r

func _titolo(p: Control, t: String, fs: int, x: float, y: float, w: float) -> Label:
	var l := _et(p, t, fs, ORO2, x, y, w, font_t, true)
	l.add_theme_constant_override("outline_size", 10)
	return l

## dimensione di una carta (600x1100) che entra in w x h
func _carta_dim(w: float, h: float) -> Vector2:
	var r := 1100.0 / 600.0
	var cw := w
	var ch := cw * r
	if ch > h:
		ch = h
		cw = ch / r
	return Vector2(cw, ch)

func _carta(p: Control, percorso: String, x: float, y: float, w: float, h: float, cb: Callable, evid := false, spenta := false, bordo := Color(0, 0, 0, 0)) -> void:
	var dm := _carta_dim(w, h)
	var cx := x + (w - dm.x) / 2
	var cy := y + (h - dm.y) / 2
	if evid:
		_pan(p, cx - 5, cy - 5, dm.x + 10, dm.y + 10, Color(0, 0, 0, 0), ORO2, 4, 8).mouse_filter = Control.MOUSE_FILTER_IGNORE
	elif bordo.a > 0:
		_pan(p, cx - 3, cy - 3, dm.x + 6, dm.y + 6, Color(0, 0, 0, 0), bordo, 3, 7).mouse_filter = Control.MOUSE_FILTER_IGNORE
	var r := _img(p, percorso, cx, cy, dm.x, dm.y, cb)
	if spenta:
		r.modulate = Color(0.45, 0.43, 0.42)

# ============================================================================ schermi
func ridisegna() -> void:
	for c in radice.get_children():
		c.queue_free()
	var w := W()
	var h := H()
	radice.size = Vector2(w, h)
	strato_mappa.visible = schermo == "tavolo"
	mappa2d.visible = vista3d == false
	mappa3d.visible = vista3d
	match schermo:
		"menu":
			_menu(w, h)
		"nuova":
			_nuova(w, h)
		"regole":
			_regole(w, h)
		"entra":
			_entra(w, h)
		"tavolo":
			_tavolo(w, h)
	if zoom_carta != "":
		_zoom(w, h)

func _sfondo(w: float, h: float, scuro := 0.35) -> void:
	_pan(radice, 0, 0, w, h, NOTTE, Color(0, 0, 0, 0), 0, 0).mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sf := _img(radice, "res://assets/img/pietra.webp", 0, 0, w, h, Callable(), TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	sf.modulate = Color(scuro, scuro, scuro)

func _menu(w: float, h: float) -> void:
	_sfondo(w, h, 0.32)
	var oriz := w > h * 1.1
	var aw := minf(w * 0.46, h * 0.47) if oriz else w
	var ah := h if oriz else h * 0.38
	var art := _img(radice, "res://assets/img/copertina_alta.webp" if oriz else "res://assets/img/copertina.webp", 0, 0, aw, ah, Callable(), TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	art.modulate = Color(0.95, 0.95, 0.95)
	var x := aw + w * 0.04 if oriz else w * 0.08
	var bw := (w - aw) * 0.84 if oriz else w * 0.84
	var y := h * 0.08 if oriz else ah + 14
	var fs_t := int(clampf(bw / 6.0, 48, 110))
	_titolo(radice, "LEADERS", fs_t, x, y, bw)
	y += fs_t * 1.15
	_et(radice, "Recluta quattro alleati dai poteri unici e cattura il Leader avversario.", 22, AVORIO, x, y, bw, font_b, true)
	y += 56
	var voci := [
		["Gioca contro il computer", func(): _vai_nuova("ia")],
		["Due giocatori su questo schermo", func(): _vai_nuova("locale")],
		["Online: invita un amico", func(): _vai_nuova("online")],
		["TV e telefoni (QR code)", func(): _vai_nuova("tv")],
		["Entra in una partita online", func():
			schermo = "entra"
			sporco = true],
		["Tutorial passo passo", func(): _inizia_tutorial(0)],
		["Regolamento", func():
			pagina_regole = 0
			schermo = "regole"
			sporco = true],
	]
	if salvato != "":
		voci.insert(0, ["Riprendi la partita", _riprendi])
	var bh := clampf((h - y - 30) / voci.size() - 10, 44, 62)
	for v in voci:
		_btn(radice, v[0], int(bh * 0.42), x + bw * 0.1, y, bw * 0.8, bh, v[1], true, ROSSO if v[0] == "Riprendi la partita" else PANNELLO2)
		y += bh + 10
	_et(radice, "Gioco di Hugo Frénoy, illustrazioni di Naïade, Studio H. Versione digitale per la ludoteca.", 15, GRIGIO, 0, h - 26, w - 12, font_b, false, false).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

func _vai_nuova(m: String) -> void:
	modo = m
	schermo = "nuova"
	if m == "online" or m == "tv":
		stanza_posti = {}
		rete.avvia("")
	sporco = true

## riga di opzioni a scelta (pulsanti affiancati)
func _opzioni(etichetta: String, voci: Array, valore: int, x: float, y: float, w: float, cb: Callable) -> float:
	_et(radice, etichetta, 22, ORO2, x, y, w, font_m)
	y += 32
	var n := voci.size()
	var bw := (w - (n - 1) * 10) / n
	for i in n:
		var ii := i
		_btn(radice, voci[i], 20, x + i * (bw + 10), y, bw, 50, func(): cb.call(ii), true, ROSSO if i == valore else PANNELLO2)
	return y + 64

func _nuova(w: float, h: float) -> void:
	_sfondo(w, h, 0.3)
	var cw := minf(820.0, w * 0.92)
	var x := (w - cw) / 2
	var y := h * 0.04
	var tit := {"ia": "Contro il computer", "locale": "Due giocatori su questo schermo", "online": "Partita online", "tv": "TV e telefoni"}
	_titolo(radice, tit.get(modo, "Nuova partita"), 46, 0, y, w)
	y += 70
	y = _opzioni("Modalità", ["Base (mazzo e 3 carte)", "Esperto (tutte le carte)"], 1 if esperto else 0, x, y, cw, func(i):
		esperto = i == 1
		sporco = true)
	if modo == "ia" or modo == "online":
		y = _opzioni("Il tuo colore", ["Bianco (in basso)", "Nero", "A caso"], colore, x, y, cw, func(i):
			colore = i
			sporco = true)
	y = _opzioni("Chi comincia", ["Bianco", "Nero", "A caso (come da regole)"], chi_inizia, x, y, cw, func(i):
		chi_inizia = i
		sporco = true)
	if modo != "locale":
		y = _opzioni("Forza del computer" if modo == "ia" else "Forza del computer (per i posti vuoti)", ["Facile", "Normale", "Esperto"], livello, x, y, cw, func(i):
			livello = i
			sporco = true)
	if modo == "ia" or modo == "locale":
		y = _opzioni("Partita guidata (spiegazioni e consigli a ogni decisione)", ["No", "Sì"], 1 if guidata else 0, x, y, cw, func(i):
			guidata = i == 1
			sporco = true)
	if modo == "online" or modo == "tv":
		_stanza(x, y, cw, h)
		return
	_btn(radice, "Indietro", 22, x, h - 84, 200, 60, func():
		schermo = "menu"
		sporco = true)
	_btn(radice, "INIZIA", 28, x + cw - 300, h - 84, 300, 60, _nuova_partita, true, ROSSO, font_t)

## sala d'attesa della stanza online o della TV con i telefoni
func _stanza(x: float, y: float, cw: float, h: float) -> void:
	if rete.codice == "":
		_et(radice, "Apro la stanza..." if rete.web else "La partita online funziona nella versione web.", 24, AVORIO, x, y, cw, font_m, true)
	elif modo == "online":
		_et(radice, "Codice della stanza: %s" % rete.codice, 30, ORO2, x, y, cw, font_t, true)
		y += 46
		_et(radice, "Manda questo link al tuo avversario: aprirà il gioco e giocherà dal suo schermo.", 19, AVORIO, x, y, cw, font_b, true)
		y += 30
		_et(radice, rete.url_casa, 17, C_MUOVI, x, y, cw, font_b, true)
		y += 30
		_btn(radice, "Copia il link", 20, x + cw / 2 - 140, y, 280, 46, func(): rete.copia(rete.url_casa))
		y += 58
		var chi := "nessuno per ora (se inizi senza, gioca il computer)"
		if not stanza_posti.is_empty():
			chi = str(stanza_posti.values()[0]["nome"])
		_et(radice, "Avversario collegato: " + chi, 22, AVORIO, x, y, cw, font_m, true)
	else:
		_et(radice, "Stanza %s: ogni giocatore inquadra il suo QR code con il telefono." % rete.codice, 22, ORO2, x, y, cw, font_m, true)
		y += 40
		var qs := minf(210.0, (h - y - 170))
		for g in 2:
			var qx := x + cw * (0.25 + 0.5 * g) - qs / 2
			_qr(rete.url_tel + "&p=%d" % g, qx, y, qs)
			var chi := "in attesa..."
			if stanza_posti.has(g):
				chi = str(stanza_posti[g]["nome"])
			_et(radice, "%s: %s" % [D.COLORE_GIOCATORE[g], chi], 20, AVORIO if stanza_posti.has(g) else GRIGIO, qx - 60, y + qs + 6, qs + 120, font_m, true)
		_et(radice, "Senza telefono, quel colore lo gioca il computer.", 16, GRIGIO, x, y + qs + 38, cw, font_b, true)
	_btn(radice, "Indietro", 22, x, h - 84, 200, 60, func():
		schermo = "menu"
		sporco = true)
	_btn(radice, "INIZIA", 28, x + cw - 300, h - 84, 300, 60, _nuova_partita, rete.codice != "" or not rete.web, ROSSO, font_t)
	_pubblica_sala()

func _qr(testo: String, x: float, y: float, lato: float) -> void:
	var bits := rete.qr(testo)
	_pan(radice, x - 8, y - 8, lato + 16, lato + 16, Color(1, 1, 1), Color(0, 0, 0, 0), 0, 4)
	if bits == "":
		return
	var n := int(round(sqrt(bits.length())))
	var img := Image.create(n, n, false, Image.FORMAT_L8)
	for yy in n:
		for xx in n:
			img.set_pixel(xx, yy, Color.BLACK if bits[yy * n + xx] == "1" else Color.WHITE)
	var tr := TextureRect.new()
	tr.texture = ImageTexture.create_from_image(img)
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.position = Vector2(x, y)
	tr.size = Vector2(lato, lato)
	radice.add_child(tr)

# ============================================================================ il tavolo
func _tavolo(w: float, h: float) -> void:
	if S == null:
		schermo = "menu"
		sporco = true
		return
	var s = S if replay.is_empty() else replay["s"]
	var oriz := w >= h * 1.05
	var top := 58.0
	var bot := 104.0 if tutorial < 0 else 0.0
	var area := Rect2()
	var lato := _lato()
	if tutorial >= 0:
		# tutorial: tabellone a sinistra (o sopra), lezione a destra (o sotto)
		if oriz:
			var tw := w * 0.38
			area = Rect2(0, top, w - tw, h - top)
			_lezione(w - tw, top, tw, h - top)
		else:
			area = Rect2(0, top, w, h * 0.55)
			_lezione(0, top + h * 0.55, w, h - top - h * 0.55)
	elif oriz:
		var cw := clampf(w * 0.215, 240.0, 380.0)
		area = Rect2(cw, top, w - cw * 2, h - top - bot)
		_squadra(lato, 0, top, cw, h - top - bot, s)
		_squadra(1 - lato, w - cw, top, cw, h - top - bot, s)
	else:
		var bh := h * 0.5
		area = Rect2(0, top, w, bh)
		var ph := h - top - bh - bot
		_squadra(lato, 0, top + bh, w / 2, ph, s)
		_squadra(1 - lato, w / 2, top + bh, w / 2, ph, s)
	strato_mappa.position = area.position
	strato_mappa.size = area.size
	mappa2d.position = Vector2.ZERO
	mappa2d.size = area.size
	mappa3d.position = Vector2.ZERO
	mappa3d.size = area.size
	_barra(w, top, s)
	if tutorial < 0:
		_barra_bassa(0, h - bot, w, bot, s)
	# riquadri che compaiono quando servono
	if replay.is_empty() and (s.fase == "recluta" or s.fase == "bando" or mostra_mercato) and s.fase != "fine":
		_mercato(area, s)
	if mostra_diario:
		_diario_grande(area)
	if banner != "":
		var bw := minf(area.size.x * 0.9, 760.0)
		var p := _pan(radice, area.position.x + (area.size.x - bw) / 2, area.position.y + 14, bw, 56, Color(0.05, 0.045, 0.04, 0.92), ORO, 2, 8)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_et(p, banner, 21, AVORIO, 10, 12, bw - 20, font_m, true, false, 32)
	if not replay.is_empty():
		_btn(radice, "Interrompi il replay", 20, area.position.x + area.size.x - 250, area.position.y + area.size.y - 64, 236, 52, func():
			replay = {}
			fine_vista = true
			_aggiorna_mappe()
			sporco = true)
	if fine_vista and S.fase == "fine" and tutorial < 0:
		_finestra_fine(area)

func _barra(w: float, top: float, s) -> void:
	_pan(radice, 0, 0, w, top, PANNELLO, ORO.darkened(0.45), 1, 0)
	var x := 12.0
	_et(radice, "LEADERS", 30, ORO2, x, 8, 170, font_t, false, false, 40)
	x += 160
	var stato_t := ""
	if tutorial >= 0:
		stato_t = "Tutorial: lezione %d di %d" % [tutorial + 1, GU.LEZIONI.size()]
	elif not replay.is_empty():
		stato_t = "Replay della partita"
	elif s.fase == "fine":
		stato_t = s.motivo
	else:
		var g: int = s.attore()
		var nome: String = posti[g]["nome"]
		var fasi := {"bando": "bando", "azioni": "azioni", "recluta": "reclutamento", "nemesi": "Nemesi"}
		stato_t = "Turno %d. %s (%s): fase %s" % [s.n_turno, D.COLORE_GIOCATORE[g], nome, fasi.get(s.fase, s.fase)]
		if s.esperto:
			stato_t += ". Modalità Esperto"
	var bott := []
	if tutorial < 0 and replay.is_empty():
		if not annulla.is_empty() and _io() >= 0:
			bott.append(["Annulla", _annulla])
		bott.append(["Disponibili" if not mostra_mercato else "Chiudi carte", func():
			mostra_mercato = not mostra_mercato
			sporco = true])
		bott.append(["Diario", func():
			mostra_diario = not mostra_diario
			sporco = true])
	bott.append(["Vista 2D" if vista3d else "Vista 3D", _cambia_vista])
	bott.append(["Centra", func():
		mappa2d.azzera_vista()
		mappa3d.azzera_vista()])
	bott.append(["Regole", func():
		schermo = "regole"
		sporco = true])
	bott.append(["Menu", func():
		replay = {}
		tutorial = -1
		schermo = "menu"
		sporco = true])
	var bw := clampf(w * 0.075, 88.0, 128.0)
	var bx := w - 10 - bott.size() * (bw + 8)
	_et(radice, stato_t, 21, AVORIO, x, 15, maxf(100.0, bx - x - 10), font_m, false, false, 30)
	for b in bott:
		_btn(radice, b[0], 18, bx, 8, bw, top - 16, b[1])
		bx += bw + 8

## colonna di un giocatore: nome, chi è di turno, le sue carte (sono i comandi)
func _squadra(g: int, x: float, y: float, w: float, h: float, s) -> void:
	var mio_turno: bool = s.fase != "fine" and s.attore() == g and replay.is_empty()
	var bordo := ORO2 if mio_turno else ORO.darkened(0.5)
	var p := _pan(radice, x + 6, y + 6, w - 12, h - 12, PANNELLO, bordo, 3 if mio_turno else 1, 8)
	var hw := w - 12
	var col_g := Color(0.96, 0.93, 0.85) if g == 0 else Color(0.2, 0.18, 0.22)
	_pan(p, 10, 10, 30, 30, col_g, ORO, 2, 15).mouse_filter = Control.MOUSE_FILTER_IGNORE
	var nome_g := str(posti[g]["nome"])
	var etich: String = D.COLORE_GIOCATORE[g] if nome_g == D.COLORE_GIOCATORE[g] else D.COLORE_GIOCATORE[g] + ": " + nome_g
	_et(p, etich, 22, ORO2 if mio_turno else AVORIO, 48, 10, hw - 56, font_t, false, false, 32)
	var cy := 50.0
	if mio_turno:
		var fasi := {"bando": "bandisce un personaggio", "azioni": "fase azioni", "recluta": "recluta", "nemesi": "muove la Nemesi"}
		_et(p, "Di turno: " + fasi.get(s.fase, ""), 18, C_MUOVI, 12, cy - 4, hw - 24, font_m, false, false, 24)
	cy += 22
	# carte: Leader + quattro alleati (posti vuoti scuri)
	var carte: Array = s.carte[g]
	var gap := 8.0
	# disposizione con le carte più grandi possibili: 2, 3 o 5 colonne
	var col := 2
	var dm := Vector2.ZERO
	for c in [2, 3, 5]:
		var r := int(ceil(5.0 / c))
		var d := _carta_dim((hw - 24 - gap * (c - 1)) / c, (h - 12 - cy - 10 - gap * (r - 1)) / r)
		if d.x > dm.x:
			dm = d
			col = c
	var ox := 12 + (hw - 24 - (dm.x * col + gap * (col - 1))) / 2
	for n in 5:
		var cxp := ox + (n % col) * (dm.x + gap)
		var cyp: float = cy + floor(n / col) * (dm.y + gap)
		if n < carte.size():
			var tipo_c: int = carte[n]
			var evid := false
			var spenta := false
			for i in s.pt.size():
				if s.po[i] == g and s.pc[i] >= 0 and (s.pt[i] == tipo_c or (tipo_c == D.EREMITA and s.pt[i] == D.CUCCIOLO)):
					if i == sel_pezzo:
						evid = true
			if s.fase == "azioni" and s.turno == g:
				spenta = true
				for i in s.pt.size():
					if s.po[i] == g and s.pc[i] >= 0 and (s.pt[i] == tipo_c or (tipo_c == D.EREMITA and s.pt[i] == D.CUCCIOLO)) and not ((s.agito >> i) & 1) and s.pt[i] != D.NEMESI:
						spenta = false
				if tipo_c == D.NEMESI:
					spenta = false
			var gg := g
			var tc := tipo_c
			_carta(p, D.immagine_carta(tipo_c, g), cxp, cyp, dm.x, dm.y, func(): _clic_carta_squadra(gg, tc), evid, spenta)
		else:
			_pan(p, cxp, cyp, dm.x, dm.y, Color(0.06, 0.055, 0.05), ORO.darkened(0.6), 1, 8).mouse_filter = Control.MOUSE_FILTER_IGNORE

## le carte disponibili (o da bandire): riquadro sopra il tabellone
func _mercato(area: Rect2, s) -> void:
	var carte: Array = s.mercato
	if carte.is_empty():
		return
	var n := carte.size()
	var colonne := n if n <= 4 else int(ceil(n / 2.0))
	var righe := 1 if n <= 4 else 2
	var mw := area.size.x * (0.92 if n > 4 else minf(0.92, 0.24 * n + 0.1))
	var mh := area.size.y * (0.62 if n > 4 else 0.5)
	var x := area.position.x + (area.size.x - mw) / 2
	var y := area.position.y + 10
	var p := _pan(radice, x, y, mw, mh, Color(0.05, 0.045, 0.04, 0.94), ORO, 2, 10)
	var tit := "Personaggi disponibili"
	if s.fase == "bando":
		tit = "Bando: tocca il personaggio da togliere dal gioco, poi conferma in basso (toccalo ancora per ingrandirlo)"
	elif s.fase == "recluta" and _io() >= 0:
		tit = "Tocca la carta da reclutare" + (" (seconda recluta)" if s.reclute >= 2 and s.carte[s.turno].size() >= 2 else "")
		if sel_carta >= 0:
			tit = "%s: ora tocca una casella dorata del tuo lato" % D.NOME_CARTA[sel_carta]
			if sel_carta == D.EREMITA:
				tit = "Eremita e Cucciolo: tocca due caselle dorate (prima l'Eremita)" if recl_k.is_empty() else "Ora la casella del Cucciolo"
	elif s.fase == "recluta":
		tit = "%s sta scegliendo chi reclutare" % D.COLORE_GIOCATORE[s.turno]
	_et(p, tit, 21, ORO2, 10, 6, mw - 20, font_m, true, false, 28)
	var top := 38.0
	var gap := 8.0
	var cw := (mw - 20 - gap * (colonne - 1)) / colonne
	var ch := (mh - top - 10 - gap * (righe - 1)) / righe
	for i in n:
		var c: int = carte[i]
		var cx := 10 + (i % colonne) * (cw + gap)
		var cy: float = top + floor(i / colonne) * (ch + gap)
		var cc := c
		_carta(p, D.immagine_carta(c), cx, cy, cw, ch, func(): _clic_carta_mercato(cc), sel_carta == c)
	if s.fase == "recluta" and sel_carta >= 0:
		# il riquadro non deve coprire le caselle dorate del proprio lato: si rimpicciolisce
		p.size.y = minf(p.size.y, area.size.y * 0.42)
		p.position.y = area.position.y + 6

func _barra_bassa(x: float, y: float, w: float, h: float, s) -> void:
	var p := _pan(radice, x, y, w, h, PANNELLO, ORO.darkened(0.45), 1, 0)
	# pulsanti delle azioni a destra
	var bott := []
	var io := _io()
	if io >= 0 and s.fase == "azioni" and replay.is_empty():
		for opz in _scelte_testo():
			var nome: String = "Vai fino a lui" if opz == "vai" else ("Trascinalo a te" if opz == "trascina" else opz)
			var o := str(opz)
			bott.append([nome, func(): _scelta_testo(o), ROSSO])
		if _puo_terminare():
			bott.append(["Termina qui", _termina_qui, ROSSO])
		if sel_pezzo >= 0:
			bott.append(["Annulla scelta", func():
				sel_pezzo = -1
				prefisso = []
				_ridisegna_tavolo(), PANNELLO2])
		bott.append(["Fine azioni", _fine_azioni, VERDE])
	if io >= 0 and s.fase == "bando" and sel_carta >= 0:
		var cb := sel_carta
		bott.append(["Bandisci: " + D.NOME_CARTA[cb], func(): _comando({"t": "bandisci", "c": cb}), ROSSO])
	if io >= 0 and s.fase == "recluta" and sel_carta >= 0:
		bott.append(["Cambia carta", func():
			sel_carta = -1
			recl_k = []
			_ridisegna_tavolo(), PANNELLO2])
	if guidata and consiglio_cmd.size() > 0 and io >= 0:
		bott.append(["Fai come il computer", _segui_consiglio, PANNELLO2])
	var bw := clampf(w * 0.12, 130.0, 190.0)
	if not bott.is_empty():
		bw = minf(bw, w * 0.68 / bott.size() - 8)
	var bx := w - 10 - bott.size() * (bw + 8)
	var tw := bx - 20
	for b in bott:
		_btn(p, b[0], 19, bx, 12, bw, h - 24, b[1], true, b[2])
		bx += bw + 8
	# testo: istruzioni (chi sta decidendo, cosa fare) e ultime righe del diario
	var istr := ""
	if not replay.is_empty():
		istr = "Replay continuo della partita."
	elif s.fase == "fine":
		istr = s.motivo
	elif io >= 0:
		if sel_pezzo >= 0:
			var t: int = s.pt[sel_pezzo]
			istr = "[b]%s[/b]: %s" % [D.NOME[t], GU.spiega_pezzo(t, RG.imprigionato(s, sel_pezzo))]
		else:
			istr = GU.spiega_fase(s, io, true)
		if guidata and consiglio != "":
			istr += "\n[color=#ffd98a]Consiglio: " + consiglio + "[/color]"
	else:
		var g: int = s.attore()
		match posti[g]["tipo"]:
			"ia":
				istr = "Il computer (%s) sta giocando..." % D.COLORE_GIOCATORE[g]
			"online":
				istr = "Aspetta: tocca a %s (online)." % posti[g]["nome"]
			"telefono":
				istr = "Tocca al %s: decide dal telefono (%s)." % [D.COLORE_GIOCATORE[g], posti[g]["nome"]]
			_:
				istr = "Tocca al %s." % D.COLORE_GIOCATORE[g]
		if ospite and inviato:
			istr = "Mossa inviata..."
	var ultime := diario.slice(maxi(0, diario.size() - 2))
	var testo := istr
	if not ultime.is_empty():
		testo += "\n[color=#a8a296]" + "  ".join(ultime) + "[/color]"
	_rtl_adatta(p, testo, 20, 12, 6, maxf(160.0, tw), h - 10)

func _diario_grande(area: Rect2) -> void:
	var w := minf(area.size.x * 0.8, 700.0)
	var h := area.size.y * 0.8
	var x := area.position.x + (area.size.x - w) / 2
	var y := area.position.y + area.size.y * 0.1
	var p := _pan(radice, x, y, w, h, Color(0.05, 0.045, 0.04, 0.96), ORO, 2, 10)
	_et(p, "Diario della partita", 26, ORO2, 0, 10, w, font_t, true)
	var righe := int((h - 110) / 25.0)
	var ultime := diario.slice(maxi(0, diario.size() - righe))
	_rtl(p, "\n".join(ultime), 19, 16, 50, w - 32, h - 110)
	_btn(p, "Chiudi", 20, w / 2 - 90, h - 56, 180, 46, func():
		mostra_diario = false
		sporco = true)

func _finestra_fine(area: Rect2) -> void:
	var w := minf(area.size.x * 0.86, 620.0)
	var h := 260.0
	var x := area.position.x + (area.size.x - w) / 2
	var y := area.position.y + (area.size.y - h) / 2
	var p := _pan(radice, x, y, w, h, Color(0.05, 0.045, 0.04, 0.95), ORO2, 3, 12)
	var t := "PATTA"
	if S.vincitore < 2:
		t = "VINCE IL %s" % D.COLORE_GIOCATORE[S.vincitore].to_upper()
		if modo == "ia" or modo == "online" or ospite:
			var io_g := ospite_g if ospite else _lato()
			t = "HAI VINTO!" if S.vincitore == io_g else "HAI PERSO"
	_et(p, t, 44, ORO2, 0, 18, w, font_t, true)
	_et(p, S.motivo, 21, AVORIO, 20, 84, w - 40, font_b, true)
	var bw := (w - 50) / 3
	_btn(p, "Rivedi la partita", 19, 15, h - 76, bw, 58, _avvia_replay)
	_btn(p, "Nuova partita", 19, 25 + bw, h - 76, bw, 58, func():
		schermo = "nuova"
		sporco = true, not ospite, ROSSO)
	_btn(p, "Guarda il tavolo", 19, 35 + bw * 2, h - 76, bw, 58, func():
		fine_vista = false
		sporco = true)

func _zoom(w: float, h: float) -> void:
	var p := _pan(radice, 0, 0, w, h, Color(0, 0, 0, 0.78), Color(0, 0, 0, 0), 0, 0)
	p.gui_input.connect(func(e):
		if _tocco(e):
			zoom_carta = ""
			sporco = true)
	var dm := _carta_dim(w * 0.8, h * 0.88)
	var r := _img(radice, zoom_carta, (w - dm.x) / 2, (h - dm.y) / 2, dm.x, dm.y)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_et(radice, "Tocca per chiudere", 18, GRIGIO, 0, h - 34, w, font_b, true)

# ============================================================================ tutorial: pannello della lezione
func _lezione(x: float, y: float, w: float, h: float) -> void:
	var p := _pan(radice, x + 6, y + 6, w - 12, h - 12, PANNELLO, ORO.darkened(0.3), 2, 10)
	var pw := w - 12
	var l: Dictionary = GU.LEZIONI[tutorial]
	_et(p, l["titolo"], 28, ORO2, 14, 12, pw - 28, font_t)
	var testo: String = l["testo"]
	if tut_fatto and l.has("fatto"):
		testo = "[color=#8ee0a8][b]Fatto![/b][/color] " + l["fatto"]
	elif tut_fatto:
		testo = "[color=#8ee0a8][b]Fatto![/b][/color] Tocca Avanti per la prossima lezione."
	var bh := 58.0
	var extra := 0.0
	if not tut_fatto and S.fase == "azioni" and sel_pezzo >= 0:
		extra = 70.0
	_rtl_adatta(p, testo, 24, 14, 60, pw - 28, h - 12 - 60 - bh - 26 - extra)
	if extra > 0:
		var bx := 14.0
		for opz in _scelte_testo():
			var nome: String = "Vai fino a lui" if opz == "vai" else "Trascinalo a te"
			var o := str(opz)
			_btn(p, nome, 18, bx, h - 12 - bh - 18 - extra, 170, 54, func(): _scelta_testo(o), true, ROSSO)
			bx += 180
		if _puo_terminare():
			_btn(p, "Termina qui", 18, bx, h - 12 - bh - 18 - extra, 150, 54, _termina_qui, true, ROSSO)
	var avanti_ok: bool = l["obiettivo"] == "leggi" or tut_fatto
	var bw := (pw - 28 - 20) / 3
	_btn(p, "Indietro", 20, 14, h - 12 - bh - 12, bw, bh, func():
		if tutorial > 0:
			_inizia_tutorial(tutorial - 1), tutorial > 0)
	_btn(p, "Riprova", 20, 24 + bw, h - 12 - bh - 12, bw, bh, func(): _inizia_tutorial(tutorial))
	var ultimo := tutorial >= GU.LEZIONI.size() - 1
	_btn(p, "Fine" if ultimo else "Avanti", 22, 34 + bw * 2, h - 12 - bh - 12, bw, bh, func():
		if ultimo:
			tutorial = -1
			modo = "ia"
			guidata = true
			schermo = "nuova"
			sporco = true
		else:
			_inizia_tutorial(tutorial + 1), avanti_ok, ROSSO if avanti_ok else PANNELLO2)
	# carte del tutorial: in recluta il mercato compare sopra il tabellone; la mia squadra in basso a sinistra
	if S.fase == "recluta":
		pass

# ============================================================================ regolamento
func _regole(w: float, h: float) -> void:
	_sfondo(w, h, 0.22)
	var pg: Dictionary = GU.REGOLE[pagina_regole]
	var oriz := w > h
	_titolo(radice, pg["titolo"], 38, 0, 12, w)
	var top := 70.0
	var bot := 80.0
	var carte: Array = pg.get("carte", [])
	var tx := w * 0.05
	var tw := w * 0.9
	var th := h - top - bot
	if not carte.is_empty():
		if oriz:
			var cw := w * 0.3
			var n := carte.size()
			var col := 1 if n == 1 else 2
			var rig := int(ceil(n / float(col)))
			var cdw := (cw - 20) / col
			var cdh := (th - 10) / rig
			for i in n:
				var dm := _carta_dim(cdw - 8, cdh - 8)
				var cx := w - cw + (i % col) * cdw + (cdw - dm.x) / 2
				var cy: float = top + floor(i / col) * cdh
				var nome: String = carte[i]
				var perc := "res://assets/img/carte/%s.webp" % nome
				_carta(radice, perc, cx, cy, dm.x, dm.y, func():
					zoom_carta = perc
					sporco = true)
			tw = w - cw - tx - 20
		else:
			var ch := h * 0.22
			var n := carte.size()
			var dm := _carta_dim((w * 0.9) / n - 10, ch)
			for i in n:
				var nome: String = carte[i]
				var perc := "res://assets/img/carte/%s.webp" % nome
				_carta(radice, perc, w * 0.05 + i * ((w * 0.9) / n) + ((w * 0.9) / n - dm.x) / 2, top, dm.x, dm.y, func():
					zoom_carta = perc
					sporco = true)
			top += ch + 10
			th = h - top - bot
	var p := _pan(radice, tx - 10, top - 6, tw + 20, th + 6, Color(0.05, 0.045, 0.04, 0.88), ORO.darkened(0.4), 1, 8)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rtl_adatta(radice, pg["testo"], 26, tx, top, tw, th)
	var bw := minf(220.0, w * 0.22)
	_btn(radice, "Pagina precedente", 20, w * 0.05, h - 66, bw, 54, func():
		pagina_regole -= 1
		sporco = true, pagina_regole > 0)
	_et(radice, "%d / %d" % [pagina_regole + 1, GU.REGOLE.size()], 22, AVORIO, w / 2 - 60, h - 52, 120, font_m, true)
	_btn(radice, "Pagina successiva", 20, w * 0.95 - bw, h - 66, bw, 54, func():
		pagina_regole += 1
		sporco = true, pagina_regole < GU.REGOLE.size() - 1)
	_btn(radice, "Chiudi", 20, w / 2 + 80, h - 66, 130, 54, func():
		schermo = "tavolo" if S != null and (tutorial >= 0 or S.fase != "fine" or fine_vista) else "menu"
		sporco = true)

# ============================================================================ online: stanza, ospite, pubblicazione
func _pubblica_sala() -> void:
	if not rete.web or rete.codice == "":
		return
	var l := []
	for s in stanza_posti:
		l.append({"s": s, "n": stanza_posti[s]["nome"]})
	rete.stato({"v": versione, "fase": "sala", "g": l, "modo": modo})

## chi ospita pubblica lo stato completo (il gioco non ha informazioni nascoste) e i comandi possibili
func _pubblica() -> void:
	if ospite or not rete.web or rete.codice == "" or S == null:
		return
	if not posti.any(func(p): return p["tipo"] == "online" or p["tipo"] == "telefono"):
		return
	var cmd := []
	var att: int = S.attore() if S.fase != "fine" else -1
	if att >= 0 and (posti[att]["tipo"] == "telefono" or posti[att]["tipo"] == "online"):
		if S.fase == "azioni":
			for a in RG.tutte_le_azioni(S):
				cmd.append({"t": "azione", "p": a["p"], "k": a["k"], "a": a["a"]})
			cmd.append({"t": "fine"})
		else:
			cmd = RG.comandi(S)
	var gp := []
	for x in posti:
		gp.append({"tipo": x["tipo"], "slot": x.get("slot", -1), "nome": x["nome"]})
	var d: Dictionary = S.a_dizionario()
	d.erase("storia")
	rete.stato({"v": versione, "fase": "gioco", "S": d, "C": cmd, "att": att, "gp": gp, "log": diario.slice(maxi(0, diario.size() - 8)), "modo": modo})

func _evento(e: Dictionary) -> void:
	match e.get("e", ""):
		"pronto":
			var s := str(e.get("salvato", ""))
			if s != "" and salvato == "":
				salvato = s
			sporco = true
		"stanza":
			_pubblica_sala()
			sporco = true
		"posto":
			var s := int(e.get("s", -1))
			if s < 0 or str(e.get("uid", "")) == "":
				return
			stanza_posti[s] = {"uid": str(e["uid"]), "nome": str(e.get("nome", "?")).left(16)}
			if S != null and schermo == "tavolo":
				for g in posti.size():
					if (posti[g]["tipo"] == "online" or posti[g]["tipo"] == "telefono") and int(posti[g].get("slot", -1)) == s:
						posti[g]["nome"] = stanza_posti[s]["nome"]
				_pubblica()
			rete.suono("tocca")
			sporco = true
		"via":
			stanza_posti.erase(int(e.get("s", -1)))
			sporco = true
		"atto":
			_atto(int(e.get("s", -1)), str(e.get("k", "")), str(e.get("v", "")))
		"seduto":
			ospite_slot = int(e.get("slot", -1))
			ospite_stato = "seduto"
			rete.salva("leaders_nome", ospite_nome)
			sporco = true
		"errore_stanza":
			ospite_stato = "errore:" + str(e.get("msg", ""))
			sporco = true
		"cacciato":
			if ospite:
				ospite_stato = "errore:Chi ospita ti ha tolto dalla partita."
				schermo = "entra"
				sporco = true
		"gioco":
			if ospite:
				_gioco_ospite(str(e.get("d", "")))

func _atto(slot: int, k: String, v: String) -> void:
	if S == null or k != "c":
		return
	var g := -1
	for i in posti.size():
		if (posti[i]["tipo"] == "online" or posti[i]["tipo"] == "telefono") and int(posti[i].get("slot", -1)) == slot:
			g = i
	if g < 0 or S.fase == "fine" or S.attore() != g:
		_pubblica()
		return
	var cmd = JSON.parse_string(v)
	if not (cmd is Dictionary):
		return
	cmd = _normalizza(cmd)
	cmd.erase("a")
	if not _esegui(cmd):
		_pubblica()

func _normalizza(v):
	if v is float and v == floor(v):
		return int(v)
	if v is Array:
		return v.map(func(x): return _normalizza(x))
	if v is Dictionary:
		var r := {}
		for kk in v:
			r[kk] = _normalizza(v[kk])
		return r
	return v

func _entra(w: float, h: float) -> void:
	_sfondo(w, h, 0.3)
	var bw := minf(620.0, w * 0.9)
	var x := (w - bw) / 2.0
	var y := h * 0.08
	_titolo(radice, "Partita online", int(minf(60.0, w / 12.0)), 0, y, w)
	y += 90
	_et(radice, "Vedi il tavolo e decidi da qui. La partita la tiene aperta chi ti ha invitato.", 21, AVORIO, x, y, bw, font_b, true)
	y += 70
	if ospite_stato == "seduto":
		_et(radice, "Sei nella stanza %s. Aspetta che chi ospita inizi la partita." % rete.codice, 24, ORO2, x, y, bw, font_m, true)
		return
	var le_c := LineEdit.new()
	le_c.placeholder_text = "Codice della stanza (4 lettere)"
	le_c.text = ospite_codice
	le_c.max_length = 4
	le_c.position = Vector2(x, y)
	le_c.size = Vector2(bw, 60)
	le_c.add_theme_font_size_override("font_size", 28)
	le_c.alignment = HORIZONTAL_ALIGNMENT_CENTER
	radice.add_child(le_c)
	y += 74
	var le_n := LineEdit.new()
	le_n.placeholder_text = "Il tuo nome"
	le_n.text = ospite_nome
	le_n.max_length = 16
	le_n.position = Vector2(x, y)
	le_n.size = Vector2(bw, 60)
	le_n.add_theme_font_size_override("font_size", 28)
	le_n.alignment = HORIZONTAL_ALIGNMENT_CENTER
	radice.add_child(le_n)
	y += 80
	if ospite_stato.begins_with("errore:"):
		_et(radice, ospite_stato.substr(7), 22, Color(1, 0.6, 0.5), x, y, bw, font_b, true)
		y += 40
	elif ospite_stato == "entro":
		_et(radice, "Mi collego...", 22, AVORIO, x, y, bw, font_b, true)
		y += 40
	if not rete.web:
		_et(radice, "La partita online funziona nella versione web.", 20, Color(1, 0.6, 0.5), x, y, bw, font_b, true)
		y += 40
	_btn(radice, "ENTRA", 30, x, y, bw, 70, func():
		ospite_codice = le_c.text.strip_edges().to_upper()
		ospite_nome = le_n.text.strip_edges()
		if ospite_codice.length() != 4 or ospite_nome == "":
			ospite_stato = "errore:Scrivi il codice della stanza e il tuo nome."
			sporco = true
			return
		ospite = true
		ospite_stato = "entro"
		rete.entra(ospite_codice, ospite_nome, 1)
		sporco = true, rete.web and ospite_stato != "entro", ROSSO, font_t)
	y += 90
	_btn(radice, "Menu", 22, x, y, 200, 56, func():
		ospite = false
		ospite_stato = ""
		schermo = "menu"
		sporco = true)

## chi gioca online: arriva lo stato della partita da chi ospita
func _gioco_ospite(testo: String) -> void:
	var d = JSON.parse_string(testo)
	if not (d is Dictionary):
		return
	if str(d.get("fase", "")) == "sala":
		sporco = true
		return
	if not d.has("S"):
		return
	var v := int(d.get("v", 0))
	if v == ospite_v and S != null:
		return
	ospite_v = v
	inviato = false
	var gp: Array = d.get("gp", [])
	ospite_g = -1
	posti = []
	for g in gp.size():
		var x: Dictionary = gp[g]
		posti.append({"tipo": str(x.get("tipo", "ia")), "nome": str(x.get("nome", "")), "slot": int(x.get("slot", -1))})
		if int(x.get("slot", -1)) == ospite_slot and str(x.get("tipo", "")) == "online":
			ospite_g = g
	var nuovo = RG.Stato.da_dizionario(_normalizza(d["S"]))
	var prima_turno: int = S.attore() if S != null and S.fase != "fine" else -1
	S = nuovo
	modo = "online"
	diario = []
	for r in d.get("log", []):
		diario.append(str(r))
	if schermo != "tavolo":
		schermo = "tavolo"
		mappa2d.pos_anim = {}
		var lato := maxi(0, ospite_g)
		mappa2d.capovolta = lato == 1
		mappa3d.capovolta = lato == 1
		mappa2d.azzera_vista()
		mappa3d.azzera_vista()
		_azzera_dopo.call_deferred()
	if S.fase != "fine" and S.attore() == ospite_g and prima_turno != ospite_g:
		rete.suono("turno")
	if S.fase == "fine" and not fine_vista:
		fine_vista = true
	sel_pezzo = -1
	prefisso = []
	sel_carta = -1
	recl_k = []
	_aggiorna_mappe()
	sporco = true

# ============================================================================ prove automatiche e screenshot
func _prova(cosa: String) -> void:
	await get_tree().process_frame
	if par.has("2d"):
		vista3d = false
	match cosa:
		"tavolo", "3d", "2d", "esperto", "ia":
			modo = "ia" if cosa != "tavolo" else "locale"
			esperto = cosa == "esperto"
			colore = 0
			chi_inizia = 0
			livello = int(par.get("livello", "1"))
			guidata = par.has("guidata")
			if cosa == "2d":
				vista3d = false
			if cosa == "3d":
				vista3d = true
			_nuova_partita()
			# turni automatici per arrivare a metà partita
			var passi := int(par.get("passi", "0"))
			if par.has("fino_alla_fine"):
				posti[0] = {"tipo": "ia", "nome": "Computer 1", "slot": -1}
				ia[0].budget = 150
				ia[1].budget = 150
				ia[0].controlli = 2
				ia[1].controlli = 2
			var aiuto := IAC.new(1, 3)
			while passi > 0 and S.fase != "fine":
				await get_tree().create_timer(0.05).timeout
				if _io() < 0:
					continue
				var g := _io()
				match S.fase:
					"azioni":
						var r = IAC.Ricerca.new(aiuto, S.copia(), g)
						while not r.passo(500):
							pass
						for c in r.scelta:
							if c["t"] == "nemesi" and S.fase != "nemesi":
								continue
							_esegui(c)
						if S.fase == "azioni" and S.turno == g:
							_esegui({"t": "fine"})
					"recluta":
						_esegui(aiuto.scegli_reclutamento(S, g))
					"bando":
						_esegui(aiuto.scegli_bando(S, g))
					"nemesi":
						_esegui(aiuto.scegli_nemesi(S, g))
				passi -= 1
			if par.has("seleziona"):
				var attesa := 0
				while (_io() < 0 or S.fase != "azioni") and attesa < 300:
					await get_tree().create_timer(0.1).timeout
					attesa += 1
				for i in S.pt.size():
					if S.po[i] == _io() and S.pt[i] == int(par["seleziona"]):
						_seleziona(i)
				if par.has("clic"):
					await get_tree().create_timer(0.3).timeout
					var ev := _evidenziate()
					if not ev.is_empty():
						_casella(ev.keys()[0])
				if par.has("fine_azioni"):
					await get_tree().create_timer(0.5).timeout
					_fine_azioni()
		"vetrina":
			# le miniature in fila, per controllarle da vicino: vetrina=4,10,11 (tipi) 
			modo = "locale"
			colore = 0
			chi_inizia = 0
			_nuova_partita()
			var tipi: Array = str(par.get("tipi", "0,4,10,11")).split(",")
			var celle := [RG.casella(-2, 1), RG.casella(-1, 1), RG.casella(0, 1), RG.casella(1, 0), RG.casella(2, -1), RG.casella(3, -2)]
			var celle_n := [RG.casella(-2, -1), RG.casella(-1, -1), RG.casella(0, -1), RG.casella(1, -2), RG.casella(2, -3), RG.casella(-3, 0)]
			for n in mini(tipi.size(), 6):
				for g in 2:
					var c: int = celle[n] if g == 0 else celle_n[n]
					S.pt.append(int(tipi[n])); S.po.append(g); S.pc.append(c)
					S.occ[c] = S.pt.size() - 1
			mappa2d.pos_anim = {}
			_aggiorna_mappe()
		"tutorial":
			_inizia_tutorial(int(par.get("lezione", "0")))
		"regole":
			pagina_regole = int(par.get("pagina", "0"))
			schermo = "regole"
			sporco = true
		"nuova":
			_vai_nuova(str(par.get("modo", "ia")))
			if par.has("inizia_dopo"):
				await get_tree().create_timer(float(par["inizia_dopo"])).timeout
				print("PROVA: inizio la partita, posti in stanza ", stanza_posti)
				_nuova_partita()
				print("PROVA: schermo ", schermo, " posti ", posti)
		"menu":
			pass
	if par.has("pitch"):
		for _i in 5:
			await get_tree().process_frame
		if par.has("cz"):
			mappa3d.centro = Vector3(0, 0, float(par["cz"]))
		mappa3d.pitch = float(par["pitch"])
		mappa3d.dist = float(par.get("dist", "12"))
		mappa3d._camera()
	if par.has("zoom"):
		zoom_carta = "res://assets/img/carte/%s.webp" % par["zoom"]
		sporco = true
	if par.has("mercato"):
		mostra_mercato = true
		sporco = true
	if par.has("scatta"):
		await get_tree().create_timer(float(par.get("dopo", "2.5"))).timeout
		sporco = true
		await get_tree().process_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(str(par["scatta"]))
		get_tree().quit()
