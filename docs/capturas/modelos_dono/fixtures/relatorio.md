# Relatório dos modelos do dono

Pasta: `res://tests/fixtures/modelos_dono/` — gerado por `tools/check_modelos_dono.sh` em 2026-12-03 19:52:32.

## jogador_1

- Arquivo: `res://tests/fixtures/modelos_dono/jogador_1.glb` (2.6 MB) — nome: **Teste Mixamo** ("Mixa")
- Esqueleto: 33 ossos, padrão **mixamo**; 14 ossos extras seguem o pai (dedos, torção, pontas)
- Altura final **1.82 m** (no arquivo 1.820 unidades, escala ×1.0000); olhava para +Z no arquivo; pés em y = 0
- Adaptação: 156 ms (uma vez por partida/menu; depois é compartilhado)

| Osso do contrato | Osso no arquivo | Como |
|---|---|---|
| Hips | `mixamorig_Hips` | nome |
| Spine | `mixamorig_Spine` | nome |
| Chest | `mixamorig_Spine1` | nome |
| Neck | `mixamorig_Neck` | nome |
| Head | `mixamorig_Head` | nome |
| ShoulderL | `mixamorig_LeftShoulder` | nome |
| UpperArmL | `mixamorig_LeftArm` | nome |
| ForearmL | `mixamorig_LeftForeArm` | nome |
| HandL | `mixamorig_LeftHand` | nome |
| ShoulderR | `mixamorig_RightShoulder` | nome |
| UpperArmR | `mixamorig_RightArm` | nome |
| ForearmR | `mixamorig_RightForeArm` | nome |
| HandR | `mixamorig_RightHand` | nome |
| ThighL | `mixamorig_LeftUpLeg` | nome |
| ShinL | `mixamorig_LeftLeg` | nome |
| FootL | `mixamorig_LeftFoot` | nome |
| ThighR | `mixamorig_RightUpLeg` | nome |
| ShinR | `mixamorig_RightLeg` | nome |
| FootR | `mixamorig_RightFoot` | nome |

- Ossos faltando: nenhum
- Correções de repouso (modelo → pose A do contrato): Spine→Chest 2°, UpperArmL→ForearmL 66°, ForearmL→HandL 8°, UpperArmR→ForearmR 66°, ForearmR→HandR 8°, ThighL→ShinL 2°, ThighR→ShinR 2°
- Triângulos por LOD: **52252 / 7516 / 3850** (vértices 31746 / 5462 / 3099)

| Superfície | Material | Uniforme | Triângulos |
|---|---|---|---|
| Pele | Pele | original | 19952 |
| Camisa | Camisa | camisa | 5152 |
| Camisa_Detalhe | Camisa_Detalhe | detalhe da camisa | 1216 |
| Calcao | Calcao | calção | 2616 |
| Meiao | Meiao | meião | 2352 |
| Chuteira | Chuteira | chuteira | 13088 |
| Solado | Solado | original | 3808 |
| Cabelo | Cabelo | original | 4068 |

| Textura | Tamanho | Compressão | Mipmaps | Memória de vídeo |
|---|---|---|---|---|
| `jogador_1_Camisa_albedo.png` | 256x256 | VRAM | sim | 0.08 MB |

- RAM estimada: malhas 2.9 MB + texturas 0.1 MB (compartilhadas) + 0.26 MB por jogador em campo (LOD1) → **8.9 MB** com 23 jogadores deste modelo
- Tamanho no build (Android, arquivos importados): **1.2 MB**

## jogador_2

- Arquivo: `res://tests/fixtures/modelos_dono/jogador_2.glb` (0.5 MB) — nome: **Modelo 2**
- Esqueleto: 29 ossos, padrão **unreal**; 10 ossos extras seguem o pai (dedos, torção, pontas)
- Altura final **1.80 m** (no arquivo 181.812 unidades, escala ×0.0099); olhava para +X no arquivo; pés em y = 0
- Adaptação: 39 ms (uma vez por partida/menu; depois é compartilhado)

| Osso do contrato | Osso no arquivo | Como |
|---|---|---|
| Hips | `pelvis` | nome |
| Spine | `spine_01` | nome |
| Chest | `spine_03` | nome |
| Neck | `neck_01` | nome |
| Head | `head` | nome |
| ShoulderL | `clavicle_l` | nome |
| UpperArmL | `upperarm_l` | nome |
| ForearmL | `lowerarm_l` | nome |
| HandL | `hand_l` | nome |
| ShoulderR | `clavicle_r` | nome |
| UpperArmR | `upperarm_r` | nome |
| ForearmR | `lowerarm_r` | nome |
| HandR | `hand_r` | nome |
| ThighL | `thigh_l` | nome |
| ShinL | `calf_l` | nome |
| FootL | `foot_l` | nome |
| ThighR | `thigh_r` | nome |
| ShinR | `calf_r` | nome |
| FootR | `foot_r` | nome |

- Ossos faltando: nenhum
- Correções de repouso (modelo → pose A do contrato): Spine→Chest 2°, UpperArmL→ForearmL 21°, ForearmL→HandL 8°, UpperArmR→ForearmR 21°, ForearmR→HandR 8°, ThighL→ShinL 2°, ThighR→ShinR 2°
- Triângulos por LOD: **7654 / 7654 / 1840** (vértices 4869 / 4869 / 1324)

| Superfície | Material | Uniforme | Triângulos |
|---|---|---|---|
| Pele | Pele | original | 2884 |
| Uniforme | Uniforme | máscara | 3746 |
| Cabelo | Cabelo | original | 1024 |

| Textura | Tamanho | Compressão | Mipmaps | Memória de vídeo |
|---|---|---|---|---|
| `jogador_2_Uniforme_albedo.png` | 512x512 | VRAM | sim | 0.33 MB |
| `jogador_2_mascara.png` | 256x256 | VRAM | sim | 0.08 MB |

- RAM estimada: malhas 0.8 MB + texturas 0.4 MB (compartilhadas) + 0.23 MB por jogador em campo (LOD1) → **6.5 MB** com 23 jogadores deste modelo
- Tamanho no build (Android, arquivos importados): **0.4 MB**
- Avisos:
  - altura no arquivo = 181.812 unidades (esperado ~1,80 m): ajustei a escala ×0.0099 (o arquivo parece estar em centímetros)

## jogador_3

- **Sem arquivo** (`jogador_3.glb`/.gltf/.fbx): o jogo usa o placeholder procedural.

## jogador_4

- Arquivo: `res://tests/fixtures/modelos_dono/jogador_4.glb` (0.0 MB) — nome: **Modelo 4**
- **ERRO — o jogo vai usar o placeholder:**
  - o modelo não tem esqueleto (Skeleton3D) com ossos suficientes — exporte com a armadura/rig

## jogador_5

- **Sem arquivo** (`jogador_5.glb`/.gltf/.fbx): o jogo usa o placeholder procedural.

## Total

- 2 ok, 1 com erro, 2 sem arquivo. Malhas+texturas compartilhadas: 4.2 MB de RAM; build: 1.6 MB (teto do jogo: 1,5 GB).
