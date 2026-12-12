# Arquitetura e Organização do Projeto — Ocorrência 47

## 1. Princípios de Organização
O projeto segue uma **arquitetura modular orientada a domínio (Feature/Entity-Based)** combinada com separação de documentação e arte-fonte:
* **Coesão por Domínio:** Cenas (`.tscn`), scripts (`.gd`), shaders (`.gdshader`), áudios e assets prontos para o jogo ficam agrupados dentro da pasta do seu respectivo sistema/entidade principal.
* **Arte-Fonte Isolada (`source_art/`):** Arquivos brutos e pesados de produção (como `.blend`, texturas originais em alta resolução e rascunhos de áudio) ficam fora da importação do Godot (via `.gdignore`) para manter o projeto leve e ágil.
* **Máquinas de Estado Baseadas em Nós (Node-Based FSM):** Sistemas complexos com múltiplos comportamentos (como o `Player` e o `Ocean`) utilizam nós filhos distintos para cada estado/domínio, evitando scripts monolíticos e booleanos concorrentes.
* **Nomenclatura Padronizada:** Diretórios e arquivos utilizam **`snake_case`** sem acentos, cedilhas ou espaços para evitar problemas de caminho entre Linux, Windows e Godot CLI.

---

## 2. Árvore de Diretórios Oficial (`res://`)

```text
ocorrencia-47/
├── docs/                           # Documentação viva e fonte de verdade (GDD, regras, especificações)
│   ├── alma.md                     # Regras inegociáveis, tom e direção criativa
│   ├── move.md                     # Especificação da movimentação, câmeras e transições
│   └── org.md                      # Este documento (arquitetura de pastas, cenas e padrões)
│
├── source_art/                     # Arquivos brutos/pesados (fora da build final do jogo)
│   ├── .gdignore                   # Impede o Godot de importar arquivos .blend pesados
│   ├── blender/                    # Modelos fonte (.blend) do barco, ilhas, boias e props
│   └── raw_audio/                  # Projetos/gravações brutas de áudio
│
├── core/                           # Orquestração global, inicialização, settings e debug
│   ├── main.tscn                   # Cena raiz do jogo (instancia Map, Boat, Player, Weather, Psicose, HUD, Objectives)
│   ├── main_controller.gd          # Gerenciador central do ciclo de partida e comunicação entre sistemas
│   ├── game_settings.gd            # Configurações persistentes (acessibilidade, áudio, debug)
│   └── debug_panel.gd              # Ferramentas de teste e inspeção (código wwssadadzx)
│
├── player/                         # Entidade do jogador (locomoção a pé, nado e vínculo com cabo)
│   ├── player.tscn                 # Cena principal do jogador (CharacterBody3D + CameraRig + StateMachine)
│   ├── player.gd                   # Controlador raiz do jogador (recebe inputs e delega ao estado ativo)
│   ├── camera_rig.gd               # Controle de perspectivas (1ª/3ª pessoa, cabine, superfície/submerso)
│   ├── tether_cable.gd             # Física elástica, tensão e visualização da corda de resgate
│   ├── oxygen_system.gd            # Controle de oxigênio, recuperação e estado de agonia
│   ├── player_state/               # FSM baseada em nós (cada estado é um Node filho dedicado)
│   │   ├── player_state_machine.gd # Gerenciador de transições e estado ativo
│   │   ├── player_state.gd         # Classe base abstrata (enter, exit, process, physics_process)
│   │   ├── state_walking.gd        # Locomoção a pé (andar/correr) sobre barco, doca e superfícies
│   │   ├── state_piloting.gd       # Controle do leme/painel da cabine e alternância de visão
│   │   ├── state_swim_free.gd      # Nado livre 6DOF (mais rápido, sem referência do barco)
│   │   └── state_swim_linked.gd    # Nado conectado à corda (arrasto físico e limite elástico)
│   ├── assets/                     # Malhas, materiais e animações específicas do jogador/cabo
│   └── sounds/                     # Efeitos sonoros do jogador (passos, respiração, mergulho, agonia)
│
├── boat/                           # Embarcação de resgate (flutuação, propulsão, cabine e convés)
│   ├── boat.tscn                   # Cena do barco (casco, cabine, painel, escada, carretel, luzes)
│   ├── boat.gd                     # Física de flutuação, leme, piloto automático e deriva de emergência
│   ├── boat_deck_water.gd          # Lógica de água invadindo o convés em ondas fortes
│   ├── assets/                     # Modelos exportados (.glb), texturas e shaders do barco
│   └── sounds/                     # Motor, casco na água, estalos e sirene
│
├── map/                            # Mundo marítimo, oceano e localidades
│   ├── map.tscn                    # Cena agregadora do ambiente marítimo (instancia Ocean e Islands)
│   ├── map.gd                      # Coordenador espacial, seed do mundo e referências de navegação
│   ├── ocean/                      # Sistema oceânico com FSM/módulos baseados em nós
│   │   ├── ocean.tscn              # Cena do oceano (MeshInstance3D + nós de estado + Ambient)
│   │   ├── ocean.gd                # Orquestrador do oceano e interface pública de altura/corrente
│   │   ├── ocean.gdshader          # Shader de ondas Gerstner e recorte/máscara do casco
│   │   ├── ocean_state/            # FSM / nós especializados da mecânica e geração do oceano
│   │   │   ├── ocean_state_machine.gd     # Gerenciador dos módulos/estados do oceano
│   │   │   ├── ocean_waves_node.gd        # Cálculo matemático das ondas e interação com ambiente/casco
│   │   │   ├── ocean_seabed_node.gd       # Geração procedural determinística do fundo e 3 biomas
│   │   │   └── ocean_player_interact.gd   # Interação física/visual com o jogador (flutuação, transição 0m)
│   │   └── ambient/                # Vida marinha e ambiência oceânica (visual e sonora)
│   │       ├── marine_ambient.gd          # Coordenador da vida marinha e partículas submersas
│   │       ├── marine_snow.gd             # Partículas em suspensão, bolhas e correntes visíveis
│   │       ├── common_schools.gd          # Cardumes comuns (flocking simples para leitura espacial)
│   │       ├── bioluminescent_school.gd   # Cardume bioluminescente (tell: foge e apaga ao sinal de perigo)
│   │       └── sounds/                    # Sons oceânicos base (baleia normal, correntes, bolhas)
│   └── island/                     # Arquipélago, doca hub e pontos de terra
│       ├── island.tscn             # Cena base de ilha/costa
│       ├── island.gd               # Dados espaciais, raio de costa e influência de profundidade
│       ├── structures/             # Estruturas-chave e construções (doca, faróis, boias, destroços)
│       └── citizens/               # NPCs, sobreviventes resgatáveis e pontos de interação na doca
│
├── psicose/                        # Abstrações de criaturas, rastros e terror psicológico do jogo
│   ├── psicose.tscn                # Cena orquestradora de tensão, rastros e eventos não-mostrados
│   ├── psicose_manager.gd          # Controlador de intensidade psicológica, silêncios e gatilhos por missão
│   ├── predator_traces.gd          # Vultos distantes, luz descendo no abismo e sombras (nunca mostra corpo)
│   ├── cable_cut_manager.gd        # Eventos de tensão/risco e corte probabilístico do cabo
│   ├── environmental_horror.gd     # "Terror por estado das coisas" (destroços marcados, boias, set pieces)
│   └── sounds/                     # Áudio de terror (choro distorcido da baleia, estalos, silêncio abrupto)
│
├── weather/                        # Sistema climático e atmosfera (clima)
│   ├── weather.tscn                # Cena de iluminação, WorldEnvironment, fog e partículas
│   ├── weather_system.gd           # Controle de estados climáticos (Dia, Noite, Chuva, Névoa dinâmica)
│   └── water_atmosphere.gd         # Transição visual e sonora superfície ↔ submerso
│
├── hud/                            # Interface de usuário e leitura diegética/tela (sem GPS)
│   ├── hud.tscn                    # CanvasLayer principal (garantindo mouse_filter = IGNORE em overlays)
│   ├── hud_controller.gd           # Atualização de oxigênio, status do cabo, bússola e prompts [E]
│   └── shaders/                    # Efeitos de tela (ex.: vinheta de agonia nas bordas)
│
└── objectives/                     # Contratos, missões, rádio e lógica de resgate (objetivos)
    ├── objectives_manager.gd       # Fluxo da missão atual, critérios de conclusão e falha
    ├── mission_data.gd             # Resource de definição de contrato (tipo, bioma, alvo, clima)
    └── rescue_target.gd            # Lógica de alvos/sobreviventes/caixas-pretas para coleta ou resgate
```

---

## 3. Correções e Decisões Arquiteturais Aplicadas

1. **Separação entre `map/ocean/ambient/` e `psicose/`:**
   * **`map/ocean/ambient/`:** Encapsula a vida marinha natural e a ambiência do oceano (`marine_snow`, cardumes comuns, cardumes bioluminescentes e sons base da fauna/mar), mantendo o ecossistema indiferente e legível.
   * **`psicose/`:** Centraliza todo o terror psicológico e as abstrações de ameaça (vultos e luzes do predador nunca mostrado, corte do cabo, "terror por estado das coisas", choro distorcido da baleia e eventos de silêncio abrupto), podendo reagir ao clima, profundidade ou escutar eventos da vida marinha (como assustar os cardumes bioluminescentes).
2. **Hierarquia do Mapa (`map/ocean/` e `map/island/`):**
   * `ocean/` e `island/` permanecem como subpastas irmãs dentro de `map/`, com `structures/` e `citizens/` dentro de `map/island/`.
3. **FSM Baseada em Nós (`player/player_state/` e `map/ocean/ocean_state/`):**
   * Mantida a divisão modular por nós filhos dedicados tanto para os estados do jogador quanto para os módulos de física/geração do oceano.
4. **Proteção contra Importação Pesada (`source_art/.gdignore`):**
   * Mantido `.gdignore` em `source_art/` para isolar arquivos `.blend` brutos da importação do Godot 4.7.