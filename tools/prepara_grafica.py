#!/usr/bin/env python3
"""Prepara la grafica di Leaders dal modulo TTS estratto (cartella con Mods/...).

Uso: python3 tools/prepara_grafica.py <cartella del modulo estratto> [file .3mf delle miniature]

Produce in assets/:
  img/tabellone.webp        il tabellone esagonale ritagliato dal tavolo del modulo
  img/pedine/<id>_<b|n>.webp i segnalini rotondi di ogni personaggio (bianco / nero)
  img/carte/<id>.webp       le carte personaggio tradotte in italiano sulla grafica originale
  img/carte/dorso.webp      il dorso delle carte
  img/riepilogo_1.webp, riepilogo_2.webp  le carte di riepilogo tradotte
  img/copertina.webp        l'illustrazione della scatola (per avvio, menu e ludoteca)
  modelli/*.glb             le tre miniature scolpite (Leader bianco, Leader nero, Bruto)
"""
import json
import os
import re
import sys

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

Image.MAX_IMAGE_PIXELS = None
QUI = os.path.dirname(os.path.abspath(__file__))
RADICE = os.path.dirname(QUI)
ASSETS = os.path.join(RADICE, 'assets')
FONT = os.path.join(ASSETS, 'font')
SORG = sys.argv[1] if len(sys.argv) > 1 else '/home/claude/src'
MF3 = sys.argv[2] if len(sys.argv) > 2 else ''


def img(chiave):
    d = os.path.join(SORG, 'Mods', 'Images')
    for f in os.listdir(d):
        if chiave in f:
            return os.path.join(d, f)
    raise FileNotFoundError(chiave)


def chiave(url):
    return re.sub(r'[^A-Za-z0-9]', '', url)[-20:]


# ----------------------------------------------------------------------------- nomi
# nome inglese del modulo -> identificativo usato nel gioco
NOMI = {
    'Leader': 'leader', 'Acrobat': 'acrobata', 'Brewmaster': 'birraio', 'Rider': 'cavaliere',
    'Bruiser': 'bruto', 'Royal Guard': 'guardia', 'Illusionist': 'illusionista',
    'Claw Launcher': 'rampino', 'Manipulator': 'manipolatrice', 'Wanderer': 'vagabonda',
    'Archer': 'arciera', 'Assassin': 'assassino', 'Jailer': 'carceriere', 'Protector': 'protettore',
    'Vizier': 'visir', 'Nemesis': 'nemesi', 'Hermit': 'eremita', 'Cub': 'cucciolo',
    'Hermit & Cub': 'eremita',
}

# ordine delle carte nel foglio 9x2 del modulo
FOGLIO = ['acrobata', 'birraio', 'cavaliere', 'bruto', 'guardia', 'illusionista', 'rampino',
          'manipolatrice', 'vagabonda', 'arciera', 'assassino', 'carceriere', 'protettore', 'visir',
          'nemesi', 'eremita', 'leader_b', 'leader_n']

# testi italiani delle carte: tra {graffe} le parole evidenziate col colore della carta
TITOLI = {
    'acrobata': 'ACROBATA', 'birraio': 'MASTRO BIRRAIO', 'cavaliere': 'CAVALIERE', 'bruto': 'BRUTO',
    'guardia': 'GUARDIA REALE', 'illusionista': 'ILLUSIONISTA', 'rampino': 'LANCIARAMPINO',
    'manipolatrice': 'MANIPOLATRICE', 'vagabonda': 'VAGABONDA', 'arciera': 'ARCIERA',
    'assassino': 'ASSASSINO', 'carceriere': 'CARCERIERE', 'protettore': 'PROTETTORE', 'visir': 'VISIR',
    'nemesi': 'NEMESI', 'eremita': 'EREMITA E CUCCIOLO', 'leader_b': 'LEADER', 'leader_n': 'LEADER',
}
TESTI = {
    'acrobata': 'Salta in {linea retta} oltre un personaggio {adiacente}. {PUÒ} saltare {due volte} di seguito.',
    'birraio': 'Sposta di {una casella} un {alleato adiacente}.',
    'cavaliere': 'Si muove di {due caselle} in {linea retta}.',
    'bruto': 'Entra nella casella di un {nemico adiacente} e lo {spinge} in una delle tre caselle {opposte}, a tua scelta.',
    'guardia': 'Va in una {casella adiacente} al tuo {Leader}. {POI PUÒ} muoversi di {un\'altra casella}.',
    'illusionista': '{Scambia} di posto con un personaggio {visibile}, {non adiacente}, in {linea retta}.',
    'rampino': 'Si muove in {linea retta} fino a un personaggio {visibile}, {OPPURE lo trascina} finché non gli è {adiacente}.',
    'manipolatrice': 'Sposta di {una casella} un {nemico non adiacente}, {visibile} in {linea retta}.',
    'vagabonda': 'Va in una casella qualsiasi {non adiacente} a un {nemico}.',
    'arciera': 'Aiuta a {catturare} il {Leader} avversario da {due caselle} in {linea retta}, anche se {non è visibile}. Non aiuta a {catturare} se è {adiacente}.',
    'assassino': '{Cattura} il {Leader} avversario anche {senza l\'aiuto} di un {alleato}.',
    'carceriere': 'I {nemici adiacenti} non possono usare la loro {abilità attiva}.',
    'protettore': 'Le {abilità nemiche} non possono spostare il Protettore né gli {alleati adiacenti}.',
    'visir': 'Il tuo {Leader PUÒ} muoversi di {una casella in più} durante la sua azione.',
    'nemesi': 'Non agisce nella sua {fase azioni}. Se il {Leader} avversario si muove, la Nemesi {DEVE} muoversi di {due caselle} e finire in una casella {nuova}.',
    'eremita': 'Recluti sia l\'Eremita sia il Cucciolo. Puoi muovere {l\'uno}, {l\'altro} o {entrambi}, uno dopo l\'altro. Il Cucciolo non aiuta a {catturare} il {Leader} avversario.',
}
ROSSO = (250, 160, 135)
BLU = (151, 219, 235)
VERDE = (194, 228, 148)
BIANCO = (252, 249, 241)
COLORE = {n: ROSSO for n in FOGLIO[:9]}
COLORE.update({n: BLU for n in FOGLIO[9:14]})
COLORE.update({'nemesi': VERDE, 'eremita': VERDE})


def font(nome, dim):
    return ImageFont.truetype(os.path.join(FONT, nome), dim)


def cancella(im_bgr, x0, y0, x1, y1, soglia=118):
    """Toglie il testo chiaro o colorato da un riquadro scuro, ricostruendo lo sfondo."""
    zona = im_bgr[y0:y1, x0:x1]
    hsv = cv2.cvtColor(zona, cv2.COLOR_BGR2HSV)
    lum = zona.max(axis=2)
    sat = hsv[:, :, 1]
    m = ((lum > soglia) | ((sat > 90) & (lum > 85))).astype(np.uint8) * 255
    m = cv2.dilate(m, np.ones((5, 5), np.uint8), iterations=2)
    pulita = cv2.inpaint(zona, m, 7, cv2.INPAINT_TELEA)
    im_bgr[y0:y1, x0:x1] = pulita


def parole(testo):
    """Divide il testo in parole; ogni parola è una lista di pezzi (testo, evidenziato).
    La punteggiatura attaccata a una parola evidenziata resta attaccata (e bianca)."""
    out = [[]]
    ev = False
    for ch in testo:
        if ch == '{':
            ev = True
        elif ch == '}':
            ev = False
        elif ch == ' ':
            if out[-1]:
                out.append([])
        else:
            if out[-1] and out[-1][-1][1] == ev:
                out[-1][-1] = (out[-1][-1][0] + ch, ev)
            else:
                out[-1].append((ch, ev))
    return [w for w in out if w]


def scrivi_testo(d, testo, box, colore_ev, dim_max=46, dim_min=30):
    """Scrive il testo centrato nel riquadro, andando a capo; rimpicciolisce se non ci sta."""
    x0, y0, x1, y1 = box
    ws = parole(testo)
    for dim in range(dim_max, dim_min - 1, -2):
        f = font('BarlowSemiCondensed-SemiBold.ttf', dim)
        sp = d.textlength(' ', font=f)
        righe = [[]]
        larg = 0
        for w in ws:
            lw = sum(d.textlength(t, font=f) for t, _ in w)
            if righe[-1] and larg + sp + lw > (x1 - x0):
                righe.append([])
                larg = 0
            larg += (sp if righe[-1] else 0) + lw
            righe[-1].append((w, lw))
        alt = dim * 1.22
        if len(righe) * alt <= (y1 - y0):
            break
    y = y0 + ((y1 - y0) - len(righe) * alt) / 2
    for r in righe:
        tot = sum(p[1] for p in r) + sp * (len(r) - 1)
        x = x0 + ((x1 - x0) - tot) / 2
        for w, lw in r:
            for t, ev in w:
                d.text((x + 2, y + 3), t, font=f, fill=(0, 0, 0))
                d.text((x, y), t, font=f, fill=colore_ev if ev else BIANCO)
                x += d.textlength(t, font=f)
            x += sp
        y += alt


def scrivi_titolo(d, testo, box, dim=64):
    x0, y0, x1, y1 = box
    while dim > 30:
        f = font('Federo-Regular.ttf', dim)
        l = d.textlength(testo, font=f)
        if l <= (x1 - x0):
            break
        dim -= 2
    b = d.textbbox((0, 0), testo, font=f)
    x = x0 + ((x1 - x0) - (b[2] - b[0])) / 2 - b[0]
    y = y0 + ((y1 - y0) - (b[3] - b[1])) / 2 - b[1]
    d.text((x + 2, y + 3), testo, font=f, fill=(0, 0, 0))
    d.text((x, y), testo, font=f, fill=BIANCO)


def carte(j):
    deck = None
    for o in j['ObjectStates']:
        if o['Name'] == 'Deck':
            deck = list(o['CustomDeck'].values())[0]
    foglio = cv2.imread(img(chiave(deck['FaceURL'])))
    H, W = foglio.shape[:2]
    cw, ch = W / 9, H / 2
    os.makedirs(os.path.join(ASSETS, 'img', 'carte'), exist_ok=True)
    for i, nome in enumerate(FOGLIO):
        r, c = divmod(i, 9)
        carta = foglio[int(r * ch):int((r + 1) * ch), int(c * cw):int((c + 1) * cw)].copy()
        carta = cv2.resize(carta, (872, 1598))
        leader = nome.startswith('leader')
        if leader:
            cancella(carta, 170, 1400, 702, 1496)
        else:
            cancella(carta, 165, 1078, 707, 1176)
            cancella(carta, 52, 1205, 820, 1500)
        pil = Image.fromarray(cv2.cvtColor(carta, cv2.COLOR_BGR2RGB))
        d = ImageDraw.Draw(pil)
        if leader:
            scrivi_titolo(d, TITOLI[nome], (180, 1405, 692, 1491))
        else:
            scrivi_titolo(d, TITOLI[nome], (175, 1082, 697, 1172))
            scrivi_testo(d, TESTI[nome], (78, 1212, 794, 1492), COLORE[nome])
        pil = pil.resize((600, 1100), Image.LANCZOS)
        pil.save(os.path.join(ASSETS, 'img', 'carte', nome + '.webp'), quality=90)
    dorso = Image.open(img(chiave(deck['BackURL']))).convert('RGB').resize((600, 1100), Image.LANCZOS)
    dorso.save(os.path.join(ASSETS, 'img', 'carte', 'dorso.webp'), quality=88)


def pedine(j):
    os.makedirs(os.path.join(ASSETS, 'img', 'pedine'), exist_ok=True)
    for o in j['ObjectStates']:
        nick = o.get('Nickname', '')
        if o['Name'] == 'Custom_Model_Bag':
            col = 'b' if 'White' in nick else 'n'
            for t in o['ContainedObjects']:
                salva_pedina(t, NOMI[t['Nickname']], col)
        elif o['Name'] == 'Custom_Tile' and nick.startswith('Leader'):
            salva_pedina(o, 'leader', 'b' if 'White' in nick else 'n')


def salva_pedina(o, nome, col):
    a = Image.open(img(chiave(o['CustomImage']['ImageURL']))).convert('RGBA').resize((256, 256), Image.LANCZOS)
    a.save(os.path.join(ASSETS, 'img', 'pedine', f'{nome}_{col}.webp'), quality=92)


def tabellone(j):
    t = Image.open(img(chiave(j['TableURL']))).convert('RGB')
    # l'esagono del tabellone sta al centro del tavolo (5000x2954)
    box = (1590, 430, 3410, 2518)
    b = t.crop(box)
    b = b.resize((int(b.width * 0.9), int(b.height * 0.9)), Image.LANCZOS).convert('RGBA')
    # fuori dall'esagono trasparente (centro 819,930.6; raggio ai vertici 913, vertici in alto e in basso)
    import math
    cx, cy, R = 819, 930.6, 913
    pts = [(cx + R * math.sin(math.radians(60 * k)), cy - R * math.cos(math.radians(60 * k))) for k in range(6)]
    m = Image.new('L', b.size, 0)
    ImageDraw.Draw(m).polygon(pts, fill=255)
    b.putalpha(m)
    b.save(os.path.join(ASSETS, 'img', 'tabellone.webp'), quality=90)
    print('tabellone', b.size, 'ritaglio', box)
    # un pezzo di pietra del tavolo per lo sfondo
    s = t.crop((3550, 900, 4950, 2100)).resize((700, 600), Image.LANCZOS)
    s.save(os.path.join(ASSETS, 'img', 'pietra.webp'), quality=80)


def riepiloghi(j):
    """Ricompone in italiano le due carte di riepilogo: cancella i testi e li riscrive accanto alle icone."""
    url = None
    for o in j['ObjectStates']:
        if o['Name'] == 'CardCustom':
            url = list(o['CustomDeck'].values())[0]
    righe1 = [
        ('ACROBATA', 'Salta in {linea retta} oltre un personaggio {adiacente}. {PUÒ} saltare {due volte}.'),
        ('CAVALIERE', 'Si muove di {due caselle} in {linea retta}.'),
        ('BRUTO', 'Entra nella casella di un {nemico adiacente} e lo {spinge} in una delle tre caselle {opposte}.'),
        ('GUARDIA REALE', 'Va {accanto al tuo Leader}. {POI PUÒ} muoversi di {un\'altra casella}.'),
        ('ILLUSIONISTA', '{Scambia} di posto con un personaggio {visibile}, {non adiacente}, in {linea retta}.'),
        ('LANCIARAMPINO', 'Va in {linea retta} fino a un personaggio {visibile}, {OPPURE lo trascina} accanto a sé.'),
        ('MANIPOLATRICE', 'Sposta di {una casella} un {nemico non adiacente}, {visibile} in {linea retta}.'),
        ('VAGABONDA', 'Va in una casella qualsiasi {non adiacente} a un {nemico}.'),
        ('MASTRO BIRRAIO', 'Sposta di {una casella} un {alleato adiacente}.'),
    ]
    righe2 = [
        ('ARCIERA', 'Aiuta a {catturare} il {Leader} da {due caselle} in {linea retta}, anche se {non è visibile}. Non aiuta se è {adiacente}.'),
        ('ASSASSINO', '{Cattura} il {Leader} avversario anche {senza l\'aiuto} di un {alleato}.'),
        ('CARCERIERE', 'I {nemici adiacenti} non possono usare la loro {abilità attiva}.'),
        ('PROTETTORE', 'Le {abilità nemiche} non possono spostare il Protettore né gli {alleati adiacenti}.'),
        ('VISIR', 'Il tuo {Leader PUÒ} muoversi di {una casella in più} durante la sua azione.'),
        ('NEMESI', 'Non agisce nella {fase azioni}. Se il {Leader} avversario si muove, {DEVE} muoversi di {due caselle}.'),
        ('EREMITA E CUCCIOLO', 'Recluti {entrambi}. Muovi {l\'uno}, {l\'altro} o {entrambi}. Il Cucciolo non aiuta a {catturare}.'),
    ]
    colori2 = [BLU] * 5 + [VERDE] * 2
    for n, (u, righe, colori) in enumerate([(url['FaceURL'], righe1, [ROSSO] * 9), (url['BackURL'], righe2, colori2)], 1):
        c = cv2.imread(img(chiave(u)))
        c = cv2.resize(c, (874, 1604))
        h = c.shape[0]
        # zona dei testi: a destra delle icone
        cancella(c, 205, 110, 838, 1500, soglia=105)
        pil = Image.fromarray(cv2.cvtColor(c, cv2.COLOR_BGR2RGB))
        d = ImageDraw.Draw(pil)
        alto, basso = 120, 1490
        passo = (basso - alto) / len(righe)
        # posizioni delle icone del modulo (centri), per allineare i testi
        for i, (tit, testo) in enumerate(righe):
            y0 = alto + i * passo
            ftit = font('BarlowSemiCondensed-Bold.ttf', 34)
            lt = d.textlength(tit, font=ftit)
            d.rectangle((215, y0 + 8, 215 + lt + 16, y0 + 50), fill=tuple(int(v * 0.85) for v in colori[i]))
            d.text((223, y0 + 9), tit, font=ftit, fill=(18, 16, 14))
            scrivi_testo(d, testo, (215, y0 + 54, 830, y0 + passo - 6), colori[i], dim_max=32, dim_min=24)
        pil.resize((520, 954), Image.LANCZOS).save(os.path.join(ASSETS, 'img', f'riepilogo_{n}.webp'), quality=88)


def copertina():
    pdf = None
    d = os.path.join(SORG, 'Mods', 'PDF')
    for f in os.listdir(d):
        pdf = os.path.join(d, f)
    os.system(f'pdftoppm -r 220 -f 1 -l 1 -png "{pdf}" /tmp/leaders_cop')
    p = [f for f in os.listdir('/tmp') if f.startswith('leaders_cop')][0]
    a = Image.open('/tmp/' + p).convert('RGB')
    w, h = a.size
    # pagina 1: in alto illustrazione e logo; a sinistra la sagoma alta del Leader
    larga = a.crop((int(w * 0.02), int(h * 0.018), int(w * 0.98), int(h * 0.527)))
    larga.save(os.path.join(ASSETS, 'img', 'copertina.webp'), quality=88)
    alta = a.crop((int(w * 0.02), int(h * 0.018), int(w * 0.47), int(h * 0.985)))
    alta.save(os.path.join(ASSETS, 'img', 'copertina_alta.webp'), quality=86)
    os.makedirs(os.path.join(RADICE, 'ludoteca'), exist_ok=True)
    larga.resize((640, int(640 * larga.height / larga.width)), Image.LANCZOS).save(os.path.join(RADICE, 'ludoteca', 'copertina.webp'), quality=86)
    q = a.crop((int(w * 0.05), int(h * 0.04), int(w * 0.05) + int(w * 0.42), int(h * 0.04) + int(w * 0.42)))
    q.resize((256, 256), Image.LANCZOS).save(os.path.join(RADICE, 'icon.png'))


# le 19 miniature del file LEADERS.stl, nell'ordine in cui stanno sul piatto (per righe, da sinistra)
ORDINE_STL = ['cavaliere', 'carceriere', 'illusionista', 'assassino', 'rampino', 'arciera', 'acrobata', 'guardia',
              'eremita', 'cucciolo', 'bruto', 'manipolatrice', 'birraio', 'leader_b', 'leader_n', 'visir',
              'vagabonda', 'protettore', 'nemesi']
MM_PER_UNITA = 41.0   # la base di una miniatura (38 mm) occupa una casella del tabellone 3D


def modelli():
    """Miniature: dal file .stl con tutte le figure (o dal vecchio .3mf con tre) ai GLB del gioco."""
    if not MF3:
        return
    import trimesh
    import fast_simplification
    m = trimesh.load(MF3)
    if MF3.lower().endswith('.stl'):
        parti = [p for p in m.split(only_watertight=False) if len(p.faces) > 3000]
        parti = sorted(parti, key=lambda p: (round(p.bounds[0][1] / 50), p.bounds[0][0]))
        figure = dict(zip(ORDINE_STL, parti))
        # i frammenti piccoli (punte, fili, piume) vanno con la figura più vicina
        piccoli = [p for p in m.split(only_watertight=False) if 200 < len(p.faces) <= 3000]
        for p in piccoli:
            c = p.bounds.mean(0)
            nome = min(figure, key=lambda n: np.linalg.norm(figure[n].bounds.mean(0)[:2] - c[:2]))
            b = figure[nome].bounds
            if all(b[0][k] - 3 <= c[k] <= b[1][k] + 3 for k in range(3)):
                figure[nome] = trimesh.util.concatenate([figure[nome], p])
    else:
        nomi = {'1': 'leader_b', '5': 'leader_n', '3': 'bruto'}
        figure = {}
        for k, g in m.geometry.items():
            if str(k) in nomi:
                pz = sorted(g.split(only_watertight=False), key=lambda p: len(p.faces), reverse=True)
                figure[nomi[str(k)]] = trimesh.util.concatenate([p for p in pz if len(p.faces) > 200])
    os.makedirs(os.path.join(ASSETS, 'modelli'), exist_ok=True)
    for nome, fig in figure.items():
        obiettivo = 26000
        rid = max(0.0, 1.0 - obiettivo / len(fig.faces))
        v, f = fast_simplification.simplify(fig.vertices.astype(np.float32), fig.faces.astype(np.int32), target_reduction=rid)
        t = trimesh.Trimesh(v, f, process=True)
        # Z in alto nello slicer -> Y in alto in Godot (la figura guarda verso +Z)
        t.apply_transform(trimesh.transformations.rotation_matrix(-np.pi / 2, [1, 0, 0]))
        # centro della base: la fetta più bassa della figura
        y0 = t.bounds[0][1]
        basso = t.vertices[t.vertices[:, 1] < y0 + 1.5]
        cx = (basso[:, 0].min() + basso[:, 0].max()) / 2
        cz = (basso[:, 2].min() + basso[:, 2].max()) / 2
        t.apply_translation([-cx, -y0, -cz])
        t.apply_scale(1.0 / MM_PER_UNITA)
        trimesh.smoothing.filter_taubin(t, iterations=3)
        t.fix_normals()
        _ = t.vertex_normals
        t.export(os.path.join(ASSETS, 'modelli', nome + '.glb'), include_normals=True)
        print(nome, len(t.faces), t.extents.round(2))


if __name__ == '__main__':
    j = json.load(open(os.path.join(SORG, 'Mods', 'Workshop', [f for f in os.listdir(os.path.join(SORG, 'Mods', 'Workshop')) if f.endswith('.json')][0])))
    pedine(j)
    tabellone(j)
    carte(j)
    riepiloghi(j)
    copertina()
    modelli()
    print('Fatto')
