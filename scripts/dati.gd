class_name Dati
extends RefCounted
## Dati fissi di Leaders: personaggi, nomi italiani, testi delle carte, geometria del tabellone.

enum { LEADER, ACROBATA, BIRRAIO, CAVALIERE, BRUTO, GUARDIA, ILLUSIONISTA, RAMPINO, MANIPOLATRICE,
	VAGABONDA, ARCIERA, ASSASSINO, CARCERIERE, PROTETTORE, VISIR, NEMESI, EREMITA, CUCCIOLO }

## identificativi (nomi dei file delle immagini)
const ID := ["leader", "acrobata", "birraio", "cavaliere", "bruto", "guardia", "illusionista", "rampino",
	"manipolatrice", "vagabonda", "arciera", "assassino", "carceriere", "protettore", "visir", "nemesi",
	"eremita", "cucciolo"]

## nome italiano e articolo
const NOME := ["Leader", "Acrobata", "Mastro Birraio", "Cavaliere", "Bruto", "Guardia Reale", "Illusionista",
	"Lanciarampino", "Manipolatrice", "Vagabonda", "Arciera", "Assassino", "Carceriere", "Protettore", "Visir",
	"Nemesi", "Eremita", "Cucciolo"]
const ARTICOLO := ["il", "l'", "il", "il", "il", "la", "l'", "il", "la", "la", "l'", "l'", "il", "il", "il",
	"la", "l'", "il"]
## nome della carta (Eremita e Cucciolo stanno sulla stessa carta)
const NOME_CARTA := ["Leader", "Acrobata", "Mastro Birraio", "Cavaliere", "Bruto", "Guardia Reale", "Illusionista",
	"Lanciarampino", "Manipolatrice", "Vagabonda", "Arciera", "Assassino", "Carceriere", "Protettore", "Visir",
	"Nemesi", "Eremita e Cucciolo", "Cucciolo"]

## tipo di abilità: 0 = attiva (rossa), 1 = passiva (blu), 2 = speciale (verde), -1 = nessuna (Leader)
const CATEGORIA := [-1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 2, 2, 2]
const NOME_CATEGORIA := ["abilità attiva", "abilità passiva", "abilità speciale"]

## testo della carta, senza segni speciali
const TESTO := [
	"Il tuo Leader. Si muove di una casella. Se viene catturato o circondato, perdi.",
	"Salta in linea retta oltre un personaggio adiacente. Può saltare due volte di seguito.",
	"Sposta di una casella un alleato adiacente.",
	"Si muove di due caselle in linea retta.",
	"Entra nella casella di un nemico adiacente e lo spinge in una delle tre caselle opposte, a tua scelta.",
	"Va in una casella adiacente al tuo Leader. Poi può muoversi di un'altra casella.",
	"Scambia di posto con un personaggio visibile, non adiacente, in linea retta.",
	"Si muove in linea retta fino a un personaggio visibile, oppure lo trascina finché non gli è adiacente.",
	"Sposta di una casella un nemico non adiacente, visibile in linea retta.",
	"Va in una casella qualsiasi non adiacente a un nemico.",
	"Aiuta a catturare il Leader avversario da due caselle in linea retta, anche se non è visibile. Non aiuta a catturare se è adiacente.",
	"Cattura il Leader avversario anche senza l'aiuto di un alleato.",
	"I nemici adiacenti non possono usare la loro abilità attiva.",
	"Le abilità nemiche non possono spostare il Protettore né gli alleati adiacenti.",
	"Il tuo Leader può muoversi di una casella in più durante la sua azione.",
	"Non agisce nella sua fase azioni. Se il Leader avversario si muove, la Nemesi deve muoversi di due caselle e finire in una casella nuova.",
	"Recluti sia l'Eremita sia il Cucciolo. Puoi muovere l'uno, l'altro o entrambi, uno dopo l'altro. Il Cucciolo non aiuta a catturare il Leader avversario.",
	"Arriva insieme all'Eremita. Si muove di una casella. Non aiuta a catturare il Leader avversario.",
]

## carte del mazzo dei personaggi (16): dall'Acrobata all'Eremita e Cucciolo
const MAZZO := [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]

const COLORE_GIOCATORE := ["Bianco", "Nero"]
const AGG_GIOCATORE := ["bianco", "nero"]   # aggettivo dopo il nome del personaggio
const AGG_GIOCATORE_F := ["bianca", "nera"]
const FEMMINILE := [false, false, false, false, false, true, false, false, true, true, true, false, false,
	false, false, true, false, false]

static func nome_pezzo(tipo: int, giocatore: int, articolo := true) -> String:
	var agg: String = AGG_GIOCATORE_F[giocatore] if FEMMINILE[tipo] else AGG_GIOCATORE[giocatore]
	var n: String = NOME[tipo] + " " + agg
	if not articolo:
		return n
	var a: String = ARTICOLO[tipo]
	return (a + n) if a.ends_with("'") else (a + " " + n)

static func immagine_pedina(tipo: int, giocatore: int) -> String:
	return "res://assets/img/pedine/%s_%s.webp" % [ID[tipo], "b" if giocatore == 0 else "n"]

static func immagine_carta(tipo: int, giocatore := 0) -> String:
	if tipo == LEADER:
		return "res://assets/img/carte/leader_%s.webp" % ("b" if giocatore == 0 else "n")
	if tipo == CUCCIOLO:
		tipo = EREMITA
	return "res://assets/img/carte/%s.webp" % ID[tipo]

# ---------------------------------------------------------------------------- tabellone
## Tabellone: esagono di lato 4 (37 caselle) con le caselle in colonne verticali (esagoni "flat-top").
## Coordinate assiali (q, r): q = colonna da -3 a 3, r cresce verso il basso.
## Il Bianco (giocatore 0) sta in basso, il Nero (giocatore 1) in alto.
const DIREZIONI := [Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1)]

## immagine del tabellone: centro della casella centrale e lato dell'esagono in pixel
const TAB_DIM := Vector2(1638, 1879)
const TAB_CENTRO := Vector2(819.0, 930.6)
const TAB_LATO := 139.32
