# Relatório dos modelos do dono

Pasta: `res://assets/jogadores_dono/` — gerado por `tools/check_modelos_dono.sh` em 2026-12-04 01:28:06.

## jogador_1

- Arquivo: `res://assets/jogadores_dono/processados/jogador_1.glb` (2.3 MB) — nome: **Modelo 1**
- Esqueleto: 19 ossos, padrão **contrato**; 0 ossos extras seguem o pai (dedos, torção, pontas)
- Altura final **1.81 m** (no arquivo 1.807 unidades, escala ×1.0000); olhava para −Z no arquivo; pés em y = 0
- Adaptação: 75 ms (uma vez por partida/menu; depois é compartilhado)

| Osso do contrato | Osso no arquivo | Como |
|---|---|---|
| Hips | `Hips` | nome |
| Spine | `Spine` | nome |
| Chest | `Chest` | nome |
| Neck | `Neck` | nome |
| Head | `Head` | nome |
| ShoulderL | `ShoulderL` | nome |
| UpperArmL | `UpperArmL` | nome |
| ForearmL | `ForearmL` | nome |
| HandL | `HandL` | nome |
| ShoulderR | `ShoulderR` | nome |
| UpperArmR | `UpperArmR` | nome |
| ForearmR | `ForearmR` | nome |
| HandR | `HandR` | nome |
| ThighL | `ThighL` | nome |
| ShinL | `ShinL` | nome |
| FootL | `FootL` | nome |
| ThighR | `ThighR` | nome |
| ShinR | `ShinR` | nome |
| FootR | `FootR` | nome |

- Ossos faltando: nenhum
- Correções de repouso (modelo → pose A do contrato): Neck→Head 6°, UpperArmL→ForearmL 69°, ForearmL→HandL 11°, UpperArmR→ForearmR 69°, ForearmR→HandR 11°, ThighL→ShinL 2°, ShinL→FootL 3°, ThighR→ShinR 2°, ShinR→FootR 3°
- Triângulos por LOD: **30000 / 7000 / 2000** (vértices 18862 / 5853 / 2149)

| Superfície | Material | Uniforme | Triângulos |
|---|---|---|---|
| Uniforme | Uniforme | máscara | 30000 |

| Textura | Tamanho | Compressão | Mipmaps | Memória de vídeo |
|---|---|---|---|---|
| `jogador_1_albedo.png` | 2048x2048 | VRAM | sim | 5.36 MB |
| `jogador_1_orm.png` | 512x512 | VRAM | sim | 0.33 MB |
| `jogador_1_normal.png` | 2048x2048 | VRAM | sim | 5.36 MB |
| `jogador_1_mascara.png` | 2048x2048 | VRAM | não | 4.00 MB |

- RAM estimada: malhas 1.9 MB + texturas 15.1 MB (compartilhadas) + 0.28 MB por jogador em campo (LOD1) → **23.3 MB** com 23 jogadores deste modelo
- Tamanho no build (Android, arquivos importados): **13.3 MB**

## jogador_2

- **Sem arquivo** (`jogador_2.glb`/.gltf/.fbx): o jogo usa o placeholder procedural.

## jogador_3

- **Sem arquivo** (`jogador_3.glb`/.gltf/.fbx): o jogo usa o placeholder procedural.

## jogador_4

- **Sem arquivo** (`jogador_4.glb`/.gltf/.fbx): o jogo usa o placeholder procedural.

## jogador_5

- **Sem arquivo** (`jogador_5.glb`/.gltf/.fbx): o jogo usa o placeholder procedural.

## Total

- 1 ok, 0 com erro, 4 sem arquivo. Malhas+texturas compartilhadas: 16.9 MB de RAM; build: 13.3 MB (teto do jogo: 1,5 GB).
