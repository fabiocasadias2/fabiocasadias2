# Seus modelos de jogador (jogador_1 … jogador_5)

Esta pasta é onde você coloca os **5 modelos 3D de jogador** que o jogo vai usar no lugar dos bonecos provisórios.
Todos os jogadores do jogo (os 22 em campo, os reservas no banco e o árbitro) usam um destes 5 modelos.
O jogo escolhe o modelo de cada um sozinho e troca as cores do uniforme conforme o time.

Enquanto um arquivo não estiver aqui, o jogo continua usando o boneco provisório para aquele número. Nada quebra.

---

## 1. Nome dos arquivos

| Arquivo | O que é |
|---|---|
| `jogador_1.glb` … `jogador_5.glb` | os modelos (obrigatório: um arquivo por número) |
| `jogador_N.json` | opcional: nome, apelido e ajustes finos (veja a seção 8) |
| `jogador_N_mascara.png` | opcional: máscara das cores do uniforme (veja a seção 5) |
| `jogador_N_*.png` / `.jpg` | texturas do modelo, se não estiverem dentro do `.glb` |

- **Arquivo com outro nome** (ex.: `export_Meshy_AI_2026-12-03_94242a.glb`): também serve. Para dizer qual número
  ele é, crie `jogador_N.json` com `"arquivo": "nome-do-arquivo.glb"`. Sem isso, o processador dá o próximo número
  livre pela ordem alfabética e anota em `processados/manifesto.json`. Veja a seção 9.
- **Formato preferido: GLB** (glTF binário). No Blender: *Arquivo → Exportar → glTF 2.0 → formato "glTF Binário (.glb)"*.
- `.gltf` também funciona. **FBX** é aceito (o Godot converte), mas, se der problema, exporte em GLB.
- Não precisa exportar animações. O jogo tem as dele (corrida, chute, passe, cabeceio, defesa do goleiro,
  comemorações…) e encaixa no seu esqueleto sozinho.

## 2. Tamanho, posição e pose

- **Escala:** 1 unidade = 1 metro, com o jogador **em pé medindo por volta de 1,80 m**.
  Se vier em centímetros (180 unidades), o jogo percebe, converte e avisa no relatório.
  Qualquer altura fora de 1,30–2,30 m é corrigida para 1,80 m.
- **Origem (o ponto 0,0,0):** no chão, **entre os pés**.
- **Para onde olha:** de preferência para **−Z** (padrão do Godot) ou **+Z** (padrão do Mixamo/Blender exportado).
  O jogo descobre a frente pelos próprios ossos (cabeça, ombros, pés). Se ainda assim ficar de costas ou de lado,
  use `"rotacao_y"` no JSON.
- **Pose:** **T** (braços esticados para os lados) ou **A** (braços abaixados uns 45°). As duas funcionam.
  O jogo endireita os ossos para a pose dele na hora de carregar.
- **Corpo inteiro numa peça só, ou em várias**: tanto faz. Pode ter corpo, cabelo e chuteira separados,
  desde que estejam todos ligados ao mesmo esqueleto.

## 3. Esqueleto (ossos)

O jogo precisa achar estes **19 ossos**: quadril, coluna, peito, pescoço, cabeça, e de cada lado clavícula, braço,
antebraço, mão, coxa, canela e pé.
**Você não precisa renomear nada.** O jogo reconhece sozinho os nomes destes padrões:

| Padrão | Exemplo de nomes |
|---|---|
| **Mixamo** (o mais fácil: suba o modelo no mixamo.com e baixe "With Skin", sem animação) | `mixamorig:Hips`, `mixamorig:LeftArm`, `mixamorig:RightUpLeg` |
| **Blender Rigify / metarig** | `DEF-spine`, `DEF-upper_arm.L`, `DEF-thigh.R` (ou `upper_arm.L` sem DEF) |
| **Unreal (UE4/UE5)** | `pelvis`, `spine_01`, `clavicle_l`, `upperarm_l`, `lowerarm_l`, `calf_r` |
| **Unity / VRM / 3ds Max Biped** | `LeftUpperArm`, `J_Bip_L_UpperArm`, `Bip01 L UpperArm` |
| **O do jogo** | `Hips, Spine, Chest, Neck, Head, ShoulderL, UpperArmL, ForearmL, HandL, …` |

- Se os nomes forem outros, o jogo ainda tenta achar os ossos **pela forma do esqueleto**: duas pernas descendo do
  quadril, dedos na mão e assim por diante. O relatório mostra o que ele achou, osso por osso.
- **Ossos a mais** (dedos, ossos de torção, ponta da cabeça, dedo do pé, cabelo) **podem ficar**.
  Eles acompanham o osso pai.
- Se faltar pescoço, clavícula ou peito, o jogo cria um. Sem quadril, cabeça, braços ou pernas, o modelo é recusado.
- Pinte os pesos (skin weights) normalmente. Até 4 ossos por vértice é o ideal.

## 4. Materiais e cores do uniforme

O jogo **pinta o uniforme com as cores de cada time**. Para isso ele precisa saber qual parte é camisa, calção etc.
O jeito mais simples é **dar estes nomes aos materiais** (maiúscula, minúscula e acento não importam):

| Nome do material | O jogo pinta com |
|---|---|
| `Camisa` | cor principal do time (e listras ou faixas, se o uniforme tiver) |
| `Camisa_Detalhe` (ou `Gola`, `Punho`) | cor secundária |
| `Calcao` | cor do calção |
| `Meiao` | cor do meião |
| `Chuteira` | cor da chuteira |
| `Luvas` | luvas do goleiro |
| `Pele`, `Cabelo`, `Olhos`, `Solado`… e qualquer outro nome | **não muda**, fica como você fez |

Nomes em inglês (`Shirt`, `Shorts`, `Socks`, `Boots`, `Gloves`) também valem.

- **Pinte as peças do uniforme de branco ou cinza bem claro** na textura. O jogo **multiplica** a sua textura pela
  cor do time, então dobras, costuras e sombras pintadas aparecem por cima de qualquer cor.
  Peça escura fica escura em qualquer time.
- **Número e nome nas costas:** o jogo coloca **sozinho**, no centro das costas da camisa. Não pinte número nem nome
  na textura. Se ficarem altos ou baixos demais, ajuste com `"numero_offset"` no JSON.
- **Pele e cabelo:** são iguais em todos os times. Cada um dos 5 modelos tem a sua aparência fixa.

## 5. Alternativa: um material só + máscara

Se o uniforme for **um material só** (por exemplo `Uniforme`, com tudo numa textura), faça uma imagem
`jogador_N_mascara.png` do **mesmo tamanho e mapeamento (UV)** da textura do uniforme, onde cada canal diz o que é:

- **Vermelho (R)** = camisa
- **Verde (G)** = calção
- **Azul (B)** = meião
- **Transparência / alfa (A)** = chuteira (opaco = chuteira)
- Preto e transparente = não muda (pele, cabelo…)

Chame o material de `Uniforme` (ou `Kit`, `Roupa`). Com máscara, ele é pintado pelos canais. Sem máscara, fica como está.

## 6. Texturas

- **Tamanho: até 2048×2048** (o jogo reduz o que passar disso). 1024×1024 já fica ótimo no celular.
  Aceita até 4096 com `"textura_max": 4096`, mas gasta 4× mais memória.
- PNG ou JPG, dentro do `.glb` ou do lado dele. O jogo comprime tudo para o formato do celular (ETC2/ASTC, com mipmaps).
- Mapas aceitos: cor (albedo/base color), normal, rugosidade/metal (ORM). Normal map: ponha `normal` no nome do arquivo.
- **Triângulos:** até uns 60 mil no modelo original está ótimo. O jogo cria sozinho as versões de longe:
  ~6 mil triângulos (jogador em campo) e ~2 mil (bem longe).

## 7. Conferindo (e o que fazer se der erro)

Depois de copiar os arquivos para esta pasta, rode no terminal, na pasta do projeto:

```
tools/check_modelos_dono.sh
```

Ele mostra **para cada modelo**: os ossos que achou e os que faltam, a altura, para onde olhava, os triângulos de
cada versão, as texturas e a compressão, e quanto de memória e de tamanho no jogo final vai gastar.
Também tira **fotos do modelo fazendo as animações** (parado, correndo, chutando, passando, cabeceando, goleiro
pulando, 2 comemorações) **ao lado do boneco provisório**, para comparar.

- O relatório fica em `docs/capturas/modelos_dono/relatorio.md` e as fotos em
  `docs/capturas/modelos_dono/jogador_N.png` (frente) e `jogador_N_costas.png` (costas, com número).
- Se aparecer **ERRO**, o jogo **não trava**: usa o boneco provisório naquele número e escreve um aviso no log
  (`ModelosDono: ...`).

| Erro ou sintoma | O que fazer |
|---|---|
| "não tem esqueleto" ou "não tem malha" | o modelo precisa estar ligado a uma armature (Ctrl+P → "Com pesos automáticos" no Blender) e exportado junto com ela |
| "ossos essenciais não encontrados: …" | use um dos padrões da seção 3 ou diga no JSON qual é qual (`"ossos"`) |
| Ficou gigante ou minúsculo | aplique a escala no Blender (Ctrl+A → Escala) antes de exportar, ou use `"altura_m": 1.80` |
| Ficou de costas ou de lado | `"rotacao_y": 180` (ou 90 / −90) |
| Uniforme não muda de cor | confira o nome do material (seção 4). O relatório mostra a tabela "Superfície / Material / Uniforme" |
| Cor muito escura | a textura do uniforme precisa ser clara (branco ou cinza claro) |
| Braço ou perna torto numa animação | veja a foto. Dá para ajustar a posição de uma junta com `"offsets_ossos"` |
| Arquivo pesado no jogo | diminua as texturas ou use `"textura_max": 1024` |

## 8. O arquivo opcional `jogador_N.json`

Texto simples, ao lado do modelo. Todos os campos são opcionais. Exemplo:

```json
{
  "nome": "Carlos Henrique",
  "apelido": "Carlão",
  "altura_m": 1.82,
  "rotacao_y": 0,
  "deslocamento": [0, 0, 0],
  "numero_offset": [0, 0.03, 0],
  "textura_max": 2048,
  "ossos": { "Hips": "Quadril", "Head": "Cabeca" },
  "materiais": { "Tecido_01": "camisa", "Tecido_02": "calcao", "Mat.003": "original" },
  "offsets_ossos": { "HandL": [0, 0.01, 0] },
  "mascara": "jogador_1_mascara.png",
  "usar_cor_de_vertice": true
}
```

| Campo | Para que serve |
|---|---|
| `nome`, `apelido` | como o modelo aparece na tela de escolha |
| `altura_m` | altura final em metros (troca a escala automática) |
| `escala` | multiplicador direto (ex.: `0.01` se estiver em centímetros). Use este **ou** `altura_m` |
| `rotacao_y` | gira o modelo em graus antes de tudo (90, 180, −90) |
| `deslocamento` | move o modelo `[x, y, z]` em metros depois de centralizar |
| `numero_offset` | move número e nome das costas `[x, y, z]` em metros (y = mais alto, z = mais para fora) |
| `ossos` | diz qual osso do seu arquivo é qual osso do jogo. Nomes do jogo: `Hips, Spine, Chest, Neck, Head, ShoulderL, UpperArmL, ForearmL, HandL, ShoulderR, UpperArmR, ForearmR, HandR, ThighL, ShinL, FootL, ThighR, ShinR, FootR` (L = esquerda do jogador) |
| `materiais` | diz o que cada material é: `camisa`, `detalhe`, `calcao`, `meiao`, `chuteira`, `luvas`, `mascara` ou `original` |
| `offsets_ossos` | ajuste fino da posição de uma junta `[x, y, z]` em metros |
| `mascara` | nome de outra imagem de máscara (padrão: `jogador_N_mascara.png`) |
| `textura_max` | tamanho máximo das texturas (256 a 4096) |
| `usar_cor_de_vertice` | `false` se o modelo tem cor de vértice que não deve aparecer |

## 9. Modelo SEM esqueleto (Meshy AI, escaneado, escultura)

Arquivos gerados por IA (Meshy e parecidos) costumam vir só com a malha: sem ossos, sem pesos, sem UV e sem
materiais. O jogo aceita assim mesmo. Um programa faz o **auto-rig** fora do jogo:

```
python3 tools/modelos_dono/processar.py          # processa só o que mudou (o tools/check.sh já chama sozinho)
python3 tools/modelos_dono/processar.py --forcar # refaz tudo
```

O que ele faz, sem redesenhar nada:

1. põe o modelo em pé com **1,80 m**, pés no chão e frente para −Z (descobre a frente pelos pés);
2. acha as **19 juntas** do jogo (quadril, coluna, pescoço, ombros, cotovelos, punhos, joelhos, tornozelos) pelos
   cortes da malha e calcula **pesos suaves** (até 4 ossos por vértice, sem rasgos nas dobras);
3. separa as **peças**: pele, cabelo, camisa, calção, meião e chuteira, para a cor do uniforme trocar por time;
4. reduz para **LOD0 com até 30 mil triângulos** (mais detalhe no rosto, mãos, pés e articulações), **LOD1 ~7 mil**
   e **LOD2 ~2 mil**. Os detalhes finos do original (costuras, escudo, número em relevo, rosto) vão para um
   **normal map** e para a sombra de contato (AO) assados da malha original;
5. grava tudo em `processados/jogador_N.glb` + texturas. **O seu arquivo original fica intacto** e o Godot não o
   importa (ele só serve de fonte para reprocessar).

Precisa de Python 3 com `numpy scipy trimesh pymeshlab xatlas libigl numba pillow embreex`
(`pip install ...`). Sem eles, o jogo usa o que já está em `processados/`.

**Dicas para gerar no Meshy:**
- peça o corpo inteiro em **pose T ou A**, braços longe do corpo e pernas um pouco abertas (dedos separados ajudam);
- uniforme **liso e claro**, chuteira e meião bem separados da pele (a separação das peças usa os degraus da roupa);
- cabelo curto/colado funciona melhor; cabelo longo solto pode precisar de `"regioes": {"cabelo": false}`;
- se puder, **exporte com textura** (cor): hoje as cores vêm das peças detectadas, mas a textura do Meshy ajuda a
  conferir e é o próximo passo de fidelidade;
- 100 mil a 500 mil triângulos é o ideal; abaixo de 5 mil o processador recusa.

**Ajustes no `jogador_N.json`** (só se a foto do `tools/check_modelos_dono.sh` mostrar algo errado):

| Campo | Para que serve |
|---|---|
| `arquivo` | qual arquivo da pasta é este jogador |
| `juntas` | move juntas detectadas, em metros: `{"ForearmL": [0, 0.02, 0]}` |
| `regioes` | força a altura (metros, já com 1,80 m) de uma borda: `chuteira_y`, `meiao_y`, `calcao_y`, `camisa_y`, `manga_u`; ou `"cabelo": false` |
| `triangulos_lod0` | outra meta para o LOD0 (padrão 30000; não passe disso no celular) |
| `auto_rig` | `false` para o processador ignorar o arquivo |
| `cor_olhos` | cor da íris `[r, g, b]` de 0 a 1 (padrão castanho) |
| `cor_cabelo` | cor do cabelo `[r, g, b]` de 0 a 1 |
| `barba` | sombra de barba de 0 (nenhuma) a 0.3 (padrão 0.06) |
| `rosto`, `globos_oculares` | `false` desliga o rosto pintado / os olhos de verdade |
| `curvar_dedos` | graus da mão relaxada (padrão 38; 0 = mão como no arquivo) |
| `aducao_bracos` | graus que os braços ficam mais junto do corpo (padrão 9) |

---

**Resumo rápido:** exporte em GLB, com 1,80 m, os pés no chão, em pose T ou A, de preferência com esqueleto do
Mixamo. Chame os materiais de Camisa, Calcao, Meiao e Chuteira, pinte o uniforme de branco e salve como
`jogador_1.glb` … `jogador_5.glb` nesta pasta. Depois rode `tools/check_modelos_dono.sh` e veja as fotos.
Modelo do Meshy sem esqueleto? Coloque o arquivo aqui com qualquer nome, crie `jogador_N.json` com `"arquivo"` e
rode o mesmo script: o auto-rig é automático (seção 9).
