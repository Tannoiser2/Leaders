#!/usr/bin/env python3
"""Colora le miniature (GLB) con i colori delle illustrazioni delle carte.

Le miniature riprendono le pose delle illustrazioni: l'illustrazione ritagliata (sfondo tolto) si proietta
di fronte sulla figura. La sagoma della figura vista di fronte si sovrappone alla sagoma dell'illustrazione
cercando scala, spostamento ed eventuale specchio migliori. Il retro prende gli stessi colori un po' in ombra,
la base resta bronzo scuro.

Uso: python3 tools/colora_miniature.py <cartelle con le illustrazioni ritagliate, separate da virgola> [nomi...]
     (con più cartelle, per esempio due ritagli fatti con modelli diversi, per ogni figura si usa il migliore)
"""
import os, sys
import numpy as np, cv2, trimesh
from PIL import Image

QUI = os.path.dirname(os.path.abspath(__file__))
MOD = os.environ.get('MODELLI', os.path.join(QUI, '..', 'assets', 'modelli'))
ARTI = sys.argv[1].split(',')
NOMI = sys.argv[2:] or [f[:-4] for f in sorted(os.listdir(MOD)) if f.endswith('.glb')]
BASE = 0.135            # altezza della base stampata (unità del tabellone)
COL_BASE = np.array([62, 50, 38, 255])


def illustrazione(nome, art):
    src = {'cucciolo': 'eremita'}.get(nome, nome)
    im = np.array(Image.open(os.path.join(art, src + '.png')).convert('RGBA'))
    a = im[:, :, 3] > 40
    if src == 'eremita':
        # Eremita a sinistra, Cucciolo a destra: si taglia nella colonna più vuota tra il 45% e il 75%
        cols = a.sum(0)
        xs = np.where(cols > 0)[0]
        x0, x1 = xs.min(), xs.max()
        lo, hi = int(x0 + (x1 - x0) * 0.45), int(x0 + (x1 - x0) * 0.75)
        taglio = lo + int(np.argmin(cols[lo:hi]))
        if nome == 'cucciolo':
            a[:, :taglio] = False
        else:
            a[:, taglio:] = False
    # tiene i pezzi grandi (niente frammenti di cornice)
    n, lab, st, _ = cv2.connectedComponentsWithStats(a.astype(np.uint8), 8)
    if n > 1:
        tieni = np.zeros_like(a)
        mx = st[1:, cv2.CC_STAT_AREA].max()
        for k in range(1, n):
            if st[k, cv2.CC_STAT_AREA] > mx * 0.04:
                tieni |= lab == k
        a = tieni
    ys, xs = np.where(a)
    bbox = (xs.min(), ys.min(), xs.max(), ys.max())
    rgb = cv2.cvtColor(im[:, :, :3], cv2.COLOR_RGB2BGR)
    # fuori dalla sagoma: i colori del bordo, così le parti della figura che sporgono non prendono lo sfondo nero
    fuori = (~a).astype(np.uint8) * 255
    pic = cv2.resize(rgb, None, fx=0.5, fy=0.5)
    fm = cv2.resize(fuori, None, fx=0.5, fy=0.5, interpolation=cv2.INTER_NEAREST)
    pic = cv2.inpaint(pic, fm, 9, cv2.INPAINT_TELEA)
    pic = cv2.resize(pic, (rgb.shape[1], rgb.shape[0]))
    rgb = np.where(a[:, :, None], rgb, pic)
    rgb = cv2.GaussianBlur(rgb, (3, 3), 0)
    # colori più brillanti: più saturazione e un po' più di luce
    hsv = cv2.cvtColor(rgb, cv2.COLOR_BGR2HSV).astype(np.float32)
    hsv[:, :, 1] = np.clip(hsv[:, :, 1] * 1.5, 0, 255)
    hsv[:, :, 2] = np.clip(hsv[:, :, 2] * 1.12 + 6, 0, 255)
    rgb = cv2.cvtColor(hsv.astype(np.uint8), cv2.COLOR_HSV2BGR)
    return cv2.cvtColor(rgb, cv2.COLOR_BGR2RGB), a, bbox


def allinea(m, nome, art):
    v = m.vertices
    corpo = v[:, 1] > BASE
    img, mask, (bx0, by0, bx1, by1) = illustrazione(nome, art)
    x0, x1 = v[corpo, 0].min(), v[corpo, 0].max()
    y0, y1 = v[corpo, 1].min(), v[corpo, 1].max()
    H, Wd = mask.shape
    tri = v[m.faces]
    tri = tri[(tri[:, :, 1] > BASE).all(1)]
    k = 0.25
    mk = cv2.resize(mask.astype(np.uint8), (int(Wd * k) + 1, int(H * k) + 1), interpolation=cv2.INTER_NEAREST)

    def iou(par):
        sx, sy, tx, ty, spec = par
        u = (tri[:, :, 0] - x0) / (x1 - x0)
        if spec:
            u = 1 - u
        w = (y1 - tri[:, :, 1]) / (y1 - y0)
        X = bx0 + tx + u * (bx1 - bx0) * sx
        Y = by0 + ty + w * (by1 - by0) * sy
        sg = np.zeros_like(mk)
        cv2.fillPoly(sg, list((np.stack([X, Y], 2) * k).astype(np.int32)), 1)
        return (sg & mk).sum() / max(1, (sg | mk).sum())

    best = None
    for spec in (False, True):
        par = [1.0, 1.0, 0.0, 0.0, spec]
        val = iou(par)
        passo = [0.08, 0.08, (bx1 - bx0) * 0.06, (by1 - by0) * 0.06]
        for _ in range(4):
            migliorato = True
            while migliorato:
                migliorato = False
                for j in range(4):
                    for seg in (-1, 1):
                        q = par.copy()
                        q[j] += seg * passo[j]
                        vq = iou(q)
                        if vq > val + 1e-4:
                            par, val, migliorato = q, vq, True
            passo = [x / 2 for x in passo]
        if best is None or val > best[0]:
            best = (val, par)
    return best[0], best[1], img, (bx0, by0, bx1, by1), (x0, x1, y0, y1)


for nome in NOMI:
    p = os.path.join(MOD, nome + '.glb')
    if not os.path.exists(p):
        continue
    sc = trimesh.load(p)
    m = list(sc.geometry.values())[0] if hasattr(sc, 'geometry') else sc
    v = m.vertices
    corpo = v[:, 1] > BASE
    val, (sx, sy, tx, ty, spec), img, (bx0, by0, bx1, by1), (x0, x1, y0, y1) = max(
        (allinea(m, nome, art) for art in ARTI), key=lambda r: r[0])
    print(f'{nome}: sovrapposizione {val:.2f} scala {sx:.2f}x{sy:.2f} specchio {spec}')
    u = (v[:, 0] - x0) / (x1 - x0)
    if spec:
        u = 1 - u
    w = (y1 - v[:, 1]) / (y1 - y0)
    px = np.clip(bx0 + tx + u * (bx1 - bx0) * sx, 0, img.shape[1] - 1).astype(int)
    py = np.clip(by0 + ty + w * (by1 - by0) * sy, 0, img.shape[0] - 1).astype(int)
    col = np.concatenate([img[py, px], np.full((len(v), 1), 255)], 1).astype(np.uint8)
    dietro = m.vertex_normals[:, 2] < -0.3
    col[dietro, :3] = (col[dietro, :3] * 0.82).astype(np.uint8)
    col[~corpo] = COL_BASE
    m.visual = trimesh.visual.ColorVisuals(m, vertex_colors=col)
    m.export(p, include_normals=True)
