#!/usr/bin/env python3
"""Importa le miniature colorate con Meshy (GLB pesanti, texture 4K) nel gioco.

Per ogni figura: riduce i triangoli conservando la texture, mette la base a quota 0 e al centro, la porta
all'altezza della miniatura stampata (stessa scala delle altre), rende i colori più brillanti e salva la
texture a 1024 px. Uso: python3 tools/importa_meshy.py <cartella dei GLB di Meshy>
"""
import os, sys, glob, tempfile, shutil
import numpy as np, trimesh, pymeshlab
from PIL import Image, ImageEnhance

QUI = os.path.dirname(os.path.abspath(__file__))
MOD = os.path.join(QUI, '..', 'assets', 'modelli')
SRC = sys.argv[1]
FACCE = 30000
TEX = 1024

NOMI = {
    'Acrobata': 'acrobata', 'Arciera': 'arciera', 'Artiglio': 'rampino', 'Chainbound_Jailer': 'carceriere',
    'Cucciolo': 'cucciolo', 'Dwarf_Warrior': 'leader_b', 'Emberfur_Elder': 'eremita', 'Guardia_Reale': 'guardia',
    'Illusionista': 'illusionista', 'Mane_of_Mischief': 'cavaliere', 'Manipolatrice': 'manipolatrice',
    'Mastro_Birraio': 'birraio', 'Protettore': 'protettore', 'Raminga': 'vagabonda',
    'The_Silent_Assassin': 'assassino', 'Visir_Ascendant': 'visir',
    'COLOSSO': 'bruto', 'Crowned_Commander': 'leader_n', 'Infernal_Warden': 'nemesi',
}


def altezza_stampata(nome):
    """altezza della stessa figura ricavata dal file .stl (già in scala di tabellone)"""
    p = os.path.join(MOD, nome + '.glb')
    if not os.path.exists(p):
        return 1.5
    s = trimesh.load(p)
    m = list(s.geometry.values())[0] if hasattr(s, 'geometry') else s
    return float(m.extents[1])


def brillante(img):
    img = img.convert('RGB')
    img = ImageEnhance.Color(img).enhance(1.45)        # colori più saturi
    img = ImageEnhance.Brightness(img).enhance(1.12)   # un po' più luminosi
    img = ImageEnhance.Contrast(img).enhance(1.08)
    return img


def importa(f, nome):
    sc = trimesh.load(f)
    m = list(sc.geometry.values())[0]
    tex = m.visual.material.baseColorTexture
    tmp = tempfile.mkdtemp()
    # passa da OBJ con texture per la riduzione che conserva le coordinate UV
    obj = os.path.join(tmp, 'm.obj')
    trimesh.Trimesh(m.vertices, m.faces, visual=trimesh.visual.TextureVisuals(uv=m.visual.uv, image=tex), process=False).export(obj)
    ms = pymeshlab.MeshSet()
    ms.load_new_mesh(obj)
    # i vertici doppi lungo le cuciture della texture vanno uniti, altrimenti la riduzione apre fessure (i «fori»)
    ms.meshing_merge_close_vertices(threshold=pymeshlab.PercentageValue(0.001))
    for _ in range(4):
        ms.meshing_decimation_quadric_edge_collapse_with_texture(targetfacenum=FACCE, qualitythr=0.3, preserveboundary=True,
                                                                 boundaryweight=0.5, optimalplacement=True, extratcoordw=0.5)
        if ms.current_mesh().face_number() <= FACCE * 1.15:
            break
    out = os.path.join(tmp, 'r.obj')
    ms.save_current_mesh(out)
    r = trimesh.load(out, process=False)
    if isinstance(r, trimesh.Scene):
        r = list(r.geometry.values())[0]
    # base a quota 0, centrata sulla fetta più bassa; stessa altezza della miniatura stampata
    y0 = r.bounds[0][1]
    h = r.extents[1]
    basso = r.vertices[r.vertices[:, 1] < y0 + h * 0.03]
    cx = (basso[:, 0].min() + basso[:, 0].max()) / 2
    cz = (basso[:, 2].min() + basso[:, 2].max()) / 2
    r.apply_translation([-cx, -y0, -cz])
    r.apply_scale(altezza_stampata(nome) / h)
    img = brillante(tex).resize((TEX, TEX), Image.LANCZOS)
    # JPEG dentro il GLB: molto più leggero del PNG per il gioco web
    import io
    buf = io.BytesIO()
    img.save(buf, 'JPEG', quality=86)
    buf.seek(0)
    img = Image.open(buf)
    mat = trimesh.visual.material.PBRMaterial(baseColorTexture=img, metallicFactor=0.0, roughnessFactor=0.75)
    r.visual = trimesh.visual.TextureVisuals(uv=r.visual.uv, material=mat)
    _ = r.vertex_normals
    r.export(os.path.join(MOD, nome + '.glb'), include_normals=True)
    shutil.rmtree(tmp, ignore_errors=True)
    print(nome, len(r.faces), r.extents.round(2), os.path.getsize(os.path.join(MOD, nome + '.glb')) // 1024, 'kB')


for f in sorted(glob.glob(os.path.join(SRC, '*.glb'))):
    base = os.path.basename(f)
    chiave = next((k for k in NOMI if 'Meshy_AI_' + k + '_' in base), None)
    if chiave:
        importa(f, NOMI[chiave])
    else:
        print('non riconosciuto:', f)
