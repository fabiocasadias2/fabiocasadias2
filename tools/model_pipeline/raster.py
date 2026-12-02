"""Rasterizador por pixel (numba) para conferir malhas em alta: z-buffer, normais interpoladas, cor por vértice
ou textura (UV), luz de estúdio (key + fill + rim). Usado para renderizar o meshy_a original e as malhas do
pipeline lado a lado (as capturas finais do jogo são feitas no Godot)."""
import numpy as np
from numba import njit


@njit(cache=True)
def _raster(P, Z, N, C, UV, F, tex, use_tex, W, H, img, zb, nb):
    th, tw = tex.shape[0], tex.shape[1]
    for fi in range(F.shape[0]):
        a, b, c = F[fi, 0], F[fi, 1], F[fi, 2]
        ax, ay = P[a, 0], P[a, 1]
        bx, by = P[b, 0], P[b, 1]
        cx, cy = P[c, 0], P[c, 1]
        x0 = int(max(min(ax, bx, cx), 0.0)); x1 = int(min(max(ax, bx, cx) + 1, W - 1))
        y0 = int(max(min(ay, by, cy), 0.0)); y1 = int(min(max(ay, by, cy) + 1, H - 1))
        den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(den) < 1e-12:
            continue
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                px = x + 0.5; py = y + 0.5
                w0 = ((by - cy) * (px - cx) + (cx - bx) * (py - cy)) / den
                w1 = ((cy - ay) * (px - cx) + (ax - cx) * (py - cy)) / den
                w2 = 1.0 - w0 - w1
                if w0 < -1e-7 or w1 < -1e-7 or w2 < -1e-7:
                    continue
                z = w0 * Z[a] + w1 * Z[b] + w2 * Z[c]
                if z <= zb[y, x]:
                    continue
                zb[y, x] = z
                for k in range(3):
                    nb[y, x, k] = w0 * N[a, k] + w1 * N[b, k] + w2 * N[c, k]
                if use_tex:
                    u = w0 * UV[a, 0] + w1 * UV[b, 0] + w2 * UV[c, 0]
                    v = w0 * UV[a, 1] + w1 * UV[b, 1] + w2 * UV[c, 1]
                    tx = min(max(int(u * tw), 0), tw - 1)
                    ty = min(max(int(v * th), 0), th - 1)
                    for k in range(3):
                        img[y, x, k] = tex[ty, tx, k]
                else:
                    for k in range(3):
                        img[y, x, k] = w0 * C[a, k] + w1 * C[b, k] + w2 * C[c, k]


VIEWS = {  # yaw em graus da câmera em volta do personagem (frente = -Z): 0 = de frente
    "front": 0.0, "34": 35.0, "side": 90.0, "back": 180.0, "34l": -35.0, "left": -90.0,
}


def render(V, F, view="front", size=(800, 1000), center=None, extent=None, colors=None, uv=None, tex=None,
           normals=None, bg=(0.16, 0.17, 0.20), pitch=0.0, nmap=None, grid=0.0):
    """Projeção ortográfica. center = ponto (x,y,z) no meio da imagem; extent = altura visível (m).
    Retorna PIL.Image. `normals` por vértice (senão calculadas). `nmap` = função(pixel normals) opcional."""
    import trimesh
    from PIL import Image
    V = np.asarray(V, np.float64); F = np.asarray(F, np.int64)
    if normals is None:
        normals = np.asarray(trimesh.Trimesh(V, F, process=False).vertex_normals)
    yaw = np.radians(VIEWS.get(view, view) if isinstance(view, str) else view)
    # personagem olha -Z; câmera de frente fica em -Z olhando +Z. Rotaciona o modelo por -yaw.
    cy_, sy_ = np.cos(yaw), np.sin(yaw)
    R = np.array([[cy_, 0, -sy_], [0, 1, 0], [sy_, 0, cy_]])
    cp, sp = np.cos(np.radians(pitch)), np.sin(np.radians(pitch))
    Rp = np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]])
    R = Rp @ R
    if center is None:
        center = (V.min(0) + V.max(0)) / 2
    Vr = (V - center) @ R.T
    Nr = normals @ R.T
    W, H = size
    if extent is None:
        extent = (V[:, 1].max() - V[:, 1].min()) * 1.06
    s = H / extent
    P = np.empty((len(V), 2))
    P[:, 0] = W / 2 - Vr[:, 0] * s       # câmera em -Z olhando +Z: +X do personagem fica à esquerda da imagem
    P[:, 1] = H / 2 - Vr[:, 1] * s
    Z = -Vr[:, 2]
    img = np.zeros((H, W, 3), np.float64)
    zb = np.full((H, W), -1e9)
    nb = np.zeros((H, W, 3))
    if colors is None:
        C = np.full((len(V), 3), 0.78)
    else:
        C = np.asarray(colors, np.float64)[:, :3]
    use_tex = tex is not None and uv is not None
    T = np.asarray(tex, np.float64)[:, :, :3] if use_tex else np.zeros((1, 1, 3))
    UVa = np.asarray(uv, np.float64) if use_tex else np.zeros((len(V), 2))
    _raster(P, Z, Nr.astype(np.float64), C, UVa, F, T, use_tex, W, H, img, zb, nb)
    mask = zb > -1e8
    n = nb / (np.linalg.norm(nb, axis=2, keepdims=True) + 1e-9)
    if nmap is not None:
        n = nmap(n)
    # luzes no espaço girado (câmera em -Z olhando +Z; +X aparece à esquerda da imagem); vetores superfície->luz
    def L(x, y, z):
        v = np.array([x, y, z], float); return v / np.linalg.norm(v)
    dk = np.clip((n * L(0.55, 0.6, -0.6)).sum(2), 0, 1)
    df = np.clip((n * L(-0.7, 0.15, -0.5)).sum(2), 0, 1)
    dr = np.clip((n * L(-0.3, 0.35, 0.9)).sum(2), 0, 1)
    up = np.clip(n[:, :, 1] * 0.5 + 0.5, 0, 1)
    light = 0.28 + 0.18 * up + 0.85 * dk + 0.25 * df + 0.35 * dr ** 2
    out = img * light[:, :, None]
    out = out ** (1 / 1.15)
    bgc = np.array(bg)
    out[~mask] = bgc
    im = Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8))
    if grid > 0:   # grade no plano da imagem (coordenadas giradas, relativas a `center`), rótulos em cm
        from PIL import ImageDraw
        dr = ImageDraw.Draw(im)
        k0 = int(np.floor(-W / 2 / s / grid)); k1 = int(np.ceil(W / 2 / s / grid))
        for k in range(k0, k1 + 1):
            x = W / 2 - k * grid * s
            dr.line([(x, 0), (x, H)], fill=(40, 120, 200) if k % 5 else (90, 200, 255), width=1)
            if k % 2 == 0:
                dr.text((x + 2, 2), "%+.0f" % (k * grid * 100 + center[0] * 100 * (view == "front")), fill=(90, 200, 255))
        k0 = int(np.floor(-H / 2 / s / grid)); k1 = int(np.ceil(H / 2 / s / grid))
        for k in range(k0, k1 + 1):
            y = H / 2 - k * grid * s
            dr.line([(0, y), (W, y)], fill=(200, 90, 40) if k % 5 else (255, 150, 60), width=1)
            if k % 2 == 0:
                dr.text((2, y - 11), "%.1f" % (k * grid * 100 + center[1] * 100), fill=(255, 150, 60))
    return im


def load_glb(path):
    import trimesh
    m = trimesh.load(path, force="mesh", process=False)
    return np.asarray(m.vertices), np.asarray(m.faces)
