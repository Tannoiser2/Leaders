class_name Guida
extends RefCounted
## Testi della guida: tutorial passo passo, regolamento completo, consigli durante la partita guidata.

const D := preload("res://scripts/dati.gd")
const RG := preload("res://scripts/regole.gd")

# ============================================================================ tutorial
## Ogni lezione: posizione dei pezzi [tipo, giocatore, q, r], cosa si deve fare, testi prima e dopo.
## obiettivo: "leggi" (basta Avanti), "muovi" (muovi il pezzo indicato), "abilita" (usa l'abilità del pezzo
## indicato), "recluta", "vittoria" (cattura o circonda il Leader nero).
const LEZIONI := [
	{
		"titolo": "Benvenuto a Leaders",
		"testo": "In Leaders due aspiranti sovrani si sfidano a un duello senza eserciti e senza sangue: [b]vince chi cattura il Leader avversario[/b].\n\nOgni giocatore comincia con il solo Leader sul tabellone e, turno dopo turno, recluta [b]quattro alleati[/b] con poteri diversi, fino ad avere cinque personaggi.\n\nTu giochi con il [b]Bianco[/b], in basso; l'avversario è il [b]Nero[/b], in alto. Tocca Avanti per continuare.",
		"pezzi": [[0, 0, 0, 3], [0, 1, 0, -3]],
		"obiettivo": "leggi",
	},
	{
		"titolo": "Il tabellone",
		"testo": "Il tabellone ha [b]37 caselle[/b]. I due Leader partono dalle caselle con il grande sole, una per lato.\n\nLe caselle con il [b]cerchio dorato[/b] sono le caselle di reclutamento: sei dalla tua parte (quelle illuminate) e sei dalla parte del Nero. I personaggi che recluti entrano in gioco [b]solo dalle caselle dorate del tuo lato[/b].\n\nDue caselle sono [b]adiacenti[/b] quando si toccano. Una [b]linea retta[/b] è una fila di caselle in una delle sei direzioni.",
		"pezzi": [[0, 0, 0, 3], [0, 1, 0, -3]],
		"evidenzia_reclutamento": true,
		"obiettivo": "leggi",
	},
	{
		"titolo": "Il turno: la fase azioni",
		"testo": "Il turno ha due fasi: prima le [b]azioni[/b], poi il [b]reclutamento[/b].\n\nNella fase azioni [b]ogni tuo personaggio può fare una sola azione[/b]: muoversi in una casella adiacente libera [b]oppure[/b] usare la sua abilità attiva. Puoi farli agire nell'ordine che vuoi, e anche non farli agire.\n\n[b]Prova:[/b] tocca il tuo Leader sul tabellone, poi una delle caselle verdi per muoverlo in avanti.",
		"pezzi": [[0, 0, 0, 3], [0, 1, 0, -3]],
		"obiettivo": "muovi", "pezzo": 0,
		"fatto": "Bene! Il Leader ha usato la sua azione: la sua carta si scurisce fino al prossimo turno. Avanzare il Leader all'inizio è una delle aperture migliori: occupa il tabellone e lascia libere le caselle di reclutamento.",
	},
	{
		"titolo": "La fase di reclutamento",
		"testo": "Dopo le azioni scegli [b]una delle tre carte disponibili[/b] e metti il personaggio su una casella dorata libera del tuo lato. Poi si scopre una nuova carta dal mazzo, così le carte disponibili sono sempre tre.\n\nQuando hai cinque carte (il Leader conta) salti il reclutamento per il resto della partita. Chi gioca [b]per secondo[/b] recluta [b]due volte[/b] nel suo primo turno, per compensare lo svantaggio.\n\n[b]Prova:[/b] tocca il Lanciarampino tra le carte disponibili, poi una casella dorata.",
		"pezzi": [[0, 0, 0, 2], [0, 1, 0, -3]],
		"fase": "recluta", "mercato": [7, 3, 10],
		"obiettivo": "recluta",
		"fatto": "Ottimo: il nuovo alleato è in gioco e potrà agire dal prossimo turno. Le carte dei tuoi personaggi sono i tuoi comandi: toccandole scegli chi far agire.",
	},
	{
		"titolo": "Le abilità attive: il Cavaliere",
		"testo": "Le carte con l'icona [b]rossa[/b] hanno un'[b]abilità attiva[/b]: la usi al posto del movimento.\n\nIl [b]Cavaliere[/b] si muove di [b]due caselle in linea retta[/b] (la casella in mezzo deve essere libera).\n\n[b]Prova:[/b] tocca il Cavaliere. Le caselle [b]verdi[/b] sono il movimento normale, quelle [b]dorate[/b] l'abilità. Scegline una dorata.",
		"pezzi": [[0, 0, 0, 3], [3, 0, 1, 1], [0, 1, 0, -3]],
		"obiettivo": "abilita", "pezzo": 3,
	},
	{
		"titolo": "L'Acrobata",
		"testo": "L'[b]Acrobata[/b] salta in linea retta [b]sopra un personaggio adiacente[/b] (amico o nemico) e atterra nella casella subito dopo, che deve essere libera. [b]Può saltare due volte di seguito[/b].\n\n[b]Prova:[/b] tocca l'Acrobata, salta sopra il Bruto nero; poi, se vuoi, salta ancora sopra la Vagabonda, oppure tocca [b]Termina qui[/b].",
		"pezzi": [[0, 0, 0, 3], [1, 0, 0, 1], [4, 1, 0, 0], [9, 1, 1, -2], [0, 1, -2, -1]],
		"obiettivo": "abilita", "pezzo": 1,
	},
	{
		"titolo": "Il Bruto",
		"testo": "Il [b]Bruto[/b] entra nella casella di un [b]nemico adiacente[/b] e lo [b]spinge[/b] in una delle tre caselle dall'altra parte, a tua scelta.\n\n[b]Prova:[/b] tocca il Bruto, poi il Cavaliere nero (in rosso), poi la casella in cui spingerlo.",
		"pezzi": [[0, 0, 0, 3], [4, 0, 0, 1], [3, 1, 0, 0], [0, 1, 0, -3]],
		"obiettivo": "abilita", "pezzo": 4,
	},
	{
		"titolo": "Il Lanciarampino",
		"testo": "Il [b]Lanciarampino[/b] guarda in linea retta il primo personaggio [b]visibile[/b] (cioè senza nessuno in mezzo) e non adiacente. Può [b]lanciarsi fino a lui[/b], fermandosi accanto, [b]oppure trascinarlo[/b] fino a farlo arrivare accanto a sé.\n\n[b]Prova:[/b] tocca il Lanciarampino, poi il Leader nero in fondo alla colonna, poi scegli tra «Vai fino a lui» e «Trascinalo a te».",
		"pezzi": [[0, 0, -1, 3], [7, 0, 0, 2], [0, 1, 0, -3]],
		"obiettivo": "abilita", "pezzo": 7,
		"fatto": "Visto? Trascinare il Leader nemico verso i propri personaggi è una minaccia fortissima. Attenzione: quando il Leader nero si muove, anche per colpa tua, si attiva la Nemesi del Bianco, se c'è.",
	},
	{
		"titolo": "Le altre abilità attive",
		"testo": "[b]Illusionista[/b]: scambia di posto con un personaggio visibile, non adiacente, in linea retta.\n[b]Manipolatrice[/b]: sposta di una casella un nemico non adiacente, visibile in linea retta.\n[b]Mastro Birraio[/b]: sposta di una casella un alleato adiacente (che può ancora agire).\n[b]Vagabonda[/b]: va in una casella qualsiasi non adiacente a un nemico.\n[b]Guardia Reale[/b]: va accanto al proprio Leader, poi può fare un altro passo.\n\n[b]Prova[/b] una di queste abilità (caselle dorate).",
		"pezzi": [[0, 0, 0, 3], [6, 0, -2, 2], [8, 0, 2, 0], [2, 0, -1, 3], [9, 0, 1, 2], [5, 0, 3, -2], [0, 1, 0, -3], [10, 1, 0, -1], [4, 1, -2, -1]],
		"obiettivo": "abilita", "pezzo": -1,
	},
	{
		"titolo": "Le abilità passive",
		"testo": "Le carte con l'icona [b]blu[/b] funzionano da sole, sempre:\n[b]Carceriere[/b]: i nemici adiacenti non possono usare l'abilità attiva. Qui la tua Acrobata è accanto al Carceriere nero: toccala, vedrai solo caselle verdi.\n[b]Protettore[/b]: le abilità nemiche non possono spostare lui né gli alleati adiacenti.\n[b]Visir[/b]: il tuo Leader può muoversi di due caselle.\n[b]Arciera[/b]: aiuta a catturare il Leader nemico da due caselle in linea retta (non da adiacente).\n[b]Assassino[/b]: cattura il Leader nemico da solo, appena gli è adiacente.",
		"pezzi": [[0, 0, 0, 3], [1, 0, 0, 0], [14, 0, 1, 2], [12, 1, 0, -1], [13, 1, 2, -2], [0, 1, 1, -3]],
		"obiettivo": "leggi",
	},
	{
		"titolo": "Catturare il Leader",
		"testo": "Il Leader avversario è [b]catturato[/b] quando ha [b]due tuoi personaggi adiacenti[/b] (il tuo Leader conta). La partita finisce [b]subito[/b], appena dopo l'azione che lo cattura.\n\nIl Leader nero ha già la tua Acrobata accanto.\n\n[b]Prova:[/b] porta il Cavaliere accanto al Leader nero e vinci.",
		"pezzi": [[0, 0, 0, 3], [1, 0, 1, -3], [3, 0, 0, 0], [0, 1, 0, -2], [13, 1, -2, -1]],
		"obiettivo": "vittoria",
		"fatto": "Catturato! Ricorda: l'[b]Assassino[/b] cattura da solo, l'[b]Arciera[/b] aiuta da due caselle in linea retta, il [b]Cucciolo[/b] invece non aiuta mai a catturare.",
	},
	{
		"titolo": "Circondare il Leader",
		"testo": "Si vince anche se il Leader avversario è [b]circondato[/b]: tutte le caselle intorno a lui sono occupate, [b]da chiunque[/b], anche dai suoi alleati.\n\nIl Leader nero è nell'angolo: due caselle vicine sono già occupate dai suoi alleati.\n\n[b]Prova:[/b] occupa l'ultima casella libera intorno a lui con il Cavaliere.",
		"pezzi": [[0, 0, 0, 3], [3, 0, -1, 0], [0, 1, -3, 0], [13, 1, -2, -1], [2, 1, -3, 1]],
		"obiettivo": "vittoria",
		"fatto": "Circondato! Per lo stesso motivo [b]non chiudere mai il tuo Leader[/b] dietro i tuoi pezzi o in un angolo.",
	},
	{
		"titolo": "Il divieto e i personaggi speciali",
		"testo": "Nel tuo turno [b]non puoi mai far catturare o circondare il tuo Leader[/b]: le mosse che lo farebbero non sono permesse (il gioco non te le propone).\n\nLe carte con l'icona [b]verde[/b] sono speciali:\n[b]Nemesi[/b]: non agisce nella fase azioni. Ogni volta che il Leader avversario si muove (per qualsiasi motivo), la Nemesi [b]deve[/b] muoversi di due caselle e finire in una casella nuova (se non può, di una; se non può, resta ferma). Il suo proprietario sceglie dove.\n[b]Eremita e Cucciolo[/b]: una sola carta, due personaggi. Li piazzi entrambi su caselle dorate; ognuno ha la sua azione. Il Cucciolo non aiuta a catturare.",
		"pezzi": [[0, 0, 0, 3], [15, 0, 2, -1], [16, 0, -2, 2], [17, 0, -3, 3], [0, 1, 0, -3]],
		"obiettivo": "leggi",
	},
	{
		"titolo": "La modalità Esperto",
		"testo": "Quando conosci i personaggi prova la [b]modalità Esperto[/b]: niente mazzo, [b]tutte le 16 carte sono disponibili[/b] fin dall'inizio e recluti quella che vuoi.\n\nPrima del primo turno c'è una [b]fase di bando[/b]: il primo giocatore e poi il secondo tolgono dal gioco un personaggio a testa. Quando entrambi hanno tre personaggi (Leader compreso) si fa un secondo e ultimo bando.\n\nNon c'è più nessuna carta a caso: vince chi legge meglio le combinazioni.",
		"pezzi": [[0, 0, 0, 3], [0, 1, 0, -3]],
		"obiettivo": "leggi",
	},
	{
		"titolo": "Consigli dei giocatori esperti",
		"testo": "[b]Mobilità prima di tutto[/b]: Lanciarampino, Vagabonda, Acrobata, Illusionista e Cavaliere arrivano dove servono prima che l'avversario si difenda.\n[b]Avanza il Leader[/b] all'inizio e [b]occupa il centro[/b]: dal centro si raggiunge tutto.\n[b]Invadi la metà avversaria[/b] con due o tre pezzi: chi deve difendersi non attacca.\n[b]Combinazioni[/b]: Visir e Guardia Reale, Manipolatrice e Illusionista, Mastro Birraio e Nemesi.\n[b]Contromosse[/b]: il Carceriere spegne chi ha abilità attive, il Protettore ferma chi sposta i nemici.\n[b]Recluta anche per difesa[/b]: a volte conviene prendere la carta che servirebbe all'avversario.\n\nOra sei pronto: prova una [b]partita guidata[/b] contro il computer!",
		"pezzi": [[0, 0, 0, 2], [7, 0, 1, 0], [9, 0, -1, 1], [0, 1, 0, -2], [12, 1, 1, -2]],
		"obiettivo": "leggi",
	},
]

## crea lo stato di una lezione
static func stato_lezione(n: int):
	RG.prepara()
	var l: Dictionary = LEZIONI[n]
	var s = RG.Stato.new()
	s.occ.resize(RG.N)
	s.occ.fill(-1)
	s.carte = [[], []]
	# i Leader devono essere i pezzi 0 e 1
	var pezzi: Array = l["pezzi"].duplicate()
	pezzi.sort_custom(func(a, b): return (0 if a[0] == 0 else 1) * 10 + a[1] < (0 if b[0] == 0 else 1) * 10 + b[1])
	for p in pezzi:
		var c := RG.casella(int(p[2]), int(p[3]))
		s.pt.append(int(p[0])); s.po.append(int(p[1])); s.pc.append(c)
		s.occ[c] = s.pt.size() - 1
		var carta := int(p[0])
		if carta == D.CUCCIOLO:
			continue
		s.carte[int(p[1])].append(carta)
	s.turno = 0
	s.primo = 1
	s.n_turno = 2
	s.fase = l.get("fase", "azioni")
	s.mercato = l.get("mercato", []).duplicate()
	s.mazzo = [1, 2, 5, 6]
	s.reclute = 1
	s.storia = {}
	return s

# ============================================================================ regolamento
const REGOLE := [
	{
		"titolo": "Scopo del gioco e materiale",
		"carte": ["leader_b", "leader_n"],
		"testo": "Leaders è un duello per due giocatori di Hugo Frénoy, illustrato da Naïade (Studio H). Ogni primavera gli aspiranti sovrani reclutano quattro alleati e si sfidano: niente eserciti, niente sangue, vince il primo che cattura il rivale.\n\n[b]Scopo:[/b] formare una squadra di personaggi unici per sconfiggere il Leader avversario. Si vince [b]catturandolo[/b] (due propri personaggi adiacenti a lui) oppure facendo in modo che sia [b]circondato[/b] (nessuna casella libera intorno a lui).\n\n[b]Materiale:[/b] un tabellone esagonale di 37 caselle, 19 personaggi con le loro basi (2 Leader, 16 alleati di cui Eremita e Cucciolo su un'unica carta), 18 carte personaggio, 2 carte di riepilogo.\n\nIn questa versione il Bianco gioca dal basso e il Nero dall'alto.",
	},
	{
		"titolo": "Preparazione",
		"carte": ["dorso"],
		"testo": "1. Il tabellone sta tra i due giocatori.\n2. I personaggi stanno accanto al tabellone.\n3. Ogni giocatore mette il suo Leader sulla casella di partenza del suo lato (quella con il grande sole) e tiene davanti a sé la carta del suo Leader.\n4. Si mescolano le altre 16 carte personaggio in un mazzo coperto e se ne scoprono tre: sono le carte disponibili.\n5. Ognuno può tenere davanti a sé una carta di riepilogo.\n6. Si sceglie a caso il primo giocatore.\n\n[b]Nota:[/b] nel gioco fisico la base di ogni personaggio ha un lato nero, rivolto verso il proprietario, e un lato bianco, rivolto verso l'avversario. Qui i personaggi del Bianco hanno la base e il bordo chiari, quelli del Nero scuri.",
	},
	{
		"titolo": "Il turno: fase azioni",
		"carte": ["cavaliere", "acrobata"],
		"testo": "Il turno è fatto di due fasi: prima la [b]fase azioni[/b], poi la [b]fase di reclutamento[/b]. Poi tocca all'avversario, e così via fino alla fine della partita.\n\n[b]Fase azioni:[/b] ogni tuo personaggio può fare [b]al massimo una azione[/b], a scelta tra:\n- [b]muoversi[/b] in una casella adiacente libera;\n- [b]usare la sua abilità attiva[/b], se ne ha una.\n\nScegli tu l'ordine; puoi fermarti quando vuoi e non sei obbligato a far agire tutti. Quando hai finito (o tutti hanno agito) passi al reclutamento.\n\n[b]Suggerimento del regolamento:[/b] dopo l'azione di un personaggio si ruota la sua carta, per ricordare chi ha già agito; qui la carta si scurisce. All'inizio del tuo turno tutte le carte tornano disponibili.\n\nI personaggi appena reclutati agiscono dal turno successivo.",
	},
	{
		"titolo": "Il turno: fase di reclutamento",
		"carte": ["rampino", "arciera", "birraio"],
		"testo": "[b]Salta questa fase se hai già cinque carte personaggio[/b] (il Leader conta).\n\n1. Scegli una delle tre carte disponibili e mettila davanti a te. Prendi il personaggio corrispondente e mettilo su una [b]casella di reclutamento libera del tuo lato[/b] (quelle con il cerchio dorato).\n2. Scopri una nuova carta dal mazzo, così le carte disponibili sono sempre tre.\n3. Se sei il [b]secondo giocatore[/b], nel tuo [b]primo turno[/b] ripeti la fase di reclutamento una seconda volta: compensa lo svantaggio di giocare per secondo.\n\n[b]Esempio del regolamento:[/b] Kahina gioca per prima, muove il Leader di una casella e recluta il Lanciarampino. Arthur muove il suo Leader e recluta l'Arciera; essendo il secondo giocatore al primo turno recluta subito anche il Mastro Birraio.\n\n[b]In questa versione:[/b] se tutte le tue caselle dorate sono occupate non puoi reclutare in quel turno; Eremita e Cucciolo richiedono due caselle dorate libere.",
	},
	{
		"titolo": "Fine della partita",
		"carte": ["assassino", "arciera"],
		"testo": "Dopo l'azione di un personaggio o dopo un reclutamento, la partita finisce [b]immediatamente[/b] se un Leader è:\n\n[b]CATTURATO:[/b] due personaggi nemici sono adiacenti al Leader (anche il Leader avversario conta come personaggio). L'Assassino cattura da solo; l'Arciera aiuta da due caselle in linea retta; il Cucciolo non aiuta.\n\n[b]CIRCONDATO:[/b] tutte le caselle adiacenti al Leader sono occupate da personaggi, nemici o alleati. Ai bordi e negli angoli le caselle vicine sono meno: attenzione!\n\n[b]Divieto:[/b] nel tuo turno non puoi mai far catturare o circondare il tuo stesso Leader. Le azioni e i reclutamenti che lo farebbero non sono permessi.\n\n[b]Regola di questa versione:[/b] se la stessa posizione si ripete tre volte, o dopo 120 turni senza vincitori, la partita è patta (i giocatori dei tornei hanno proposto regole contro i «muri» che rendono il Leader imprendibile: costruirne uno è considerato antisportivo).",
	},
	{
		"titolo": "Parole chiave",
		"carte": ["illusionista", "manipolatrice"],
		"testo": "[b]Personaggi:[/b] alleati e nemici, Leader compresi.\n[b]Nemici:[/b] i personaggi dell'avversario, compreso il suo Leader.\n[b]Alleati:[/b] i tuoi personaggi, compreso il tuo Leader.\n[b]Adiacente:[/b] una casella che tocca un lato della casella del personaggio (al massimo sei).\n[b]Linea retta:[/b] una fila di caselle in una delle sei direzioni.\n[b]Visibile:[/b] un personaggio è visibile da un altro se sono in linea retta [b]e[/b] tra loro non c'è nessun altro personaggio.\n[b]Movimento:[/b] qualsiasi effetto che fa cambiare casella a un personaggio è un movimento, sia la sua azione sia l'abilità di un altro personaggio.\n\nLe icone delle carte: [b]rossa[/b] = abilità attiva (si usa al posto del movimento), [b]blu[/b] = abilità passiva (funziona sempre), [b]verde[/b] = abilità speciale.",
	},
	{
		"titolo": "Abilità attive (1)",
		"carte": ["acrobata", "cavaliere", "bruto", "guardia"],
		"testo": "[b]ACROBATA:[/b] salta in linea retta sopra un personaggio adiacente e atterra nella casella subito dopo, che deve essere libera. Può saltare due volte di seguito (anche in un'altra direzione).\n\n[b]CAVALIERE:[/b] si muove di due caselle in linea retta. La casella in mezzo deve essere libera: è un movimento, non un salto.\n\n[b]BRUTO:[/b] entra nella casella di un nemico adiacente e lo spinge in una delle tre caselle dall'altra parte (opposte al Bruto), a tua scelta. La casella di arrivo del nemico deve essere libera.\n\n[b]GUARDIA REALE:[/b] da qualsiasi casella va in una casella libera adiacente al tuo Leader. Poi può muoversi di un'altra casella.",
	},
	{
		"titolo": "Abilità attive (2)",
		"carte": ["illusionista", "rampino", "manipolatrice", "vagabonda", "birraio"],
		"testo": "[b]ILLUSIONISTA:[/b] scambia di posto con un personaggio (alleato o nemico) non adiacente e visibile in linea retta.\n\n[b]LANCIARAMPINO:[/b] si muove in linea retta fino a un personaggio visibile, fermandosi accanto a lui, [b]oppure[/b] lo trascina finché non gli arriva accanto.\n\n[b]MANIPOLATRICE:[/b] sposta di una casella un nemico non adiacente, visibile in linea retta.\n\n[b]VAGABONDA:[/b] va in una casella qualsiasi che non sia adiacente a un nemico.\n\n[b]MASTRO BIRRAIO:[/b] sposta di una casella un alleato adiacente. L'alleato spostato non consuma la sua azione.",
	},
	{
		"titolo": "Abilità passive",
		"carte": ["arciera", "assassino", "carceriere", "protettore", "visir"],
		"testo": "[b]ARCIERA:[/b] può trovarsi a due caselle in linea retta dal Leader avversario e aiutare a catturarlo, anche se il Leader non è visibile. Però non aiuta a catturarlo quando gli è adiacente.\n\n[b]ASSASSINO:[/b] cattura il Leader avversario quando gli è adiacente, senza bisogno di un secondo alleato.\n\n[b]CARCERIERE:[/b] i nemici adiacenti con un'abilità attiva non possono usarla. Non interrompe un'abilità già iniziata: se l'Acrobata salta una volta e finisce accanto al Carceriere, può comunque fare il secondo salto.\n\n[b]PROTETTORE:[/b] le abilità nemiche non possono spostare il Protettore né gli alleati adiacenti a lui.\n\n[b]VISIR:[/b] durante la sua azione il tuo Leader può muoversi di una casella in più.",
	},
	{
		"titolo": "Abilità speciali",
		"carte": ["nemesi", "eremita"],
		"testo": "[b]EREMITA E CUCCIOLO:[/b] quando li recluti prendi sia l'Eremita sia il Cucciolo e mettili ognuno su una casella di reclutamento libera (non per forza vicine). Contano come una sola carta nel reclutamento. Nella fase azioni puoi muovere l'Eremita, il Cucciolo o tutti e due, uno dopo l'altro. Il Cucciolo non aiuta a catturare il Leader avversario.\n\n[b]NEMESI:[/b] non può fare azioni nella sua fase azioni. Durante il tuo turno o quello dell'avversario, dopo ogni azione che muove il Leader avversario (di una o più caselle), la Nemesi [b]deve[/b] muoversi di due caselle. Non può allontanarsi e tornare nella casella di partenza. Se non può muoversi di due caselle si muove di una; se non può nemmeno così, resta ferma.\nPuò muoversi più volte in un turno, se azioni diverse muovono il Leader avversario (per esempio la sua azione, poi l'Illusionista). Qualunque sia la distanza percorsa dal Leader (per esempio con il Visir) la Nemesi si muove una volta sola, subito dopo l'azione che l'ha attivata. Decide il proprietario della Nemesi.",
	},
	{
		"titolo": "Modalità Esperto",
		"carte": ["vagabonda", "nemesi"],
		"testo": "È la modalità definitiva di Leaders: tutti i personaggi sono disponibili fin dall'inizio, e la vittoria va a tattica e strategia.\n\nSi prepara il gioco come al solito, ma invece di fare il mazzo si scoprono [b]tutte le carte[/b] con i loro personaggi. La fase azioni non cambia. Nella fase di reclutamento scegli [b]qualsiasi personaggio disponibile[/b].\n\n[b]Fase di bando:[/b] prima del primo turno del primo giocatore, cominciando da lui, ognuno bandisce un personaggio disponibile: carta e personaggio tornano nella scatola e non si possono reclutare in questa partita.\n\nQuando [b]entrambi[/b] i giocatori hanno tre personaggi (il Leader conta) si fa un secondo e ultimo bando, sempre cominciando dal primo giocatore.\n\n[b]Esempio del regolamento:[/b] Kahina bandisce l'Acrobata, Arthur l'Assassino. Dopo qualche turno, con tre personaggi a testa, Kahina bandisce l'Illusionista e Arthur la Nemesi.",
	},
	{
		"titolo": "Chiarimenti di questa versione",
		"carte": ["rampino", "bruto"],
		"testo": "Dove il regolamento non scende nei dettagli, il gioco applica queste scelte (fedeli al testo delle carte):\n- [b]Movimenti con passaggi[/b] (Cavaliere, Guardia Reale, Leader con il Visir, Nemesi): ogni casella attraversata deve essere libera.\n- [b]Lanciarampino[/b]: il bersaglio deve essere non adiacente; se tra loro c'è una sola casella vuota, «vai» e «trascina» finiscono nella stessa casella ma muovono personaggi diversi. Non può trascinare un nemico protetto dal Protettore, ma può lanciarsi fino a lui.\n- [b]Illusionista[/b]: non può scambiarsi con un nemico protetto dal Protettore.\n- [b]Mastro Birraio[/b]: può spostare anche il Leader o la Nemesi alleati; se sposta il Leader, la Nemesi avversaria si muove.\n- [b]Nemesi[/b]: se ha più scelte, evita di circondare il proprio Leader quando può. Se la mossa della Nemesi cattura o circonda il Leader avversario, vince il suo proprietario.\n- [b]Reclutamento[/b]: un personaggio piazzato accanto al Leader avversario può catturarlo subito; non puoi piazzare personaggi che facciano circondare il tuo Leader.",
	},
	{
		"titolo": "Strategia",
		"carte": ["rampino", "vagabonda", "visir", "guardia"],
		"testo": "Consigli raccolti dai giocatori esperti (Board Game Arena) e dalle recensioni:\n- [b]Mobilità[/b]: i personaggi che si spostano lontano (Lanciarampino, Vagabonda, Acrobata, Illusionista, Cavaliere) controllano il tabellone e minacciano il Leader prima che l'avversario si difenda. Due di loro insieme sono difficilissimi da fermare. Nemesi e Assassino sono più lenti e vanno preparati.\n- [b]Apertura[/b]: per il primo giocatore una delle mosse migliori è avanzare il Leader.\n- [b]Centro[/b]: i pezzi al centro hanno più scelte di movimento e di attacco.\n- [b]Invasione[/b]: porta in fretta due o tre personaggi nella metà avversaria: chi deve difendersi non riesce ad attaccare.\n- [b]Difesa[/b]: proteggi il Leader, ma non chiuderlo: un Leader circondato dai propri alleati perde. Evita gli angoli e i bordi.\n- [b]Sinergie[/b]: Visir e Guardia Reale, Manipolatrice e Illusionista, Mastro Birraio e Nemesi.\n- [b]Modalità Esperto[/b]: bandisci il personaggio che servirebbe di più all'avversario e pensa al reclutamento come a una partita nella partita.",
	},
]

# ============================================================================ consigli in partita
static func spiega_fase(s, g: int, umano: bool) -> String:
	var chi: String = "Tu" if umano else D.COLORE_GIOCATORE[g]
	match s.fase:
		"bando":
			return "Fase di bando: tocca una carta tra le disponibili per toglierla dal gioco. Bandisci il personaggio che servirebbe di più all'avversario."
		"azioni":
			var liberi := 0
			for i in s.pt.size():
				if s.po[i] == g and s.pc[i] >= 0 and s.pt[i] != D.NEMESI and not ((s.agito >> i) & 1):
					liberi += 1
			if liberi == 0:
				return "Tutti i tuoi personaggi hanno agito: tocca «Fine azioni» per passare al reclutamento."
			return "Fase azioni: tocca un tuo personaggio (sul tabellone o la sua carta). Verde = muoversi di una casella, oro = abilità. Ogni personaggio agisce una volta; quando hai finito tocca «Fine azioni»."
		"recluta":
			if s.reclute >= 2:
				return "Sei il secondo giocatore: in questo primo turno recluti due personaggi. Tocca una carta disponibile, poi una casella dorata del tuo lato."
			return "Reclutamento: tocca una carta disponibile, poi una casella dorata libera del tuo lato."
		"nemesi":
			return "Il Leader avversario si è mosso: la tua Nemesi deve muoversi di due caselle. Tocca una casella viola."
	return ""

static func spiega_pezzo(tipo: int, imprigionato: bool) -> String:
	var t := ""
	match tipo:
		D.LEADER: t = "Il Leader si muove di una casella."
		D.ACROBATA: t = "Caselle dorate: dove atterra saltando. Dopo il primo salto puoi saltare ancora o toccare «Termina qui»."
		D.BIRRAIO: t = "Tocca un alleato adiacente (in rosso), poi la casella in cui spostarlo."
		D.CAVALIERE: t = "Caselle dorate: due caselle in linea retta."
		D.BRUTO: t = "Tocca il nemico adiacente da spingere (in rosso), poi la casella in cui finisce."
		D.GUARDIA: t = "Caselle dorate: accanto al tuo Leader. Poi puoi fare un altro passo o toccare «Termina qui»."
		D.ILLUSIONISTA: t = "Tocca il personaggio (in rosso) con cui scambiarti di posto."
		D.RAMPINO: t = "Tocca il personaggio visibile (in rosso), poi scegli se andare fino a lui o trascinarlo a te."
		D.MANIPOLATRICE: t = "Tocca il nemico da spostare (in rosso), poi la sua nuova casella."
		D.VAGABONDA: t = "Caselle dorate: tutte quelle non adiacenti a un nemico."
		D.EREMITA, D.CUCCIOLO: t = "Si muove di una casella."
		_: t = "Si muove di una casella (la sua abilità è passiva)."
	if imprigionato and D.CATEGORIA[tipo] == 0:
		t += " È accanto a un Carceriere nemico: niente abilità in questo turno."
	return t
