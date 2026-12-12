extends SceneTree
## Controlla che ogni lezione del tutorial si possa completare.
const RG := preload("res://scripts/regole.gd")
const GU := preload("res://scripts/guida.gd")
func _init():
	var ok := true
	for n in GU.LEZIONI.size():
		var l: Dictionary = GU.LEZIONI[n]
		var s = GU.stato_lezione(n)
		var esito := "ok"
		match l["obiettivo"]:
			"muovi", "abilita":
				var trovato := false
				for a in RG.tutte_le_azioni(s):
					var t: int = s.pt[a["p"]]
					if (int(l["pezzo"]) < 0 or t == int(l["pezzo"])) and (l["obiettivo"] == "muovi" or a["a"]):
						trovato = true
				if not trovato:
					esito = "NESSUNA AZIONE"
			"recluta":
				if RG.reclutamenti(s).is_empty():
					esito = "NESSUN RECLUTAMENTO"
			"vittoria":
				var v := false
				for a in RG.tutte_le_azioni(s):
					var c = s.copia()
					RG.esegui(c, {"t": "azione", "p": a["p"], "k": a["k"]})
					if c.vincitore == 0:
						v = true
				if not v:
					esito = "NON SI PUO' VINCERE"
		for g in 2:
			if RG.perso(s, g):
				esito += " (leader %d già perso)" % g
		print("%2d %-40s %s" % [n + 1, l["titolo"], esito])
		if esito != "ok":
			ok = false
	print("TUTTO OK" if ok else "ERRORI")
	quit()
