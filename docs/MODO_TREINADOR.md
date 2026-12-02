# MODO TREINADOR (Carreira de Técnico) — especificação do dono + plano de implementação

Documento OBRIGATÓRIO para: Agente 5 (Gameplay & IA), Agente 6 (Câmera), Agente 7 (UI/UX) e os agentes
9A/9B/9C (Carreira de Técnico). Ele SUBSTITUI e amplia a seção 10 da ARQUITETURA.

Regras do dono (valem para todos):
- Analisar a estrutura atual antes de desenvolver. **Não recriar do zero, não apagar funcionalidades, não substituir
  sistemas que já funcionam.** Integrar à arquitetura existente (GameData.world, CompetitionRunner, MatchSimulator,
  Progression, SquadGenerator, SaveSystem, SceneRouter, PlayerAvatar/PlayerAnimator, CharacterFactory).
- 2D para menus/gestão/informação; 3D para partidas, estádios, jogadores, treinos e apresentações.
- **Uma única fonte de dados**: `GameData.world` (players, teams, managers, comps). Nada de jogadores duplicados,
  nada de transferência inconsistente, nenhuma notícia que contradiga o que aconteceu.
- A IA dos clubes decide de forma coerente; toda decisão do treinador tem consequência.
- Realismo, profundidade, interface moderna e intuitiva (seguir o estilo de `referencias/telas/`), identidade própria.

---------------------------------------------------------------------------------------------------
## Especificação do dono (resumo fiel)

### Parte 1 — 2D
- **Elenco**: titulares/reservas, banco, capitão, funções dos jogadores, moral, condição física, desempenho, estatísticas individuais.
- **Mercado**: comprar/vender, empréstimo com opção de compra, negociação salarial, renovação, jogadores livres,
  propostas de outros clubes, jogadores insatisfeitos querendo sair, negociações automáticas entre clubes da IA.
- **Central tática**: 4-3-3, 4-4-2, 4-2-3-1, 3-5-2 e outras; editor visual de posicionamento; pressão alta/média/baixa;
  linha defensiva; posse x contra-ataque; estratégias ofensivas/defensivas; instruções individuais; táticas personalizadas.
- **Treinos**: físico, finalização, passe, defesa, tático, individual, recuperação; evolução de atributos.
- **Administração**: orçamento de transferências, folha salarial, objetivos e confiança da diretoria, renovação do contrato
  do treinador, demissão, finanças.
- **Notícias e imprensa**: notícias, coletivas, entrevistas, rumores, notícias de jogadores, resultados de outros clubes, crises.
- **Competições e calendário**: nacionais, copas, internacionais, classificação, artilharia, estatísticas, calendário, histórico.

### Parte 2 — 3D
- **Partidas 3D** com jogadores modelados, animações (corrida, passe, chute, drible, goleiro), torcida, comemorações.
- **Treinador na beira do campo**: acompanha, comemora, reage a lances, orienta, reage a substituições, frustração.
- **Treinos 3D**: finalização, passe, físico, goleiros, coletivos, táticos.
- **Apresentação**: entrada em campo, apresentação das escalações, atmosfera, comemoração de títulos, entrega de troféus,
  apresentação de novas contratações.
- **Interações na partida**: substituições, mudanças táticas e de formação, instruções, "segurar resultado" / "buscar vitória".

### Parte 3 — Sistemas especiais
Reputação do treinador; propostas de outros clubes (trocar de clube); personalidade dos jogadores (ambição, liderança,
lealdade, profissionalismo, temperamento); crises no elenco (insatisfeitos, conflitos, disputa por posição, pedidos de
saída); categorias de base (descobrir, desenvolver, promover); rivalidades (clássicos com mais pressão e reação da torcida);
diretoria (metas, cobranças, reuniões, avaliações); evolução do treinador (XP, habilidades, especialidades táticas);
mercado inteligente (todos os clubes negociam conforme necessidade e finanças); histórico profissional.

### Parte 4 — Integração 2D ↔ 3D
Escalação do menu → posições corretas no campo 3D; tática do menu → comportamento da IA na partida; substituições na
partida → atualizam o elenco; treinos → atributos e desempenho; resultados → classificação, estatísticas, diretoria;
transferências → elencos de todos os clubes.

---------------------------------------------------------------------------------------------------
## Plano por etapas (um agente por vez)

### Etapa 9A — Núcleo de sistemas (sem UI) — `scripts/career/manager/`
Arquivos NOVOS:
- `manager_career.gd` (ManagerCareer): estado da carreira em `GameState.career` (clube, contrato, reputação, XP/habilidades,
  histórico), laço semanal (treino → partida → pós-jogo → mercado → diretoria → notícias), integração com
  `CompetitionRunner.advance_week`.
- `career_events.gd` (CareerEvents): **registro único de fatos** (resultado, gol, lesão, transferência, demissão, crise...).
  Notícias, imprensa e rumores são gerados SÓ a partir desses fatos → nunca contradizem o jogo.
- `tactics.gd` (TacticsData): formação, posições editáveis por slot, pressão, linha defensiva, largura, ritmo, posse x contra-ataque,
  mentalidade (defender resultado ↔ buscar vitória), instruções individuais, papéis/funções, cobradores, capitão; presets salvos.
- `squad_manager.gd`: escalação/banco/capitão/funções, moral, condição física, forma, insatisfação e disputa por posição.
- `transfer_market.gd`: compras, vendas, empréstimos com opção de compra, livres, negociação salarial (propostas/contrapropostas
  com aceitação baseada em valor, ambição, reputação do clube, minutos esperados), renovações, cláusulas; **validação atômica**
  (janela aberta, orçamento, folha, limite de elenco, jogador não pode estar em dois clubes); usa `CompetitionRunner.transfer_player`.
- `ai_transfers.gd`: mercado inteligente dos clubes da IA (carências por posição, idade, finanças, reputação).
- `club_finance.gd`: orçamento de transferências, folha salarial, receitas (bilheteria, TV, premiações, vendas) e despesas.
- `board.gd`: metas da temporada por prestígio do clube, confiança da diretoria e da torcida, reuniões/avaliações, renovação do
  treinador, demissão, propostas de outros clubes conforme reputação.
- `personality.gd`: ambição, liderança, lealdade, profissionalismo, temperamento (gerados para TODOS os jogadores de forma
  determinística; migração de saves antigos), efeitos em moral, evolução, crises e negociações.
- `training_plan.gd`: plano semanal (físico, finalização, passe, defesa, tático, individual, recuperação) → `Progression`,
  condição física, risco de lesão, familiaridade tática.
- `youth_academy.gd`: olheiros, descoberta de promessas, desenvolvimento, promoção.
- `manager_progression.gd`: XP e árvore de especialidades do treinador (ex.: Motivador, Estrategista, Formador de Base,
  Negociador, Disciplinador) com bônus reais.
- `press.gd` e `news.gd`: coletivas/entrevistas com respostas que afetam moral/diretoria/torcida; manchetes, rumores e crises.
Arquivos MODIFICADOS (com cuidado, só acréscimos): `scripts/data/squad_generator.gd` (personalidade), `match_simulator.gd`
(efeito da tática/moral/condição física na simulação), `competition_runner.gd` (ganchos de transferência/finanças se faltarem),
`save_system.gd` (migração de versão), `game_state.gd`.
Testes: `tests/test_manager.gd` — temporada inteira simulada como treinador: sem jogadores duplicados, elencos válidos,
finanças consistentes, notícias coerentes com eventos, demissão quando metas falham, IA negociando.

### Etapa 9B — Telas 2D — `scenes/career/manager/` + `scripts/ui/manager/`
Hub do treinador (estilo cartões da tela_2), elenco, central tática com **editor visual arrastável**, mercado/negociação
(estilo tela_5), treinos, finanças, diretoria, notícias/imprensa, calendário mensal (estilo tela_4), classificação/artilharia,
histórico, perfil do treinador e habilidades. Usa o tema e componentes do Agente 7 (UI).

### Etapa 9C — Integração 3D
- Partida: escalação/tática → posições e comportamento da IA (motor do Agente 5 expõe `TeamAI.apply_tactics(TacticsData)`);
  **painel de gestão na partida** (substituições, formação, mentalidade, instruções) que atualiza o elenco; **técnico na beira
  do campo** (CharacterFactory + PlayerAnimator: apontar, gesticular, comemorar, lamentar, reagir a substituição).
- Cerimônias: entrada em campo + apresentação das escalações, comemoração e entrega de troféu, apresentação de contratação
  (reaproveita a cena de apresentação da carreira de jogador).
- Treinos 3D: cenas no `ct_treino` com jogadores executando finalização/passe/físico/goleiros/coletivo/tático.
- Modo "assistir": o treinador pode assistir à partida 3D inteira ou em destaques, ou simular.

### Requisitos para agentes anteriores (preparar o terreno)
- **Agente 5 (Gameplay & IA)**: a IA tática deve ler TacticsData (formação, posições customizadas por slot, pressão, linha,
  largura, ritmo, posse/contra-ataque, mentalidade, instruções individuais) e permitir mudar tudo durante a partida; suportar
  `control_mode: "team"` e `"spectate"` com o treinador; substituições reais (até 5) refletidas no MatchResult; posicionar e
  animar o técnico na área técnica; entrada dos times em campo.
- **Agente 6 (Câmera)**: câmeras cinemáticas para entrada em campo, escalações, troféu e apresentação de contratação; câmera
  de "visão do treinador" à beira do campo.
- **Agente 7 (UI)**: componentes reutilizáveis (cartão de jogador com OVR, listas ordenáveis, campo tático 2D arrastável, radar
  de atributos, diálogos de negociação, calendário) para a Etapa 9B.
