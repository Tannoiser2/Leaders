// Il telefono del giocatore (modalità TV e telefoni): si entra con il QR code del proprio colore,
// si vede il tabellone, si scelgono i personaggi toccando le carte o il tabellone, si recluta e si bandisce.
// La TV (il gioco Godot) tiene la partita: il telefono riceve lo stato e le mosse possibili e manda la mossa scelta.
import { creaRete, RADICE } from './rete.js';
import { suona, sbloccaAudio } from './suoni.js';

const q = new URLSearchParams(location.search);
const app = document.getElementById('app');
const COLORE = ['Bianco', 'Nero'];
const ID = ['leader', 'acrobata', 'birraio', 'cavaliere', 'bruto', 'guardia', 'illusionista', 'rampino', 'manipolatrice',
  'vagabonda', 'arciera', 'assassino', 'carceriere', 'protettore', 'visir', 'nemesi', 'eremita', 'cucciolo'];
const NOME = ['Leader', 'Acrobata', 'Mastro Birraio', 'Cavaliere', 'Bruto', 'Guardia Reale', 'Illusionista', 'Lanciarampino',
  'Manipolatrice', 'Vagabonda', 'Arciera', 'Assassino', 'Carceriere', 'Protettore', 'Visir', 'Nemesi', 'Eremita e Cucciolo', 'Cucciolo'];
const LATO = 139.32, CX = 819, CY = 930.6;

let rete = null;
let codice = (q.get('s') || '').toUpperCase().slice(0, 4);
let posto = q.has('p') ? Number(q.get('p')) : 0;
let nome = carica('leaders_nome');
let errore = '';
let entrato = false;
let dati = null;          // ultimo stato ricevuto dalla TV
let versione = -1;
let sel = -1;             // pezzo scelto
let prefisso = [];
let selCarta = -1;
let reclK = [];
let zoom = '';
let inviato = false;
let stacca = [];

function carica(k) { try { return localStorage.getItem(k) || ''; } catch (e) { return ''; } }
function salva(k, v) { try { localStorage.setItem(k, v); } catch (e) { /* ok */ } }
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

// ---------------------------------------------------------------- geometria del tabellone
const CELLE = [];
for (let qq = -3; qq <= 3; qq++) for (let r = Math.max(-3, -3 - qq); r <= Math.min(3, 3 - qq); r++) CELLE.push([qq, r]);
function centro(c) { const [qq, r] = CELLE[c]; return [CX + 1.5 * LATO * qq, CY + Math.sqrt(3) * LATO * (r + qq / 2)]; }

function cartaImg(tipo, g) {
  if (tipo === 0) return `img/carte/leader_${g === 0 ? 'b' : 'n'}.webp`;
  if (tipo === 17) tipo = 16;
  return `img/carte/${ID[tipo]}.webp`;
}

// ---------------------------------------------------------------- ingresso
function disegnaIngresso() {
  app.innerHTML = `
  <div class="ingresso">
    <div class="logo">LEADERS</div>
    <div class="colori">
      ${[0, 1].map((g) => `<button class="colore ${g === posto ? 'scelto' : ''}" data-g="${g}"><div class="disco" style="background:${g === 0 ? '#f2ebd9' : '#2a2530'}"></div>${COLORE[g]}</button>`).join('')}
    </div>
    <input id="nome" class="campo" maxlength="14" placeholder="Il tuo nome" value="${esc(nome)}" autocomplete="off">
    <input id="codice" class="campo" maxlength="4" placeholder="CODICE" value="${esc(codice)}" autocomplete="off" autocapitalize="characters" style="letter-spacing:8px">
    <button id="entra" class="bottone rosso" style="font-size:24px;padding:12px 40px">ENTRA</button>
    <div class="errore">${esc(errore)}</div>
    <div class="piccolo">Il tabellone si vede sulla TV; qui scegli le tue mosse.</div>
  </div>`;
  app.querySelectorAll('.colore').forEach((b) => b.addEventListener('click', () => { posto = Number(b.dataset.g); disegnaIngresso(); }));
  document.getElementById('nome').addEventListener('input', (e) => { nome = e.target.value; });
  document.getElementById('codice').addEventListener('input', (e) => { codice = e.target.value.toUpperCase(); });
  document.getElementById('entra').addEventListener('click', entra);
}

async function entra() {
  sbloccaAudio();
  nome = (nome || '').trim().slice(0, 14);
  codice = (codice || '').trim().toUpperCase();
  if (!nome) { errore = 'Scrivi il tuo nome.'; return disegnaIngresso(); }
  if (codice.length !== 4) { errore = 'Scrivi il codice di 4 lettere che vedi sulla TV.'; return disegnaIngresso(); }
  errore = '';
  salva('leaders_nome', nome);
  try {
    if (!rete) { rete = creaRete(); await rete.init(); }
    const host = await rete.get(`${RADICE}/${codice}/host`);
    if (!host) throw new Error('Stanza non trovata: controlla il codice.');
    const s = await rete.get(`${RADICE}/${codice}/seats/${posto}`);
    if (s && s.uid && s.uid !== rete.uid) throw new Error(`Il ${COLORE[posto]} è già preso da ${s.name}: scegli l'altro colore.`);
    await rete.set(`${RADICE}/${codice}/seats/${posto}`, { uid: rete.uid, name: nome });
    rete.set(`${RADICE}/${codice}/members/${rete.uid}`, true).catch(() => {});
    entrato = true;
    for (const f of stacca) f();
    stacca = [rete.on(`${RADICE}/${codice}/game`, (v) => { if (v && v.d) ricevi(v.d); })];
    disegna();
  } catch (e) {
    errore = String(e?.message || e);
    disegnaIngresso();
  }
}

function ricevi(testo) {
  if (q.has('debug')) console.log('ricevo', String(testo).slice(0, 80));
  let d;
  try { d = JSON.parse(testo); } catch (e) { return; }
  if (!d) return;
  const chiave = d.fase + ':' + d.v;
  if (d.fase === 'gioco' && chiave === versione) return;
  const prima = dati && dati.fase === 'gioco' ? attore(dati) : -1;
  dati = d;
  versione = chiave;
  inviato = false;
  sel = -1; prefisso = []; selCarta = -1; reclK = [];
  if (d.fase === 'gioco') {
    const io = mioColore();
    if (io >= 0 && attore(d) === io && prima !== io) { suona('turno'); try { navigator.vibrate?.(120); } catch (e) { /* ok */ } }
  }
  disegna();
}

function mioColore() {
  if (!dati || !dati.gp) return -1;
  for (let g = 0; g < dati.gp.length; g++) if (dati.gp[g].tipo === 'telefono' && Number(dati.gp[g].slot) === posto) return g;
  return -1;
}
function attore(d) { return d.att ?? -1; }

// ---------------------------------------------------------------- comandi possibili e clic
function comandi() { return (dati && dati.C) || []; }
function azioniSel() {
  return comandi().filter((c) => c.t === 'azione' && c.p === sel && c.k.length >= prefisso.length && prefisso.every((x, i) => String(c.k[i]) === String(x)));
}
function evidenziate() {
  const ev = {};
  if (!dati || mioColore() < 0 || attore(dati) !== mioColore()) return ev;
  const S = dati.S;
  if (S.fase === 'azioni' && sel >= 0) {
    const n = prefisso.length;
    for (const a of azioniSel()) {
      if (a.k.length <= n || typeof a.k[n] === 'string') continue;
      const c = a.k[n];
      let col = a.a ? '#ffc24d' : '#73e09e';
      if (occupante(c) >= 0 && occupante(c) !== sel) col = '#ff7366';
      if (!ev[c] || ev[c] === '#73e09e') ev[c] = col;
    }
  } else if (S.fase === 'recluta' && selCarta >= 0) {
    for (const r of comandi()) {
      if (r.t !== 'recluta' || r.c !== selCarta) continue;
      if (reclK.every((x, i) => r.k[i] === x) && r.k.length > reclK.length) ev[r.k[reclK.length]] = '#ffd259';
    }
  } else if (S.fase === 'nemesi') {
    for (const r of comandi()) if (r.t === 'nemesi') ev[r.k[0]] = '#c785ff';
  }
  return ev;
}
function occupante(c) { const S = dati.S; for (let i = 0; i < S.pc.length; i++) if (S.pc[i] === c) return i; return -1; }

function manda(cmd) {
  if (inviato) return;
  inviato = true;
  const c = { ...cmd };
  delete c.a;
  rete.push(`${RADICE}/${codice}/acts`, { s: posto, k: 'c', v: JSON.stringify(c) }).catch(() => { inviato = false; });
  suona('tocca');
  sel = -1; prefisso = []; selCarta = -1; reclK = [];
  disegna();
}

function tocca(c) {
  if (!dati || inviato) return;
  const io = mioColore();
  if (io < 0 || attore(dati) !== io) return;
  const S = dati.S;
  const ev = evidenziate();
  if (S.fase === 'azioni') {
    if (sel >= 0 && ev[c]) { prefisso.push(c); return avanza(); }
    const j = occupante(c);
    if (j >= 0 && S.po[j] === io && comandi().some((a) => a.t === 'azione' && a.p === j)) { sel = j; prefisso = []; suona('tocca'); }
    else { sel = -1; prefisso = []; }
    return disegna();
  }
  if (S.fase === 'recluta' && selCarta >= 0 && ev[c]) {
    reclK.push(c);
    const r = comandi().find((x) => x.t === 'recluta' && x.c === selCarta && x.k.length === reclK.length && reclK.every((y, i) => x.k[i] === y));
    if (r) return manda(r);
    return disegna();
  }
  if (S.fase === 'nemesi' && ev[c]) return manda({ t: 'nemesi', k: [c] });
}

function avanza() {
  const cand = azioniSel();
  const complete = cand.filter((a) => a.k.length === prefisso.length);
  const lunghe = cand.filter((a) => a.k.length > prefisso.length);
  if (!lunghe.length && complete.length) return manda(complete[0]);
  if (!cand.length) prefisso = [];
  disegna();
}

function toccaCartaMia(tipo) {
  const io = mioColore();
  const S = dati.S;
  if (attore(dati) === io && S.fase === 'azioni') {
    const tr = [];
    for (let i = 0; i < S.pt.length; i++) if (S.po[i] === io && S.pc[i] >= 0 && (S.pt[i] === tipo || (tipo === 16 && S.pt[i] === 17))) tr.push(i);
    const usabili = tr.filter((i) => comandi().some((a) => a.t === 'azione' && a.p === i));
    if (!usabili.length) { zoom = cartaImg(tipo, io); return disegna(); }
    let j = usabili[0];
    if (usabili.length > 1 && sel === usabili[0]) j = usabili[1];
    if (sel === j) { zoom = cartaImg(tipo, io); return disegna(); }
    sel = j; prefisso = [];
    return disegna();
  }
  zoom = cartaImg(tipo, io);
  disegna();
}

function toccaMercato(c) {
  const S = dati.S;
  const io = mioColore();
  if (attore(dati) !== io) { zoom = cartaImg(c, 0); return disegna(); }
  if (S.fase === 'bando' || S.fase === 'recluta') {
    if (selCarta === c) { zoom = cartaImg(c, 0); return disegna(); }
    if (S.fase === 'recluta' && !comandi().some((r) => r.t === 'recluta' && r.c === c)) return disegna();
    selCarta = c; reclK = [];
    suona('tocca');
  }
  disegna();
}

// ---------------------------------------------------------------- disegno
function svgTabellone() {
  const S = dati.S;
  const io = mioColore();
  const capo = io === 1;
  const ev = evidenziate();
  let s = `<svg viewBox="0 0 1638 1879" preserveAspectRatio="xMidYMid meet"><g ${capo ? `transform="rotate(180 ${CX} ${CY})"` : ''}>`;
  s += `<image href="img/tabellone.webp" x="0" y="0" width="1638" height="1879"/>`;
  for (const c in ev) {
    const [x, y] = centro(Number(c));
    s += `<circle cx="${x}" cy="${y}" r="${LATO * 0.62}" fill="${ev[c]}" fill-opacity=".28" stroke="${ev[c]}" stroke-width="10"/>`;
  }
  for (let i = 0; i < S.pc.length; i++) {
    if (S.pc[i] < 0) continue;
    const [x, y] = centro(S.pc[i]);
    const g = S.po[i];
    const r = LATO * 0.6;
    const agito = S.fase === 'azioni' && S.turno === g && ((S.agito >> i) & 1);
    s += `<g transform="translate(${x} ${y})${capo ? ' rotate(180)' : ''}">`;
    s += `<image href="img/pedine/${ID[S.pt[i]]}_${g === 0 ? 'b' : 'n'}.webp" x="${-r}" y="${-r}" width="${2 * r}" height="${2 * r}"${agito ? ' opacity=".45"' : ''}/>`;
    s += `<circle r="${r}" fill="none" stroke="${g === 0 ? '#f5eed9' : '#1d1a20'}" stroke-width="8"/><circle r="${r + 5}" fill="none" stroke="#dbb055" stroke-width="4"/>`;
    if (i === sel) s += `<circle r="${r + 16}" fill="none" stroke="#fff" stroke-width="8"/>`;
    s += '</g>';
  }
  for (let c = 0; c < CELLE.length; c++) {
    const [x, y] = centro(c);
    s += `<circle class="cella" data-c="${c}" cx="${x}" cy="${y}" r="${LATO * 0.8}" fill="transparent"/>`;
  }
  s += '</g></svg>';
  return s;
}

function testoInfo() {
  const S = dati.S;
  const io = mioColore();
  if (S.fase === 'fine') return `<b>${esc(S.motivo)}</b>`;
  if (io < 0) return 'Questo telefono non ha un colore in questa partita: guarda la TV.';
  const att = attore(dati);
  if (att !== io) {
    const altro = dati.gp[att];
    return `Tocca al ${COLORE[att]}${altro ? ' (' + esc(altro.nome) + ')' : ''}. ${esc((dati.log || []).slice(-1)[0] || '')}`;
  }
  if (inviato) return 'Mossa inviata...';
  if (S.fase === 'bando') return selCarta >= 0 ? `Bandire <b>${NOME[selCarta]}</b>? Conferma in basso.` : '<b>Bando</b>: tocca il personaggio da togliere dal gioco.';
  if (S.fase === 'recluta') return selCarta >= 0 ? `<b>${NOME[selCarta]}</b>: tocca una casella dorata del tuo lato.` : '<b>Reclutamento</b>: tocca una carta disponibile.';
  if (S.fase === 'nemesi') return '<b>Nemesi</b>: il Leader avversario si è mosso. Tocca una casella viola.';
  if (sel >= 0) return `<b>${NOME[S.pt[sel]]}</b>: verde = muoversi, oro = abilità, rosso = bersaglio.`;
  return '<b>Fase azioni</b>: tocca un tuo personaggio (sul tabellone o la sua carta).';
}

function disegna() {
  if (!entrato) return disegnaIngresso();
  if (!dati || dati.fase !== 'gioco') {
    app.innerHTML = `<header><div class="disco" style="background:${posto === 0 ? '#f2ebd9' : '#2a2530'}"></div><div class="chi">${COLORE[posto]}: ${esc(nome)}</div></header>
      <div class="attesa"><div class="logo" style="font-size:54px">LEADERS</div><div>Sei il <b>${COLORE[posto]}</b> nella stanza ${esc(codice)}.<br>Aspetta che sulla TV inizi la partita.</div></div>`;
    return;
  }
  const S = dati.S;
  const io = mioColore();
  const mio = io >= 0 && attore(dati) === io && S.fase !== 'fine';
  let stato = mio ? 'Tocca a te!' : (S.fase === 'fine' ? 'Partita finita' : 'Attendi');
  let h = `<header><div class="disco" style="background:${io === 1 ? '#2a2530' : '#f2ebd9'}"></div><div class="chi">${io >= 0 ? COLORE[io] : 'Spettatore'}: ${esc(nome)}</div><div class="stato">${stato}</div></header>`;
  h += `<div class="tabellone">${svgTabellone()}</div>`;
  h += `<div class="info">${testoInfo()}</div>`;
  // le mie carte: sono i comandi
  if (io >= 0) {
    h += '<div class="carte">';
    for (const t of S.carte[io]) {
      let spenta = false;
      if (S.fase === 'azioni' && S.turno === io && t !== 15) {
        spenta = true;
        for (let i = 0; i < S.pt.length; i++) if (S.po[i] === io && S.pc[i] >= 0 && (S.pt[i] === t || (t === 16 && S.pt[i] === 17)) && comandi().some((a) => a.t === 'azione' && a.p === i)) spenta = false;
      }
      let scelta = false;
      for (let i = 0; i < S.pt.length; i++) if (i === sel && (S.pt[i] === t || (t === 16 && S.pt[i] === 17))) scelta = true;
      h += `<img data-t="${t}" class="mia ${spenta ? 'spenta' : ''} ${scelta ? 'scelta' : ''}" src="${cartaImg(t, io)}" alt="${NOME[t]}">`;
    }
    h += '</div>';
  }
  // pulsanti
  const bott = [];
  if (mio && S.fase === 'azioni' && !inviato) {
    const n = prefisso.length;
    const viste = new Set();
    for (const a of azioniSel()) if (a.k.length > n && typeof a.k[n] === 'string' && !viste.has(a.k[n])) {
      viste.add(a.k[n]);
      bott.push([a.k[n] === 'vai' ? 'Vai fino a lui' : 'Trascinalo a te', 'rosso', `s:${a.k[n]}`]);
    }
    if (prefisso.length && azioniSel().some((a) => a.k.length === prefisso.length)) bott.push(['Termina qui', 'rosso', 'termina']);
    bott.push(['Fine azioni', 'verde', 'fine']);
  }
  if (mio && S.fase === 'bando' && selCarta >= 0) bott.push([`Bandisci ${NOME[selCarta]}`, 'rosso', 'bandisci']);
  if (bott.length) h += `<div class="azioni">${bott.map((b) => `<button class="bottone ${b[1]}" data-b="${b[2]}">${b[0]}</button>`).join('')}</div>`;
  // carte disponibili
  if ((S.fase === 'recluta' || S.fase === 'bando') && S.mercato.length && !(S.fase === 'recluta' && selCarta >= 0)) {
    const tit = S.fase === 'bando' ? 'Personaggi da bandire' : (mio ? 'Tocca la carta da reclutare' : 'Carte disponibili');
    h += `<div class="mercato ${S.mercato.length > 4 ? 'molte' : ''}"><div class="tit">${tit}</div>${S.mercato.map((c) => `<img data-m="${c}" class="${c === selCarta ? 'scelta' : ''}" src="${cartaImg(c, 0)}" alt="${NOME[c]}">`).join('')}</div>`;
  }
  if (zoom) h += `<div class="zoom"><img src="${zoom}" alt=""></div>`;
  app.innerHTML = h;
  app.querySelectorAll('.cella').forEach((e) => e.addEventListener('click', () => tocca(Number(e.dataset.c))));
  app.querySelectorAll('img.mia').forEach((e) => e.addEventListener('click', () => toccaCartaMia(Number(e.dataset.t))));
  app.querySelectorAll('[data-m]').forEach((e) => e.addEventListener('click', () => toccaMercato(Number(e.dataset.m))));
  app.querySelectorAll('[data-b]').forEach((e) => e.addEventListener('click', () => {
    const b = e.dataset.b;
    if (b === 'fine') return manda({ t: 'fine' });
    if (b === 'termina') { const a = azioniSel().find((x) => x.k.length === prefisso.length); if (a) manda(a); return; }
    if (b === 'bandisci') return manda({ t: 'bandisci', c: selCarta });
    if (b.startsWith('s:')) { prefisso.push(b.slice(2)); avanza(); }
  }));
  app.querySelector('.zoom')?.addEventListener('click', () => { zoom = ''; disegna(); });
}

if (codice.length === 4 && nome) entra(); else disegnaIngresso();
