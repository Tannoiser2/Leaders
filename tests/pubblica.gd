extends SceneTree
## Stampa lo stato come lo pubblica chi ospita (per provare la pagina di chi gioca online)
const RG := preload("res://scripts/regole.gd")
func _init():
	var s = RG.nuova(false, 1, 7)
	var cmd := []
	for a in RG.tutte_le_azioni(s):
		cmd.append({"t": "azione", "p": a["p"], "k": a["k"], "a": a["a"]})
	cmd.append({"t": "fine"})
	var d: Dictionary = s.a_dizionario()
	d.erase("storia")
	var gp := [{"tipo": "umano", "slot": -1, "nome": "Stefano"}, {"tipo": "online", "slot": 1, "nome": "Amico"}]
	print("JSON:" + JSON.stringify({"v": 5, "fase": "gioco", "S": d, "C": cmd, "att": 1, "gp": gp, "log": ["Comincia il Nero."], "modo": "online"}))
	quit()
