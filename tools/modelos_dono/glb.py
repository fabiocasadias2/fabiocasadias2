"""Gravador mínimo de glTF binário (.glb) com esqueleto, skin e várias malhas (Agente 3F). Sem dependências além
de numpy. Texturas como arquivos externos (URI relativa) para o Godot comprimir cada uma (ETC2/ASTC) pelo .import.
"""
import json
import struct
import numpy as np

FLOAT, UINT, USHORT = 5126, 5125, 5123


class Gltf:
    def __init__(self):
        self.bin = bytearray()
        self.j = {"asset": {"version": "2.0", "generator": "RUMO AO ESTRELATO tools/modelos_dono (3F)"},
                  "buffers": [], "bufferViews": [], "accessors": [], "meshes": [], "nodes": [], "scenes": [],
                  "scene": 0, "materials": [], "textures": [], "images": [], "samplers": [], "skins": []}

    def _view(self, data, target=None):
        while len(self.bin) % 4:
            self.bin.append(0)
        off = len(self.bin)
        self.bin += data
        bv = {"buffer": 0, "byteOffset": off, "byteLength": len(data)}
        if target:
            bv["target"] = target
        self.j["bufferViews"].append(bv)
        return len(self.j["bufferViews"]) - 1

    def accessor(self, arr, comp, typ, target=None, minmax=False, normalized=False):
        arr = np.ascontiguousarray(arr)
        bv = self._view(arr.tobytes(), target)
        acc = {"bufferView": bv, "componentType": comp, "count": int(arr.shape[0]), "type": typ}
        if normalized:
            acc["normalized"] = True
        if minmax:
            acc["min"] = [float(x) for x in arr.min(0)]
            acc["max"] = [float(x) for x in arr.max(0)]
        self.j["accessors"].append(acc)
        return len(self.j["accessors"]) - 1

    def textura(self, uri):
        if not self.j["samplers"]:
            self.j["samplers"].append({"magFilter": 9729, "minFilter": 9987, "wrapS": 33071, "wrapT": 33071})
        self.j["images"].append({"uri": uri})
        self.j["textures"].append({"sampler": 0, "source": len(self.j["images"]) - 1})
        return len(self.j["textures"]) - 1

    def material(self, nome, albedo=None, normal=None, mr=None):
        m = {"name": nome, "pbrMetallicRoughness": {"baseColorFactor": [1, 1, 1, 1], "metallicFactor": 0.0,
                                                     "roughnessFactor": 1.0}}
        if albedo is not None:
            m["pbrMetallicRoughness"]["baseColorTexture"] = {"index": albedo}
        if mr is not None:
            m["pbrMetallicRoughness"]["metallicRoughnessTexture"] = {"index": mr}
        if normal is not None:
            m["normalTexture"] = {"index": normal, "scale": 1.0}
        self.j["materials"].append(m)
        return len(self.j["materials"]) - 1

    def malha(self, nome, pos, nrm, tan, uv, joints, weights, idx, material):
        attrs = {
            "POSITION": self.accessor(pos.astype(np.float32), FLOAT, "VEC3", 34962, minmax=True),
            "NORMAL": self.accessor(nrm.astype(np.float32), FLOAT, "VEC3", 34962),
            "TANGENT": self.accessor(tan.astype(np.float32), FLOAT, "VEC4", 34962),
            "TEXCOORD_0": self.accessor(uv.astype(np.float32), FLOAT, "VEC2", 34962),
            "JOINTS_0": self.accessor(joints.astype(np.uint16), USHORT, "VEC4", 34962),
            "WEIGHTS_0": self.accessor(weights.astype(np.float32), FLOAT, "VEC4", 34962),
        }
        ind = self.accessor(idx.astype(np.uint32).reshape(-1), UINT, "SCALAR", 34963)
        self.j["meshes"].append({"name": nome, "primitives": [{"attributes": attrs, "indices": ind,
                                                               "material": material, "mode": 4}]})
        return len(self.j["meshes"]) - 1

    def esqueleto(self, nomes, pais, juntas):
        """Ossos com repouso só em translação (base identidade, como o contrato) e inverseBindMatrices."""
        base = len(self.j["nodes"])
        for i, nm in enumerate(nomes):
            p = pais[i]
            t = juntas[i] - (juntas[p] if p >= 0 else 0)
            self.j["nodes"].append({"name": nm, "translation": [float(x) for x in t]})
        for i in range(len(nomes)):
            ch = [base + c for c in range(len(nomes)) if pais[c] == i]
            if ch:
                self.j["nodes"][base + i]["children"] = ch
        ibm = np.zeros((len(nomes), 16), dtype=np.float32)
        for i in range(len(nomes)):
            M = np.eye(4)
            M[:3, 3] = -juntas[i]
            ibm[i] = M.T.reshape(-1)      # coluna-maior
        acc = self.accessor(ibm, FLOAT, "MAT4")
        root = base + [i for i in range(len(nomes)) if pais[i] < 0][0]
        self.j["skins"].append({"name": "Esqueleto", "joints": [base + i for i in range(len(nomes))],
                                "inverseBindMatrices": acc, "skeleton": root})
        arm = len(self.j["nodes"])
        self.j["nodes"].append({"name": "Armature", "children": [root]})
        return arm, len(self.j["skins"]) - 1

    def no_malha(self, nome, mesh, skin):
        self.j["nodes"].append({"name": nome, "mesh": mesh, "skin": skin})
        return len(self.j["nodes"]) - 1

    def salvar(self, path, raizes, extras=None):
        self.j["scenes"] = [{"name": "Cena", "nodes": raizes}]
        if extras:
            self.j["asset"]["extras"] = extras
        for k in ("textures", "images", "samplers", "skins", "materials"):
            if not self.j[k]:
                del self.j[k]
        while len(self.bin) % 4:
            self.bin.append(0)
        self.j["buffers"] = [{"byteLength": len(self.bin)}]
        js = json.dumps(self.j, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
        while len(js) % 4:
            js += b" "
        total = 12 + 8 + len(js) + 8 + len(self.bin)
        with open(path, "wb") as fh:
            fh.write(struct.pack("<III", 0x46546C67, 2, total))
            fh.write(struct.pack("<II", len(js), 0x4E4F534A))
            fh.write(js)
            fh.write(struct.pack("<II", len(self.bin), 0x004E4942))
            fh.write(bytes(self.bin))
