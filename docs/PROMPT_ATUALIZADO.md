# RUMO AO ESTRELATO — Prompt atualizado (versão única com todas as alterações)

Crie um jogo de futebol 3D chamado **RUMO AO ESTRELATO** no **Godot 4.7** (renderer Mobile), lançado inicialmente para
**celulares Android**, também jogável com **controle**. Leia tudo com atenção antes de executar.

## Organização do trabalho
- Divida o desenvolvimento em **agentes especialistas em jogos**, cada um com UMA função (base, dados, modelagem,
  animação, gameplay/IA, câmera, UI/HUD, carreira de jogador, modo treinador, áudio, QA/otimização/build).
- **Apenas 1 agente trabalha por vez**, para não deixar serviço incompleto e manter um padrão único e bem feito.
- Analise o projeto antes de cada etapa. **Não recrie do zero, não apague funcionalidades, não substitua sistemas que
  já funcionam.** Uma única fonte de dados. Testes automáticos e capturas em cada etapa.
- Entregue **arquivos de teste (APK)** quando estiver jogável e o **arquivo final**.

## Desempenho e tamanho
- Armazenamento: o jogo completo pode ter **até 1,5 GB** (teto, não meta). **Qualidade primeiro**, com compressão
  inteligente (texturas ETC2/ASTC, áudio Ogg), LOD por distância, recursos compartilhados, nada duplicado.
- Memória RAM: **no máximo 2 GB** (alvo < 1 GB na partida). FPS estável. Presets gráficos baixo/médio/alto/ultra.

## Partida
- Regras reais de futebol: faltas, cartões, escanteios, laterais, tiro de meta, pênaltis, impedimento, mão na bola,
  vantagem, substituições (até 5), acréscimos, prorrogação e disputa de pênaltis.
- **Todas as posições, inclusive goleiro** (controle do goleiro com mergulho por direção, câmera lenta curta opcional
  e indicador de trajetória).
- Jogabilidade fluida, dribles, carrinhos, cabeceios, comemorações — tudo que existe no futebol real. IA de time e de
  jogador com táticas.
- **Duração escolhida antes da partida** (ex.: 10 min = 5 + 5; prorrogação de 5 min dividida em dois tempos).
- Estádios modelados em 3D com torcida, e campo de terra para a introdução da carreira.

## Câmera
- **Primeira pessoa como padrão**, para jogador de linha e para goleiro, com **modo anti-enjoo**.
- Menu com vários ajustes e outros modos de câmera (3ª pessoa, TV, dinâmica, alta/tática, treinador, banco, espectador).
- Cinemáticas: entrada em campo, escalações, replay, comemoração, troféu, apresentação de contratação e a intro.

## Jogadores (modelos 3D)
- **O dono vai criar 5 modelos 3D** (até ~50 MB cada) e enviar no final do projeto. Deixe a pasta
  `assets/jogadores_dono/` pronta (`jogador_1.glb` … `jogador_5.glb`, com guia), com importação automática, ligação do
  esqueleto às animações (Mixamo/Blender/Unreal etc.), troca de cor do uniforme, LOD e ferramenta que verifica e gera
  capturas dos movimentos para corrigir.
- Até os modelos chegarem, usar **placeholders gerados por script apenas para testes**.
- **Sem personalização de visual** (cabelo, rosto, pele, chuteira) e **sem mudança de visual com a idade** (a idade
  continua valendo nos dados: atributos, auge, declínio, aposentadoria).
- **Tela "ESCOLHA SEU JOGADOR"**: os 5 jogadores em 3D lado a lado no gramado, poses diferentes, mesmo uniforme.
- Todos os jogadores do jogo usam os 5 modelos (variando uniforme, número e nome); o modelo escolhido pelo usuário é
  **exclusivo no time dele**.
- Animações criadas ou do Mixamo: corrida, passes, chutes, dribles, cabeceio, goleiro, carrinho, comemorações etc.

## Mundo e competições
- **Várias ligas e países** para escolher, **times genéricos parecidos com os originais** (sem marcas reais).
- **Campeonatos iguais aos da vida real** (ligas, copas, competições continentais, seleções).

## Carreira de Jogador
- **Escolha do jogador** (tela acima), nome, **nacionalidade**, **posição (todas, inclusive goleiro)** e
  **características** (Equilibrado, Ágil, Finalizador, etc.).
- **Filme de introdução**: o jogador criança jogando num **campo de terra**; um **olheiro** o convida para assinar com um
  **time local da nacionalidade escolhida**.
- **Base obrigatória dos 15 aos 17 anos** antes do contrato profissional.
- Ao assinar o contrato profissional: **vídeo do jogador sendo apresentado com o técnico** no clube.
- **Sistema de upgrade** equilibrado, com **notas em treinamentos** (falta, pênalti, finalização, passe etc.).
- **Mensagens do técnico** quando joga bem ou mal; o jogador **responde**, ganhando ou perdendo **confiança**.
- Opção de **assistir à partida do banco** enquanto o técnico não o coloca.
- **Convocação para a seleção** da sua nacionalidade.
- Calendário, propostas e transferências, estatísticas, prêmios, troféus e aposentadoria.

## Carreira de Técnico (detalhes em `docs/MODO_TREINADOR.md`)
- **Metas** da diretoria, **renovação de contratos**, **compra e venda de jogadores**, empréstimos, finanças; se for mal,
  **é demitido**; propostas de outros clubes.
- Elenco, central tática com editor visual, treinos, notícias e coletivas, base, personalidade dos jogadores, crises,
  rivalidades, evolução do técnico, mercado inteligente da IA.
- Partidas 3D com o técnico na beira do campo, substituições e mudanças táticas durante o jogo, cerimônias.
- 2D para gestão; 3D para partidas, treinos e apresentações; tudo integrado.

## Menus e HUD (Etapa 12 — reformulação, detalhes em `docs/ETAPA_12_MENUS_HUD.md`)
- **Identidade visual 100% original** (fontes esportivas, títulos, botões, ícones, painéis, animações e transições)
  para menu principal, partida rápida, amistoso, seleção de times e de jogador, configurações (câmera, controles,
  gráficos, áudio, idioma), pausa e resultados. Referências só como inspiração de função e qualidade.
- **HUD mobile e HUD de controle**, confortáveis.
- **Ataque**: chute normal, forte, colocado, cavadinha, finta de chute, passe normal, em profundidade, alto,
  lançamento, dribles/habilidades e corrida.
- **Defesa**: movimentação, pressionar, pressão do companheiro, carrinho e troca de jogador (conforme o modo).
- **Modo jogador: botão contextual = TOQUE DE BOLA. Modo técnico: botão contextual = TROCA DO JOGADOR CONTROLADO.**
- **Bolas paradas** (escanteio, pênalti, falta): **desenhar a trajetória com o dedo/mouse**, controlando direção,
  curva e força — e isso muda a bola de verdade.
- **HUD muda conforme a posição no campo**: no **próprio campo** × no **campo adversário** (ex.: chute vira "despeje"),
  independente de ataque/defesa e correto na troca de lado.
- Editor do HUD (modo do joystick, opacidade, tamanho, posição) e tutoriais de controle.

## Áudio
- Sons de bola e jogadores, apito, torcida reagindo, cânticos, música dos menus, narração/comentários.

## Ordem das etapas
1–7 concluídas (base, dados, modelos, animações, partida, câmera, menus) · 3E pasta dos modelos concluída ·
**8 Carreira de Jogador (em andamento)** → 9A/9B/9C Modo Treinador → 10 Áudio → 12 Reformulação de menus e HUD →
11 QA, otimização e APK final → inserir os 5 modelos do dono e corrigir os movimentos.
