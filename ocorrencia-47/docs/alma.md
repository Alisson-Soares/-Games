# ALMA — Ocorrência 47 (Fonte de Verdade do Projeto)

> **Propósito:** Este documento é o banco de regras central de **Ocorrência 47** (Godot 4.7, 3D Low Poly). Toda arquitetura, código, arte e áudio deve obedecer às diretrizes abaixo.

---

## 1. Identidade e O Que o Jogo Deve Ser
* **Premissa:** Um operador/mergulhador de resgate endividado sai para o mar em névoa densa, em um barco de resgate, para cumprir contratos de busca e salvamento — enquanto algo desconhecido nas profundezas rompe a linha que o liga à segurança.
* **Gênero e Tom:** Resgate marítimo tenso + terror psicológico/atmosférico + progressão por contratos (sessões-alvo de **6–10 minutos**). O mar deve parecer **grande, frio e indiferente**, nunca acolhedor.
* **Estética:** 3D *Low Poly* facetado (*flat shading*), visibilidade curta, névoa dinâmica, iluminação contrastada (relâmpagos, faróis, bioluminescência) e leitura ambiental clara.
* **Pilares Inegociáveis:**
  1. **Pressão real, não combate:** A tensão vem de recursos escassos (oxigênio, cabo elástico, tempo, mobilidade), nunca de lutar contra inimigos.
  2. **Ler o ambiente, não o HUD:** Navegação por bússola, rádio/triangulação, som posicional, faróis, boias, luzes de cidades, outros barcos, o sol e destroços. Instrumentos informam, não entregam GPS.
  3. **O não-mostrado assusta mais:** O predador nunca é confirmado visualmente por completo. Existe apenas por rastros indiretos, reações da fauna e o corte físico do cabo.
  4. **Terror por estado das coisas:** O vestígio (casco amassado, boia rasgada, colete vazio, marcas de arrasto) assusta mais que o evento direto.
  5. **Falhar tem consequência, não morte:** O único *game over* é o afogamento/esgotamento de oxigênio. Falhas de missão geram redução de pagamento, queda de reputação e notícias frias no rádio.
  6. **A inversão do papel:** O resgatador vira resgatado (cabo cortado) e, no *finale*, coveiro (recolhimento de corpos após a tempestade).

---

## 2. O Que é Estritamente Proibido
* **Combate e Armas:** Nenhuma arma, arpão ofensivo ou mecânica de enfrentar/matar criaturas.
* **Mostrar o Predador:** Proibido exibir modelo completo do tubarão/criatura, fazê-lo perseguir o mergulhador diretamente ou devorá-lo (sem *gore* explícito; apenas sugestão).
* **Mundo Aberto Infinito:** O oceano **não é infinito**; possui um núcleo operacional delimitado por barreiras ambientais/mecânicas que impedem o jogador de sair da área do jogo.
* **Fauna Colorida / Recifes Alegres:** Proibido povoar o mar com golfinhos, corais vibrantes ou elementos que quebrem o isolamento opressivo.
* **Cutscenes e Textos Longos:** A narrativa e a motivação são entregues exclusivamente pelo ambiente (objetos na cabine/doca, nome no casco, rádio com notícias administrativas).
* **Espiral da Morte Econômica:** O jogador nunca pode ficar sem dinheiro ou reputação a ponto de travar o progresso (existe pagamento mínimo garantido e piso/recuperação de reputação).
* **Alvo da Missão como Estrutura-Chave Padrão:** O alvo nunca recebe tratamento visual/sonoro de estrutura-chave a menos que seja explicitamente habilitado em configuração específica.

---

## 3. Sistemas Centrais e Regras Mecânicas

### 3.1. Movimentação, Barco e Câmera (`move.md`)
* **Estados Mutuamente Exclusivos (`PlayerStateMachine`):**
  * `WALKING`: Locomoção a pé em 1ª pessoa (com *sprint* e suporte futuro a 3ª pessoa) acoplada ao movimento do convés/cabine ou superfícies sólidas.
  * `PILOTING`: Ativado ao interagir com o painel da cabine. Alterna entre **Visão da Cabine (1ª pessoa)** e **Visão Externa (3ª pessoa estilo *Dredge*)**, lembrando a última câmera usada. Suporta **Piloto Automático** (mantém velocidade-alvo mesmo quando o jogador sai do painel).
  * `SWIMMING`: Ativado ao entrar na água. Divide-se em **Nado Livre (`SWIM_FREE`)** — padrão, mais rápido, sem referência do barco — e **Nado Vinculado (`SWIM_LINKED`)** — ativado ao se amarrar à corda antes de entrar na água, com arrasto físico, limite elástico e referência ao barco.
* **Interação Água ↔ Barco:** Ondas fortes podem invadir e cair no convés com drenagem gradual, mantendo o interior da cabine impermeável.

### 3.2. Os Dois Relógios
* **Superfície (Resgate de Vivos):** O relógio ativo é o **timer de afogamento** das vítimas (expresso por degradação de gritos e sinais visuais).
* **Submerso:** O relógio ativo é o **oxigênio** do mergulhador. Quando ambos coexistem, o oxigênio é o limite fatal do jogador e o timer da vítima atua como pressão sequenciada, sem competir de forma confusa na leitura.

### 3.3. O Cabo Elástico e o Estado de Emergência
* **Cabo Intacto:** Freia a deriva do barco (~30% da correnteza), serve de referência direcional e, ao esticar além da folga, aplica tração e acelera o consumo de oxigênio.
* **Corte do Cabo:** Gatilho probabilístico (cresce com tempo submerso, profundidade e distância), ocorre no máximo **1 vez por missão** e **nunca nos primeiros 30% do tempo**. Sempre antecedido por *tells* (som → fuga/silêncio do cardume bioluminescente → escuridão → corte).
* **Pós-Corte (Emergência):** O cabo se rompe e o jogador entra em `SWIM_FREE` sem marcador do barco no HUD. O barco entra em deriva plena dentro de um raio máximo, alternando deslocamento e janelas de espera; o jogador precisa subir e interceptá-lo guiado pela luz dos faróis na névoa, som posicional do motor e bolhas.
* **Fairness:** O jogador nunca deve morrer sem ter visto/ouvido o barco ao menos uma vez pós-corte; a agonia final (5–10 s) escurece e afunila apenas as **bordas**, mantendo o centro da tela legível.

### 3.4. Mundo Procedural Delimitado e Estruturas-Chave
* **Núcleo Delimitado:** Geração procedural determinística por *seed* dentro de uma área compacta e densa cercada por barreiras.
* **Ilhas e 3 Biomas Normalizados (soma = 100%):**
  1. **Águas Rasas (`0–15 m`):** Próximas às ilhas/costas, declínio suave com encostas na transição.
  2. **Águas Oceânicas (`15–50 m`):** Relevo irregular, bancos e depressões abertas (sem túneis fechados que quebrem câmera/colisão).
  3. **Águas Abissais (`50–125 m`):** Fossas/crateras amplas na boca que se afunilam, com queda acentuada de luz.
* **Estruturas-Chave de Orientação:** Luzes de cidades, boias de localização, faróis, outros barcos e o sol (renderizados/percebidos a maior distância sem cálculo físico desnecessário).

### 3.5. Psicose, Fauna e Áudio (`psicose/` e `map/ocean/ambient/`)
* **Hierarquia Sonora:** Gritos de sobreviventes e motor do barco vencem o ambiente (*ducking*). Submerso, o áudio é abafado com destaque para respiração e oxigênio.
* **O Silêncio é Evento:** Grito interrompido, baleia que cala subitamente ou cardume bioluminescente que foge e apaga com corte brusco de som têm mais peso que qualquer rugido.
* **Progressão Atmosférica:** Missão 1 (superfície, baleia normal) → Missão 2 (raso, caixa preta, tutorial do cabo, mistério sem predador) → Missão 3+ (mar aberto, choro distorcido da baleia, rastros do predador e corte de cabo) → *Finale* em 2 fases (tempestade na superfície com peso dos resgatados no barco → calmaria silenciosa submersa recolhendo corpos).

---

## 4. Arquitetura do Projeto (`org.md`)
O projeto utiliza organização modular por domínio e **Máquinas de Estado Baseadas em Nós (Node-Based FSM)**:
* `docs/`: `alma.md`, `move.md`, `org.md` e especificações técnicas.
* `source_art/`: Arquivos `.blend` e áudios brutos isolados via `.gdignore`.
* `core/`: Orquestração (`main.tscn`, `main_controller.gd`, `game_settings.gd`, `debug_panel.gd` via `wwssadadzx`).
* `player/`: `player.gd`, `camera_rig.gd`, `tether_cable.gd`, `oxygen_system.gd` + FSM em `player_state/` (`state_walking.gd`, `state_piloting.gd`, `state_swim_free.gd`, `state_swim_linked.gd`).
* `boat/`: Embarcação de resgate, flutuação, piloto automático e água no convés.
* `map/`: `ocean/` (com FSM modular em `ocean_state/` e vida marinha em `ambient/`) e `island/` (`structures/` e `citizens/`).
* `psicose/`: Abstrações de terror, rastros do predador, corte de cabo e horror ambiental.
* `weather/`, `hud/` (com `MOUSE_FILTER_IGNORE` em overlays) e `objectives/`.

---

## 5. Convenções Técnicas e Acessibilidade
* **Godot 4.7:** Nomes de pastas/arquivos em `snake_case` sem acentos; escala `1 unidade = 1 metro`; uso estrito de tipagem explícita e APIs válidas da engine (ex.: `AABB(Vector3, Vector3)`).
* **Acessibilidade Obrigatória:** Canal visual equivalente para todo som crítico, legendas opcionais, controle de *screen shake* e sensibilidade de câmera, e modo opcional de ar ilimitado para exploração.