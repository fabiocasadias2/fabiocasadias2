"""Utilitários comuns do pipeline de modelos (Python 3 + numpy/trimesh/fast_simplification/scipy/PIL)."""
import os
import numpy as np
import trimesh

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
REF = os.path.join(ROOT, "referencias", "modelos")
CACHE = os.path.join(os.path.dirname(__file__), "_cache")
OUT = os.path.join(ROOT, "assets", "models", "player")
os.makedirs(CACHE, exist_ok=True)

# Qual arquivo é qual idade (descoberto renderizando — ver docs/HANDOFF.md seção [3]):
#  A = menino estilizado (cabeça grande, pose A, chuteiras, uniforme liso)  -> 15 anos
#  B = rapaz realista (pose em pé com o pé direito sobre a bola, braços ao lado do corpo) -> 18 anos
YOUNG_FILE = "meshy_a_37906a.glb"
ADULT_FILE = "meshy_b_a36ac5.glb"
YOUNG_HEIGHT = 1.68
ADULT_HEIGHT = 1.80


def load_raw(name):
    m = trimesh.load(os.path.join(REF, name), force="mesh", process=True)
    v = m.vertices.copy()
    # Os .glb olham para +Z; o contrato do jogo é frente = -Z  -> gira 180° em Y.
    v[:, 0] *= -1.0
    v[:, 2] *= -1.0
    return trimesh.Trimesh(v, m.faces.copy(), process=True)


def normalize(m, height, ground_ref=None):
    """Escala para `height` (topo da cabeça - sola), pés em Y=0 e centro XZ no meio da caixa."""
    v = m.vertices.copy()
    lo, hi = v.min(0), v.max(0)
    s = height / (hi[1] - lo[1])
    v = (v - np.array([(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2])) * s
    return trimesh.Trimesh(v, m.faces.copy(), process=True)


def decimate(v, f, target_tris, agg=7):
    import fast_simplification
    ratio = 1.0 - target_tris / max(1, len(f))
    ratio = min(max(ratio, 0.0), 0.999)
    v2, f2 = fast_simplification.simplify(v.astype(np.float32), f.astype(np.int32), ratio, agg=agg)
    return np.asarray(v2, np.float64), np.asarray(f2, np.int64)


def work_mesh(which, tris=150000):
    """Malha normalizada e decimada para trabalho (cache .npz)."""
    p = os.path.join(CACHE, f"work_{which}_{tris}.npz")
    if os.path.exists(p):
        d = np.load(p)
        return trimesh.Trimesh(d["v"], d["f"], process=False)
    name = YOUNG_FILE if which == "young" else ADULT_FILE
    h = YOUNG_HEIGHT if which == "young" else ADULT_HEIGHT
    m = normalize(load_raw(name), h)
    v, f = decimate(m.vertices, m.faces, tris)
    np.savez(p, v=v, f=f)
    return trimesh.Trimesh(v, f, process=False)


def render(v, f, view="front", size=700, grid=0.1, colors=None, bounds=None, labels=True):
    """Rasterizador simples (z-buffer por triângulo) para conferir malhas. Retorna PIL.Image RGB."""
    from PIL import Image
    v = np.asarray(v, np.float64)
    f = np.asarray(f)
    if view == "front":      # câmera em -Z olhando para +Z (vê a frente do personagem que olha -Z)
        P = np.c_[-v[:, 0], v[:, 1]]; d = -v[:, 2]
    elif view == "back":
        P = np.c_[v[:, 0], v[:, 1]]; d = v[:, 2]
    elif view == "side":     # câmera em +X (lado direito do personagem)
        P = np.c_[-v[:, 2], v[:, 1]]; d = v[:, 0]
    elif view == "left":
        P = np.c_[v[:, 2], v[:, 1]]; d = -v[:, 0]
    else:  # top
        P = np.c_[v[:, 0], v[:, 2]]; d = v[:, 1]
    if bounds is None:
        lo, hi = P.min(0), P.max(0)
    else:
        lo, hi = np.array(bounds[0], float), np.array(bounds[1], float)
    sc = (size - 40) / (hi - lo).max()
    Q = (P - lo) * sc + 20
    Q[:, 1] = size - Q[:, 1]
    img = np.zeros((size, size, 3), np.float32) + 0.12
    zb = np.full((size, size), -1e9)
    tri = Q[f]; dz = d[f]
    e1 = v[f[:, 1]] - v[f[:, 0]]; e2 = v[f[:, 2]] - v[f[:, 0]]
    n = np.cross(e1, e2); n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
    if view == "front": vd = np.c_[-n[:, 0], n[:, 1], -n[:, 2]]
    elif view == "back": vd = np.c_[n[:, 0], n[:, 1], n[:, 2]]
    elif view == "side": vd = np.c_[-n[:, 2], n[:, 1], n[:, 0]]
    elif view == "left": vd = np.c_[n[:, 2], n[:, 1], -n[:, 0]]
    else: vd = np.c_[n[:, 0], n[:, 2], n[:, 1]]
    L = np.array([0.35, 0.45, 0.82]); L /= np.linalg.norm(L)
    shade = np.clip(vd @ L, 0, 1) * 0.75 + 0.25
    if colors is None:
        fc = np.ones((len(f), 3)) * 0.85
    else:
        colors = np.asarray(colors, np.float32)
        fc = colors[f].mean(1) if len(colors) == len(v) else colors
    for i in range(len(f)):
        t = tri[i]
        x0, y0 = np.floor(t.min(0)).astype(int); x1, y1 = np.ceil(t.max(0)).astype(int)
        x0 = max(x0, 0); y0 = max(y0, 0); x1 = min(x1, size - 1); y1 = min(y1, size - 1)
        if x1 < x0 or y1 < y0:
            continue
        xs, ys = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        (ax, ay), (bx, by), (cx, cy) = t
        den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(den) < 1e-9:
            continue
        w0 = ((by - cy) * (xs - cx) + (cx - bx) * (ys - cy)) / den
        w1 = ((cy - ay) * (xs - cx) + (ax - cx) * (ys - cy)) / den
        w2 = 1 - w0 - w1
        msk = (w0 >= -1e-6) & (w1 >= -1e-6) & (w2 >= -1e-6)
        if not msk.any():
            continue
        z = w0 * dz[i, 0] + w1 * dz[i, 1] + w2 * dz[i, 2]
        yy = ys[msk].astype(int); xx = xs[msk].astype(int); zz = z[msk]
        upd = zz > zb[yy, xx]
        yy, xx, zz = yy[upd], xx[upd], zz[upd]
        zb[yy, xx] = zz
        img[yy, xx] = fc[i] * shade[i]
    if grid:
        # linhas de grade a cada `grid` metros (coordenadas do modelo)
        for g in np.arange(np.floor(lo[0] / grid) * grid, hi[0] + grid, grid):
            x = int((g - lo[0]) * sc + 20)
            if 0 <= x < size:
                img[:, x] = img[:, x] * 0.6 + np.array([0.0, 0.35, 0.6]) * 0.4
        for g in np.arange(np.floor(lo[1] / grid) * grid, hi[1] + grid, grid):
            y = int(size - ((g - lo[1]) * sc + 20))
            if 0 <= y < size:
                img[y, :] = img[y, :] * 0.6 + np.array([0.6, 0.2, 0.0]) * 0.4
    im = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8))
    if grid and labels:
        from PIL import ImageDraw
        dr = ImageDraw.Draw(im)
        for g in np.arange(np.floor(lo[0] / grid) * grid, hi[0] + grid, grid * 2):
            x = int((g - lo[0]) * sc + 20)
            dr.text((x + 2, 2), "%.2f" % (-g if view in ("front", "side") else g), fill=(90, 200, 255))
        for g in np.arange(np.floor(lo[1] / grid) * grid, hi[1] + grid, grid * 2):
            y = int(size - ((g - lo[1]) * sc + 20))
            dr.text((2, y - 10), "%.2f" % g, fill=(255, 150, 60))
    return im


def sheet(images, path):
    from PIL import Image
    w = sum(i.width for i in images); h = max(i.height for i in images)
    s = Image.new("RGB", (w, h))
    x = 0
    for i in images:
        s.paste(i, (x, 0)); x += i.width
    s.save(path)
