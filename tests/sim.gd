extends SceneTree
## Partite automatiche IA contro IA: controlla che il motore non si blocchi e misura i tempi.
## Uso: godot --headless --path . --script res://tests/sim.gd -- [partite] [livello] [esperto 0/1]

const RG := preload("res://scripts/regole.gd")
const IAC := preload("res://scripts/ia.gd")

func _init() -> void:
	var argv := OS.get_cmdline_user_args()
	var partite := int(argv[0]) if argv.size() > 0 else 4
	var liv := int(argv[1]) if argv.size() > 1 else 1
	var esperto := argv.size() > 2 and argv[2] == "1"
	var liv_n := int(argv[3]) if argv.size() > 3 else liv
	var vitt := [0, 0, 0]
	var t_max := 0
	var t_tot := 0
	var n_turni := 0
	for p in partite:
		var s = RG.nuova(esperto, p % 2, 1000 + p)
		var ia := [IAC.new(liv, 11 + p), IAC.new(liv_n, 77 + p)]
		var passi := 0
		while s.fase != "fine" and passi < 2000:
			passi += 1
			var g: int = s.attore()
			var t0 := Time.get_ticks_msec()
			match s.fase:
				"bando":
					RG.esegui(s, ia[g].scegli_bando(s, g))
				"nemesi":
					RG.esegui(s, ia[g].scegli_nemesi(s, g))
				"recluta":
					var r: Dictionary = ia[g].scegli_reclutamento(s, g)
					if r.is_empty():
						push_error("nessun reclutamento ma fase recluta")
						break
					RG.esegui(s, r)
				"azioni":
					var ric = IAC.Ricerca.new(ia[g], s, g)
					while not ric.passo(400):
						pass
					for c in ric.scelta:
						if s.fase == "fine" or s.attore() != g:
							break
						if c["t"] == "nemesi" and s.fase != "nemesi":
							continue
						var l: Array = RG.esegui(s, c)
						if l.is_empty():
							push_error("comando rifiutato: " + str(c) + " fase " + s.fase + " piano " + str(ric.scelta))
					if s.fase == "azioni" and s.turno == g:
						RG.esegui(s, {"t": "fine"})
					n_turni += 1
			var dt := Time.get_ticks_msec() - t0
			if OS.get_environment("DBG") != "": print(s.fase, " g", g, " dt ", dt, " mosse ", s.mosse)
			t_max = maxi(t_max, dt)
			t_tot += dt
		vitt[maxi(0, s.vincitore) if s.vincitore >= 0 else 2] += 1
		print("partita %d: vince %d dopo %d turni (%s) carte %s / %s" % [p, s.vincitore, s.mosse, s.motivo, str(s.carte[0]), str(s.carte[1])])
	print("vittorie Bianco/Nero/patte: ", vitt, "  tempo massimo per decisione ms: ", t_max, "  medio per turno ms: ", t_tot / maxi(1, n_turni))
	quit()
