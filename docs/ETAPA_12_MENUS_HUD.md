# ETAPA 12 — Reformulação completa dos menus e do HUD (pedido do dono; NÃO iniciar antes de concluir as etapas em andamento)

Ordem acordada: 8 Carreira de Jogador → 9A/9B/9C Modo Treinador → 10 Áudio → **12 Menus & HUD (esta)** → 11 QA/Otimização/APK final
(a Etapa 11 fica por último para que o teste final e o APK já incluam a nova interface).

Referências FUNCIONAIS em `referencias/hud/` (usar para entender as funções; NÃO copiar design, cores, círculos,
posições, painéis, fontes; não reproduzir anúncios nem marcas):
- `hud_campo_defensivo.jpg` / `_anotado.jpg` (dono escreveu "DEFESA jogador"): HUD com a posse **no próprio campo**:
  TOCAR, PASSE FUNDO, DESPEJE (chutão de alívio no lugar do chute), CORRER & HABILIDADES TÉCNICAS.
- `hud_ataque_editor.jpg`: editor do HUD, aba ATAQUE — joystick (modo Livre/Fixo), opacidade, tamanho, restaurar, confirmar;
  botões TOCAR, PASSE FUNDO, CHUTAR, CORRER & HABILIDADES.
- `hud_defesa_editor.jpg`: aba DEFENDER — SUBSTITUIR (trocar jogador), PRESSIONAR, CARRINHO, CORRER.
- `tutorial_defender.jpg`: tutorial com "Mover", "Teammate Press" (deslizar para cima = pressão do companheiro),
  "Hold To Press" (segurar = pressionar).
- `bolas_paradas_desenhar_linha.jpg`: "COLOCAR O CHUTE" — escanteio, pênalti e tiro livre **desenhando uma linha com o dedo**.

## Escopo
1. Identidade visual 100% original (fontes esportivas modernas livres, títulos, botões, ícones próprios, painéis,
   animações e transições) para: menu principal, partida rápida, amistoso, seleção de times, seleção de jogadores,
   configurações (câmera, controles, gráficos, áudio, idioma), pausa, resultados. Preservar rotas/APIs/Settings.
2. HUD de ATAQUE: chute normal, chute forte, chute colocado, cavadinha, finta de chute, passe normal, passe em
   profundidade, passe alto, lançamento, dribles/habilidades (gestos), corrida.
   HUD de DEFESA: movimentação, pressionar (segurar), pressão do companheiro (gesto), carrinho, troca de jogador (conforme modo).
3. **Modo JOGADOR: o botão contextual = TOQUE DE BOLA. Modo TÉCNICO/time: o botão contextual = TROCA DO JOGADOR CONTROLADO.**
4. Bolas paradas (escanteio, pênalti, falta/tiro livre): desenhar a trajetória com dedo/mouse (e equivalente no
   controle); direção, curva e intensidade derivadas do traço e aplicadas DE VERDADE na física (`kick_solver`).
5. Dois estados visuais independentes de ataque/defesa: **jogador no próprio campo** × **no campo adversário**
   (pela posição real e direção de ataque do time, corrigido na troca de lado do intervalo/prorrogação). Ex.: no
   próprio campo o botão de chute vira DESPEJE (alívio).
6. Editor do HUD por aba (ataque/defesa): modo do joystick (livre/fixo), opacidade, tamanho, posição; restaurar padrão.
7. Tutoriais ilustrados dos controles (ataque, defesa, bolas paradas).
8. Testar toda a interface dentro do jogo (testes automatizados + capturas + MatchBot usando o HUD de toque).

## Referências atualizadas pelo dono (estados exatos do HUD) — `referencias/hud/`
| Arquivo | Modo | Situação | Botões |
|---|---|---|---|
| `treinador_bola_na_defesa.jpg` | Treinador | com a bola no próprio campo | TOCAR, PASSE FUNDO, DESPEJE, CORRER & HABILIDADES |
| `treinador_bola_no_ataque.jpg` | Treinador | com a bola no campo adversário | TOCAR, PASSE FUNDO, CHUTAR, CORRER & HABILIDADES |
| `treinador_bola_com_adversario.jpg` | Treinador | adversário com a bola | **SUBSTITUIR (troca de jogador)**, PRESSIONAR, CARRINHO, CORRER |
| `jogador_bola_na_defesa.jpg` | Jogador | com a bola no próprio campo | TOCAR, PASSE FUNDO, DESPEJE, CORRER & HABILIDADES |
| `jogador_bola_no_ataque.jpg` | Jogador | com a bola no campo adversário | TOCAR, PASSE FUNDO, CHUTAR, CORRER & HABILIDADES |
| `jogador_sem_bola.jpg` | Jogador | sem a bola | PRESSIONAR, CARRINHO, CORRER (**sem** botão de troca — o jogador controla só ele) |
Também: nome do jogador controlado com marcador acima da cabeça e círculo no chão com seta de direção; joystick
flutuante à esquerda. Seguir esses ESTADOS e FUNÇÕES com design próprio (não copiar círculos/cores/ícones).
