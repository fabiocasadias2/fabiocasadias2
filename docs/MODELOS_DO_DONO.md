# Modelos 3D do dono + seleção de jogador (DECISÃO DO DONO — prevalece sobre seções anteriores de modelos/aparência)

1. **Sem personalização de visual e sem envelhecimento visual.** Remover do jogo (UI e fluxo da carreira) a escolha de
   cabelo/rosto/pele/chuteira e a mudança de fisionomia por idade. A idade continua existindo nos DADOS (carreira,
   atributos, aposentadoria), só não altera mais o modelo.
2. **Não gerar mais jogadores por script como produto final.** O gerador procedural (`scripts/models/chargen/`) fica
   apenas como **placeholder para testes** enquanto os modelos do dono não chegam.
3. **O dono vai criar 5 modelos 3D** (até ~50 MB cada) e enviará no final do projeto. Precisamos:
   - Uma pasta fácil: `assets/jogadores_dono/` com `LEIA-ME.md` explicando formato (GLB/glTF preferido, FBX aceito),
     escala (1 unidade = 1 m, ~1,80 m), orientação (olhando para +Z ou −Z, documentar), pose (T ou A), esqueleto
     (humanoide padrão Mixamo/Blender; mapeamento automático para os 19 ossos do contrato), materiais/texturas.
     Arquivos `jogador_1.glb` … `jogador_5.glb` (+ opcional `jogador_N.json` com nome/apelido/ajustes).
   - Um importador/adaptador que detecte os arquivos, faça o mapeamento de ossos (retarget) para o contrato
     (Hips…FootL/R) para que as 75 animações funcionem, gere LODs/compressão de textura para mobile, troque as cores
     do uniforme (máscara/material da camisa, calção, meião) e caia no placeholder se o arquivo não existir.
   - Ferramenta de verificação (`tools/check_modelos_dono.sh`) que relata problemas (ossos faltando, escala, triângulos,
     tamanho de textura) e gera capturas das animações para corrigir os movimentos.
4. **Tela "ESCOLHE O TEU JOGADOR"** (referência: `referencias/telas/selecao_jogador.jpg`, inspirar sem copiar marca):
   os 5 jogadores em 3D lado a lado no gramado de um CT/estádio, cada um em uma pose de vitrine diferente, todos com o
   mesmo uniforme; título grande ao fundo, faixa com o título, botão voltar, indicador de página, destaque/zoom do
   selecionado, confirmação. Toque e controle. Escolha salva na carreira de jogador (`appearance.model_id` 1..5).
   Os demais jogadores do jogo usam os mesmos 5 modelos (variação por uniforme/número) até haver outra decisão.

## Decisão sobre colegas e adversários (dono delegou ao coordenador)
- TODOS os jogadores do jogo usam os 5 modelos do dono, atribuídos de forma determinística pelo id do jogador
  (`model_id = 1 + hash(player_id) % 5`), variando uniforme, número e nome.
- O modelo escolhido pelo usuário é EXCLUSIVO no time dele: nenhum colega usa o mesmo modelo; os colegas se
  distribuem entre os outros 4 (evita "clones" do protagonista).
- Desempenho: cada modelo é carregado UMA vez e compartilhado (malha/texturas/materiais); LOD1/LOD2 gerados no
  import (LOD0 só perto da câmera, em menus e cinemáticas); cor do uniforme por parâmetro de material/instância.
- Goleiros e árbitros: mesmos modelos com o uniforme próprio. Técnicos: placeholder até haver modelo próprio.
- Enquanto os arquivos não existirem, cai no placeholder procedural (`scripts/models/chargen/`).
