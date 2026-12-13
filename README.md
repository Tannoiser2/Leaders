# Leaders — versione digitale

Versione digitale in Godot 4.7 di **Leaders** (Hugo Frénoy, illustrazioni di Naïade, Studio H, 2025):
un duello per due in cui ogni giocatore recluta quattro alleati dai poteri unici e cerca di catturare
(o circondare) il Leader avversario.

Si gioca nel browser: <https://tannoiser2.github.io/Leaders/> (e nella ludoteca).

## Cosa c'è

- **Regole complete** del gioco base e della **modalità Esperto** (tutte le carte disponibili, due fasi di bando).
- **Tabellone 3D** con la grafica originale e le **miniature scolpite** di Stefano: 17 con la colorazione
  fatta con Meshy (`tools/importa_meshy.py`: alleggerite a 30.000 facce, colori ravvivati, stessa altezza del
  modello .stl), Bruto, Leader Nera e Nemesi dipinti dalle immagini scontornate (`tools/colora_miniature.py`);
  la base è chiara per il Bianco e scura per il Nero. Le pedine restano ferme con il loro orientamento. C'è anche la **vista 2D** dall'alto.
  Mouse: trascina = sposta, tasto destro = ruota/inclina, rotella = zoom.
  iPad: un dito sposta, due dita zoom, rotazione (nel verso delle dita) e inclinazione.
- **Avversario del computer** (Facile, Normale, Esperto): esplora le sequenze di azioni del turno in ogni ordine,
  valuta la posizione e scarta le mosse che lasciano all'avversario una vittoria immediata. Usa i consigli
  dei giocatori esperti (mobilità, centro, invasione della metà avversaria, sinergie, contromosse).
- **Partita online** (link da mandare all'avversario) e **TV e telefoni** (QR code per Bianco e Nero:
  il tabellone sulla TV, le mosse dal telefono), con Firebase (progetto comune della ludoteca, radice `leaders`).
- **Salvataggio** automatico della partita (sul dispositivo e su Firebase) e ripresa dal menu.
- **Tutorial passo passo** in 15 lezioni interattive, **partita guidata** con spiegazioni e consigli a ogni decisione,
  **regolamento** completo in italiano (13 pagine, con chiarimenti e strategia), **replay finale** continuo.
- **Carte tradotte in italiano** sulla grafica originale (anche le due carte di riepilogo).

## Struttura

- `scripts/regole.gd` motore delle regole (stato, azioni legali, esecuzione, fine partita)
- `scripts/ia.gd` giocatore artificiale
- `scripts/main.gd` interfaccia (menu, tavolo, online, tutorial, regolamento, replay)
- `scripts/mappa3d.gd`, `scripts/mappa2d.gd` il tabellone; `scripts/tocco_mappa.gd` i gesti con le dita
- `scripts/guida.gd` lezioni del tutorial, pagine del regolamento, consigli
- `web/` pagina del gioco, ponte JavaScript con Firebase, pagina dei telefoni
- `tools/prepara_grafica.py` ricava tabellone, carte italiane e segnalini dal modulo TTS e le miniature dal file .stl
  (`python3 tools/prepara_grafica.py <modulo estratto> LEADERS.stl`)
- `tools/costruisci_web.sh` esportazione web; `tools/controlla_glifi.py` controllo dei caratteri dei font
- `tests/` partite automatiche (`sim.gd`), controllo delle lezioni (`lezioni.gd`)

## Pubblicazione

Il workflow `Pubblica` parte solo a mano (Actions → Pubblica → Run workflow) oppure con un commit che
contiene `[pubblica]` nel messaggio. Alla ludoteca privata su Cloudflare pensa il repository della ludoteca.

## Prove

    godot --headless --path . --script res://tests/sim.gd -- 4 1 0     # 4 partite IA contro IA, livello normale
    godot --headless --path . --script res://tests/lezioni.gd          # ogni lezione del tutorial si può completare
    python3 tools/controlla_glifi.py
