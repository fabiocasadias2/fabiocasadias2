# Referências enviadas pelo dono do jogo (LEITURA OBRIGATÓRIA para Modelador, Animador, Gameplay, Câmera, UI e Carreira)

Pasta `referencias/` (tem `.gdignore`: o Godot NÃO importa nada dali; copie para `assets/` só versões otimizadas).

## Modelos 3D (gerados no Meshy AI) — `referencias/modelos/`
- `meshy_a_37906a.glb` — 257 mil vértices / 515 mil triângulos, só POSITION+NORMAL (sem textura, sem rig, sem animação). Altura ~1,9 unidades (Y de −0,95 a +0,95), largura de braços 1,07 (pose T/A).
- `meshy_b_a36ac5.glb` — 379 mil vértices / 757 mil triângulos, mesmo formato, largura 0,69.
- Pedido do dono: **um modelo é o jogador no início (criança/adolescente ~15 anos) e o outro é o jogador aos 18 anos**.
  Seguindo a lógica de idade, **a fisionomia deve mudar conforme a idade passa** (15 → 18 → adulto → veterano):
  proporção cabeça/corpo, altura, massa muscular, traços do rosto, barba, entradas/cabelo grisalho no veterano.
  O Modelador deve descobrir (renderizando) qual arquivo é o mais jovem e documentar.
  **Decisão posterior do dono (Agente 3B):** o modelo OFICIAL do jogador é só o **meshy_a**; todas as idades saem
  dele por blend shapes (15 → 18 → adulto → veterano). O meshy_b não é mais usado. Como o meshy_a não tem textura, as
  texturas são procedurais/bake (normal, AO, olhos, lábios, pele, tecido, mechas de cabelo). Comparação original ×
  jogo: `docs/capturas/modelos/referencias.jpg`. Referência de qualidade: `telas/tela_6.jpg` e `tela_7.jpg`.
  **Resultado (Modelador, histórico):** `meshy_a_37906a.glb` = jogador de **15 anos** (menino estilizado, cabeça grande, pose A,
  braços abertos); `meshy_b_a36ac5.glb` = jogador de **18 anos** (rapaz realista, em pé com o pé direito sobre uma bola,
  braços ao lado do corpo). Ambos olham para +Z no arquivo. Detalhes do processamento: docs/HANDOFF.md, seção [3].
- Uso esperado: usar como BASE ou REFERÊNCIA dos jogadores do jogo. Eles são pesados demais para celular:
  é obrigatório reduzir (decimar) para orçamento mobile (LOD0 ≈ 3–6 mil triângulos, LOD1 ≈ 1,5 mil, LOD2 ≈ 500),
  criar esqueleto/pesos (auto-rig por proximidade de ossos) com os ossos nomeados como os pivôs do contrato
  (Hips, Spine, Chest, Neck, Head, ShoulderL/R, UpperArmL/R, ForearmL/R, HandL/R, ThighL/R, ShinL/R, FootL/R),
  pintar regiões (pele, camisa, calção, meião, chuteira, cabelo) por cor de vértice ou máscara, e
  — para o envelhecimento — gerar uma malha base comum e uma *blend shape* (projetando a malha jovem sobre a
  superfície da de 18 anos, ou vice-versa), interpolada pela idade.

## Telas de referência de UI — `referencias/telas/` (jogo mobile "Football League 2027")
Inspirar (NÃO copiar marca/logo/nome) o visual e a organização:
1. `tela_1.jpg` — splash: 3 jogadores em destaque sobre estádio + bloco diagonal azul/roxo com título grande branco e spinner.
2. `tela_2.jpg` — menu principal: fundo azul escuro com túnel/estádio, jogadores 3D no centro, cartões grandes à direita
   (CARREIRA DE EQUIPE, CARREIRA DE JOGADOR, AMISTOSO), cartão "momentos" com placar à esquerda, barra inferior de abas
   (Principal, Clube, Nacional, Desafio...) com aba ativa vermelha, ícones de troféu/config no topo.
3. `tela_3.jpg` — configurações: título grande "SETTINGS" ao fundo, abas no topo (Partida, Controles, Áudio, Idioma, Outros),
   linhas lilás claras com seletores ‹ valor › e pontinhos de posição, sliders vermelhos, toggles LIGADO/DESLIGADO.
4. `tela_4.jpg` — calendário mensal da carreira (DOM..SAB) com escudo do adversário, resultado em verde, ícone de competição.
5. `tela_5.jpg` — contratos: cartão de RENOVAÇÃO à esquerda e grade de propostas (escudo, OVR, liga, valor) à direita.
6. `tela_6.jpg` — UPGRADE: gráfico radar (SHO, SPD, PAS, DRI, DEF, PHY), jogador 3D em pé no centro, 6 cartões de atributo com
   custo, valor atual e máximo, botões voltar / resetar / AUTO / MELHORAR, OVR no topo.
7. `tela_7.jpg` — estatísticas da carreira: abas Visão geral/Temporada, cartão do jogador com OVR, bandeira, posição, altura,
   peso, idade; grade (Classificação, Vitórias, Empates, Derrotas, Aparições, Titularidades, Gols, Assistências), prêmios
   (Chuteira de Ouro, Melhor Assistente), troféus, botão APOSENTADORIA.
(Os anúncios que aparecem nos prints NÃO devem ser reproduzidos.)

## Controle do goleiro
O dono indicou como inspiração este vídeo: https://youtube.com/shorts/cVrMo5yI0JQ
(o vídeo NÃO pôde ser aberto deste ambiente — youtube.com está bloqueado pela rede; siga os princípios abaixo). Princípios: em primeira pessoa, o goleiro posiciona-se
com o analógico, a câmera acompanha a bola com assistência suave, e a defesa é feita com gesto/direção + botão (mergulho
para o lado indicado, alto/baixo), com câmera lenta curta opcional no momento do chute adversário para dar tempo de reagir
no celular, e indicador de previsão da trajetória da bola (ajustável pela dificuldade).

## MODELO-ALVO DO JOGADOR (decisão do dono — prevalece sobre as referências anteriores de modelo)
`referencias/telas/modelo_jogador_alvo.jpg`: **este é o modelo de jogador a seguir** (não seguir os meshy).
- Jovem atleta realista, proporções naturais, magro/atlético, cabeça proporcional (não grande).
- Cabelo ÚNICO: curto escuro texturizado, mais volume e leve ondulação/franja curta em cima, laterais curtas; linha do cabelo natural.
- Rosto natural: maxilar definido e fino, nariz reto, sobrancelhas grossas, lábios finos, pele com sombreamento suave.
- Camisa gola V com friso contrastante, faixas finas nos ombros, punhos das mangas com friso; caimento solto e natural.
- Calção preto médio com número; meiões pretos altos acima da panturrilha com detalhe; joelho/canela visíveis.
- Chuteira ÚNICA: perfil baixo, afilada, cor sólida (troca só a cor).
- Pose de vitrine: em pé, braços para trás. Fundo: vestiário com camisas penduradas (para menus).
- NÃO copiar marcas, escudos, patrocinadores nem o texto "Anúncios".
