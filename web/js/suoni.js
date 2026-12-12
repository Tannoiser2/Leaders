// Piccoli suoni sintetici (niente file audio): passi sul marmo, colpi, reclutamenti, vittoria.
let ctx = null;
export function sbloccaAudio() {
  try {
    if (!ctx) ctx = new (window.AudioContext || window.webkitAudioContext)();
    if (ctx.state === 'suspended') ctx.resume();
  } catch (e) { /* ok */ }
}
function nota(freq, da, durata, tipo = 'sine', vol = 0.14) {
  if (!ctx) return;
  const o = ctx.createOscillator();
  const g = ctx.createGain();
  o.type = tipo;
  o.frequency.value = freq;
  const t = ctx.currentTime + da;
  g.gain.setValueAtTime(0, t);
  g.gain.linearRampToValueAtTime(vol, t + 0.015);
  g.gain.exponentialRampToValueAtTime(0.001, t + durata);
  o.connect(g); g.connect(ctx.destination);
  o.start(t); o.stop(t + durata + 0.05);
}
function rumore(da, durata, vol = 0.2, filtro = 900) {
  if (!ctx) return;
  const n = Math.floor(ctx.sampleRate * durata);
  const buf = ctx.createBuffer(1, n, ctx.sampleRate);
  const d = buf.getChannelData(0);
  for (let i = 0; i < n; i++) d[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / n, 3);
  const src = ctx.createBufferSource();
  src.buffer = buf;
  const f = ctx.createBiquadFilter();
  f.type = 'lowpass';
  f.frequency.value = filtro;
  const g = ctx.createGain();
  g.gain.value = vol;
  src.connect(f); f.connect(g); g.connect(ctx.destination);
  src.start(ctx.currentTime + da);
}
const SUONI = {
  tocca: () => nota(880, 0, 0.06, 'triangle', 0.06),
  passo: () => { rumore(0, 0.09, 0.22, 1400); nota(220, 0, 0.08, 'sine', 0.05); },
  abilita: () => { nota(523, 0, 0.12, 'triangle', 0.08); nota(784, 0.07, 0.2, 'triangle', 0.08); },
  spinta: () => { rumore(0, 0.18, 0.3, 500); nota(110, 0, 0.2, 'sawtooth', 0.05); },
  recluta: () => { nota(392, 0, 0.15, 'sine', 0.1); nota(523, 0.1, 0.15, 'sine', 0.1); nota(659, 0.2, 0.3, 'sine', 0.1); },
  turno: () => { nota(660, 0, 0.12, 'sine', 0.09); nota(990, 0.12, 0.22, 'sine', 0.09); },
  pericolo: () => { nota(300, 0, 0.18, 'square', 0.04); nota(250, 0.2, 0.25, 'square', 0.04); },
  vittoria: () => { [523, 659, 784, 1046].forEach((f, i) => nota(f, i * 0.14, 0.5, 'triangle', 0.11)); },
  sconfitta: () => { [392, 330, 262].forEach((f, i) => nota(f, i * 0.2, 0.6, 'sine', 0.1)); },
};
export function suona(n) { try { sbloccaAudio(); SUONI[n]?.(); } catch (e) { /* ok */ } }
