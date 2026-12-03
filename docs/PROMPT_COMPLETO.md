# RUMO AO ESTRELATO — Prompt completo do projeto (consolidado)

Este arquivo reúne o pedido original do dono e TODAS as decisões tomadas depois, na ordem. Onde houver conflito,
a decisão mais recente prevalece. Documentos detalhados de cada parte estão indicados.

## 1. Pedido original do dono (texto integral)

> ATENÇÃO ANTES DE EXECUTAR LEIA COM ATENÇÃO CLAUDE CRIE UM JOGO DE FUTEBOL CHAMADO RUMO AO ESTRELATO PELO GODOT 4.7 ESSE JOGO SERA PRODUZIDO EM 3D O JOGO CONTARA COM AS REGRAS NORMAIS DE FUTEBOL CONTANDO COM FALTAS ESCANTEIOS PÊNALTIS QUERO QUE SEJA ADICIONADO TODAS AS POSIÇÕES INCLUSIVE GOLEIRO A CEMERA DO JOGO SERA EM PRIMEIRA PESSOA QUERO QUE MODELE E ADICIONE VARIOS TIPOS DE CORTES DE CABELO, CHUTEIRAS, DIVERSAS FACES  CRIE E MODELE JOGADORES EM 3D OS JOGADORES EM 3D ADICIONE AS ANIMAÇÕES CRIADO POR VOCE OU USADA DO MIXAMO OU OUTRO SITE O JOGO SERA CRIADO PARA O GODOT 4.7 VOCE PODE ADICIONE CAMPOS MODELADOS EM 3D CRIADO POR VOCE OU USADO DE SITES GRATIS COM TORCIDAS ADICIONE VARIAS LIGAS VARIOS PAISES PARA O JOGADOR ESCOLHER CRIE TAMBEM TIMES GENÉRICOS PARECIDO COM OS ORIGINAIS NO MODO CARREIRA ADICIONE OPÇÃO DE FICAR ASSISTINDO A PARTIDA EM QUANTO O TECNICO NAO TE COLOCA NO TIME NO COMEÇO DO MODO CARREIRA QUERO UMA TIPO DE FILME ONDE O JOGADOR COMEÇARÁ CRIANÇA JOGANDO EM UM CAMPO DE TERRA E UM OLHEIRO TE CHAMA PRA ACINAR UM CONTRATO COM UM TIME LOCAL DA NACIONALIDADE QUE ELE ESCOLHEU LEMBRANDO QUE O JOGADOR TEM QUE JOGAR NO MINIMO DOS 15 AOS 17 NA BASE ANTES DE ASSINAR UM CONTRATO PROFISSIONAL QUANDO ELE ASSINAR O CONTRATO PROFICIONAL MOSTRE UM VIDEO DO JOGADOR COM O TECNICO SENDO APRESENTADO NO CLUBE ADICIONE VARIOS SISTEMA NO JOGO COMO Características DO JOGADOR COMO EQUILIBRADO, AGIL E ETC COLOQUE UMA JOGABILIDADE FLUIDA COM CAMERA EM PRIMEIRA PESSOA PARA O JOGADOR PARA O GOLEIRO COM O MODO ANTE ENJOAO NAO ESQUECA DO MODO CARREIRA TÉCNICO ONDE VOCE TEM METAS PARA CUMPRIR RENOVAR CONTRATOS VENDER OU COMPRAR JOGADORES E SE FOR MAL VOCE SERA DEMITIDO CRIE UM HUD MOBILE E UM COM A OPCAO DE JOGAR NO CONTROLE OS HUD CRIE DE FORMA CONFORTÁVEL NAO ESQUECA DE ADICONAR DRIBLES, COMEMORAÇÕES TUDO QUE TENHA EM UM FOOTBOL REAL OS CAMPEONATOS QUERO IGUAL DA VIDA REAL O JOGADOR PODE SER CONVADO PELA SUA SELEÇÃO DE NACIONALIDADE O JOGAROR PODERA ESCOLHER O TEMPO DE DURAÇÃO DAS PARTIDAS ANTES DE INICIAR ELA EXEMPLO J 10 MINUTOS DE PARTIDA SENDO 5 MINUTOS CADA TEMPO E SE TIVER PRORROGAÇÃO 5 MINUTOS DIVIDIDO EM CADA TEMPO CRIE TAMBEM O SISTEMA DE UPGRADE DO JOGADOR ONDE ELE POSSA EVOLUIR DE FORMA EQUILIBRADA PRA EVOLUIR TEM O SISTEMA DE NOTAS EM TREINAMENTOS COMO FALTA,PÊNALTIS E ETC ADICIONE MENSAGENS DO TECNICO SE O JOGADOR JOGAR MAL OU BEM ELE PODERA RESPONDER ASSIM GANHANDO OU PERDENDO CONFIANÇA DO TECNICO CRIE UM MENU PARA A PESSOA NAO PRECISAR JOGAR SO EM PRIMEIRA TENDO VARIAS OPCAO DE AJUSTE DE CAMERA APROVEITA E CRIE VARIOS AJUSTE COMO GRÁFICOS DIVIDE AS FUNÇÃO EM VARIOS AGENTES ESPECIALISTAS EM JOGOS CADA UM COM UMA FUNÇÃO ISSO E ESTREMAMENTE IMPORTANTE CADA FUNÇÃO SER DESENVOLVIDO POR UM AGENTE ESPECIFICO UM SO PRA MODELAR UM SO PRA CRIACAO DOS MENUS E ETC NO JOGO UMA APENAS PRA MODELAR UMA APENAS PARA CRIAR OS MENUS ETC A CADA SESSÃO APENAS 1 AGENTE APENAS 1  TRABALHA PRA NAO DEIXAR SERVIÇO Incompleto TORNANDO UM JOGO DE PADRÃO UNICO E BEM FEITO O JOGO SERA LANÇADO PARA MOBILES INICIALMENTE ENTAO DEIXE O JOGO NO MAXIMO COM 2Gb MEMORIA E BEM OTIMIZADO QUERO O ARQUIVO FINAL POREM ME DE ARQUIVOS PARA IR TESTANDO O JOGO QUANDO ESTIVER JOGAVEM QUAL QUER CORRIGIMOS DEPOIS.

## 2. Decisões e pedidos posteriores do dono (em ordem)

1. **Modelos de referência (Meshy)**: usar os GLBs enviados como referência; a fisionomia deveria mudar com a idade.
   → *Substituído pelas decisões 8 e 11.*
2. **Prints de UI** (`referencias/telas/tela_1..7.jpg`) para inspirar menus (sem copiar marca/anúncios) e vídeo de
   referência do controle do goleiro. → `docs/REFERENCIAS.md`
3. **Modo Treinador detalhado** (Partes 1–5: elenco, mercado, tática, treinos, administração, notícias/imprensa,
   competições; partidas e cerimônias 3D; técnico na beira do campo; sistemas especiais; integração 2D↔3D).
   Regras: analisar antes, não recriar do zero, não apagar funcionalidades, fonte única de dados, desenvolver por etapas.
   → `docs/MODO_TREINADOR.md`
4. **Orçamento**: jogo completo até **1,5 GB** de armazenamento (teto, não meta); qualidade primeiro; compressão
   inteligente; RAM ≤ 2 GB. → `docs/ORCAMENTO.md`
5. "Pode ficar mais pesado" (prioridade à qualidade dentro do teto).
6. **Reformulação completa dos jogadores por script** (15–25 mil triângulos, cabelos com mechas, chuteiras 10–20 mil,
   rostos com identidade, uniforme com geometria, Skeleton3D/Skin). → feito (`docs/HANDOFF.md` [3D]).
7. **Um só cabelo e uma só chuteira**, variando só a cor; **modelo-alvo do jogador**:
   `referencias/telas/modelo_jogador_alvo.jpg`.
8. **Decisão atual sobre modelos**: **sem personalização de visual e sem envelhecimento visual**. Os jogadores por
   script ficam só como **placeholder de teste**. O dono criará **5 modelos 3D** (até ~50 MB cada) e enviará no
   final; pasta fácil `assets/jogadores_dono/` + importador automático + verificação/correção dos movimentos.
   **Tela "ESCOLHA SEU JOGADOR"** (`referencias/telas/selecao_jogador.jpg`). → `docs/MODELOS_DO_DONO.md`
9. **Colegas e adversários**: decisão delegada ao coordenador → todos usam os 5 modelos; o modelo do usuário é
   exclusivo no time dele. → `docs/MODELOS_DO_DONO.md`
10. **Etapa 12 — Reformulação completa dos menus e do HUD** (após concluir as etapas em andamento): identidade
    visual original; HUD de ataque e de defesa com todas as ações; modo jogador = botão contextual TOQUE DE BOLA,
    modo técnico = TROCA DE JOGADOR; bolas paradas desenhando a trajetória com o dedo; HUD diferente no próprio campo
    × campo adversário. Referências funcionais em `referencias/hud/`. → `docs/ETAPA_12_MENUS_HUD.md`
11. **Tudo feito por agentes especialistas**, um por vez.

## 3. Regras de trabalho
- Um agente especialista por etapa, **apenas 1 trabalhando por vez**; o coordenador revisa, envia ao GitHub e mostra capturas.
- Godot 4.7, renderer Mobile, Android primeiro + controle; RAM ≤ 2 GB; armazenamento ≤ 1,5 GB.
- Não recriar do zero, não apagar funcionalidades, não quebrar APIs; testes automáticos (`tools/check.sh`) e
  capturas em cada etapa. Contrato entre agentes: `docs/ARQUITETURA.md`; registro de cada agente: `docs/HANDOFF.md`.
- Entregar arquivos de teste (APK) quando jogável e o arquivo final.

## 4. Etapas
| # | Etapa (agente especialista) | Situação |
|---|---|---|
| 1 | Núcleo/base do projeto | concluída |
| 2 | Dados: ligas, países, times, competições | concluída |
| 3 / 3B / 3D | Modelagem (jogadores, estádios, torcida); reformulação dos jogadores | concluída (jogadores = placeholder) |
| 3E | Pasta e importador dos 5 modelos do dono | concluída |
| 4 | Animações (75 ações) | concluída |
| 5 / 5B | Gameplay e IA da partida + ajustes | concluída |
| 6 | Câmera e conforto (1ª pessoa, anti-náusea, cinemáticas) | concluída |
| 7 | UI/UX (menus, configurações, HUDs, seleção de jogador) | concluída |
| 8 | Carreira de Jogador | **em andamento** |
| 9A / 9B / 9C | Modo Treinador: sistemas, telas 2D, integração 3D | a fazer |
| 10 | Áudio | a fazer |
| 12 | Reformulação dos menus e HUD | a fazer |
| 11 | QA, otimização e build (APK de teste e final) | a fazer |
| — | Inserir os 5 modelos do dono e corrigir movimentos | quando o dono enviar |
