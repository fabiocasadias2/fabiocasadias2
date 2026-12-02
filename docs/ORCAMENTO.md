# Orçamento de tamanho e qualidade (decisão do dono — prevalece sobre a seção 11 da ARQUITETURA onde houver conflito)

- **Armazenamento:** o jogo completo (APK/AAB + dados) pode ocupar **até 1,5 GB**. É um TETO, não uma meta.
- **Qualidade primeiro:** NÃO fazer otimizações agressivas que prejudiquem o visual. Permitido e desejado:
  modelos 3D detalhados e realistas, texturas de boa resolução (2048² para personagens/estádio quando fizer diferença,
  1024² no geral), estádios e ambientes completos, animações, uniformes e acessórios detalhados, efeitos visuais e
  iluminação de qualidade, sons, músicas e narração, interfaces 2D modernas.
- **Regras:**
  1. Orçamento máximo de 1,5 GB para o jogo completo.
  2. Priorizar qualidade gráfica E desempenho (FPS estável).
  3. Não reduzir a qualidade dos modelos 3D sem necessidade.
  4. Compressão inteligente: texturas VRAM ETC2/ASTC (mipmaps), áudio Ogg Vorbis/QOA conforme o caso.
  5. Sem arquivos duplicados nem recursos desnecessários (referências de alta em `referencias/` não entram no build).
  6. Otimizar RAM e processamento durante a partida.
  7. **Armazenamento ≠ RAM.** A meta de RAM continua: ≤ 2 GB no aparelho (alvo prático < 1 GB na partida).
  8. Manter boa taxa de FPS mesmo com modelos detalhados: LOD por distância (o LOD0 detalhado é para quem está perto da
     câmera / menus / cutscenes), impostores/LOD baixo para longe, instâncias compartilhando malhas e texturas.
- Os presets gráficos (baixo/médio/alto/ultra) escalam a qualidade em tempo de execução; os assets em si podem ser ricos.
- Orçamentos de triângulos revisados (guia, não teto rígido): jogador LOD0 até ~15–20k tris (menu/cutscene/close),
  LOD1 ~5k, LOD2 ~1,5k; estádio até ~300k tris no preset alto (com LOD/oclusão), torcida instanciada.
