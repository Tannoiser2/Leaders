extends SceneTree
## Rigioca una partita IA esperta (Bianco) contro facile (Nero) e controlla la sconfitta del Bianco.
const RG := preload("res://scripts/regole.gd")
const IAC := preload("res://scripts/ia.gd")
const D := preload("res://scripts/dati.gd")
func _init():
	var p := int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 2
	var s = RG.nuova(false, p % 2, 1000 + p)
	var ia := [IAC.new(2, 11 + p), IAC.new(0, 77 + p)]
	var dopo_bianco = null
	var passi := 0
	while s.fase != "fine" and passi < 2000:
		passi += 1
		var g: int = s.attore()
		match s.fase:
			"bando": RG.esegui(s, ia[g].scegli_bando(s, g))
			"nemesi": RG.esegui(s, ia[g].scegli_nemesi(s, g))
			"recluta": RG.esegui(s, ia[g].scegli_reclutamento(s, g))
			"azioni":
				var ric = IAC.Ricerca.new(ia[g], s, g)
				while not ric.passo(400): pass
				if g == 0 and not ric.candidati.is_empty() and ric.candidati[0][0] < -100000:
					var c0 = ric.candidati[0]
					print("   nessuna mossa sicura trovata")
				if g == 0:
					print("T%d Bianco: candidati %d, nodi %d, migliori: %s" % [s.mosse, ric.candidati.size(), ric.nodi, str(ric.candidati.slice(0, 3).map(func(c): return snappedf(c[0], 1)))])
				for c in ric.scelta:
					if s.fase == "fine" or s.attore() != g: break
					if c["t"] == "nemesi" and s.fase != "nemesi": continue
					var l = RG.esegui(s, c)
					if g == 1: print("   Nero: ", l)
				if s.fase == "azioni" and s.turno == g:
					RG.esegui(s, {"t": "fine"})
				while s.fase == "recluta" and s.turno == g:
					RG.esegui(s, ia[g].scegli_reclutamento(s, g))
				if g == 0 and s.fase != "fine":
					dopo_bianco = s.copia()
					var pv = ia[0].puo_vincere(dopo_bianco, 1, 20000)
					print("   dopo il Bianco: il Nero può vincere? ", pv, "  pressione ", IAC.pressione(s, 0), " minacce ", IAC.minacce(s, 1, 0), " liberi ", IAC.liberi(s, 0))
	print("FINE: ", s.motivo, " vincitore ", s.vincitore)
	quit()

func _cammino(s, g: int) -> void:
	var coda := [[s, []]]
	var testa := 0
	var visti := {}
	while testa < coda.size() and testa < 20000:
		var e = coda[testa]
		testa += 1
		var st = e[0]
		var k: String = st.chiave() + "#" + str(st.agito)
		if visti.has(k): continue
		visti[k] = true
		if st.fase != "azioni": continue
		for a in RG.tutte_le_azioni(st):
			var ns = st.copia()
			var l = RG.esegui(ns, {"t": "azione", "p": a["p"], "k": a["k"], "_a": a})
			var path: Array = e[1].duplicate()
			path.append(l)
			if ns.vincitore == g:
				print("   CAMMINO VINCENTE: ", path)
				return
			if ns.fase == "nemesi":
				RG.esegui(ns, {"t": "nemesi", "k": [ns.nemesi_opz[0]]})
			coda.append([ns, path])
	print("   nessun cammino vincente con le azioni")
