# Ocorrência 47 — Diretrizes, Design e Regras para Desenvolvimento (Godot 4.7)

> **Propósito deste arquivo:** Servir como fonte de verdade e memória técnica/criativa para o desenvolvimento de **Ocorrência 47** (`res://main.tscn`, Godot 4.7, 3D Low Poly). Todas as alterações e implementações devem respeitar estas regras.

---

## 1. O que o jogo deve ser (Visão e Identidade)

* **Conceito Central:** Experiência de terror atmosférico minimalista em **3D Low Poly**, focada em visibilidade curta, névoa, leitura ambiental e **"terror por estado das coisas"** (consequências e rastros, sem *jumpscares* baratos ou fotorrealismo).
* **Core Loop:**
  1. Navegar com o barco de resgate (`RS-047`) em uma área marítima compacta e delimitada (sessões de **6 a 10 minutos**).
  2. Localizar o ponto de contrato/emergência usando leitura ambiental, luzes e rádio (sem GPS intrusivo).
  3. Mergulhar em **6DOF** ligado ao barco por um **cabo elástico** (`TetherCable`), gerenciando oxigênio, profundidade e tensão do cabo.
  4. Sobreviver a emergências (como o **corte do cabo**, em que o barco entra em deriva/espera e o resgatador passa a ser o resgatado).
* **Narrativa Ambiental e Tom:**
  * Sem *cutscenes* expositivas. A história é contada por objetos e rastros (fotos/bilhetes na cabine, nome no casco, destroços, coletes vazios, boias rasgadas e mensagens frias/administrativas no rádio da doca).
  * O mundo é grande e indiferente. A inversão dramática vai de **resgatador → resgatado** (corte do cabo) até **resgatador → coveiro** no *finale* de duas fases.
* **Direção de Arte e Áudio:**
  * **Low Poly facetado:** silhuetas fortes, contraste de luz e sombra, paleta operacional desgastada (laranja/vermelho queimado `#B83B1E`, grafite `#26292E`, branco/cinza sujo `#D6D2CC`, sinalizador âmbar `#FF8C1A`).
  * **Áudio como mecânica:** o som guia, alerta e cria tensão; o **corte súbito para o silêncio** (cardume fugindo ou fim dos gritos no *finale*) é ferramenta principal de terror.

---

## 2. O que é PROIBIDO (Regras Inegociáveis)

1. **NUNCA mostrar o predador de corpo inteiro:** Não modelar, renderizar ou animar uma criatura completa perseguindo, atacando ou devorando o jogador. O predador existe apenas por **rastros indiretos** (vultos ao longe, luz descendo nas profundezas, sons desconhecidos/choro distorcido, interação sutil com o ambiente/cabo).
2. **NUNCA explicar o mistério ou fechar o final:** O que habita o fundo e o que causou os acidentes nunca deve ser explicado cientificamente ou em diálogos expositivos. O desfecho permanece ambíguo.
3. **NUNCA usar *cutscenes* tradicionais:** Toda narrativa deve ocorrer *in-game* pelo ambiente, áudio e rádio.
4. **NUNCA poluir a tela com HUDs intrusivos ou GPS arcade:** Evitar minimapas completos, setas flutuantes constantes ou barras excessivas; priorizar sinais diegéticos, luz, som e leitura do cenário.
5. **NUNCA transformar o oceano em cenário "acolhedor":** Evitar recifes coloridos, fauna amigável ou iluminação paradisíaca.
6. **NUNCA criar mundo aberto infinito sem limites:** O mapa possui geração procedural interna, mas deve sempre operar dentro de um **núcleo delimitado por barreiras**.
7. **NUNCA criar "espiral da morte" na economia:** Mesmo em falhas ou perda de cabo, deve existir pagamento mínimo garantido e recuperação de reputação para não travar a campanha.

---

## 3. Implementações Desejadas (Escopo do Vertical Slice)

### 3.1 Já Implementado / Base Consolidada
* **Movimentação e Embarcação:** Barco jogável (`barco_resgate.glb` integrado com hélices móveis, luzes/sirene âmbar, escada de embarque, carretel do cabo), aceleração exponencial até velocidade máxima com efeitos de câmera/FOV/laterais, flutuação nas ondas Gerstner e máscara de casco (`ocean.gdshader`).
* **Mergulho e Sobrevivência (Bloco 2A):** Mergulhador 6DOF com teto real de velocidade (sem soma indevida de vetores), cabo elástico com tensão, corte probabilístico do cabo (protegido nos primeiros 30% da missão, limitado a 1x por missão, com *tells* escalonados `TELL_EARLY` → `TELL_IMMINENT` → `CUT`), deriva/espera do barco, sistema de oxigênio e agonia (`7.5 s`).
* **Atmosfera, Mundo e Ferramentas:** Névoa/fog de distância com transição superfície/submerso, sistema de clima simples (**Dia / Noite / Chuva** com nuvens), barreira limite do núcleo e **Modo Debug** desbloqueado por Konami Code (`wwssadadzx` / atalho `F7` para corte de cabo).

### 3.2 Próximas Implementações (Backlog Prioritário)
1. **Predador Não-Mostrado e Cardume Bioluminescente (Bloco 2B):**
   * Rastros indiretos a partir da Missão 3 (vultos distantes, luz descendo no abismo, sons posicionais, choro distorcido da baleia).
   * Cardume bioluminescente (`MultiMeshInstance3D` / `GPUParticles3D`) que reage a estímulos fugindo, apagando luzes e **cortando o som de repente**.
2. **Geração Procedural Delimitada com 3 Biomas (por `seed`):**
   * Pontos de terra (ilhas/costas) posicionados com distância mínima entre si dentro do núcleo delimitado.
   * **3 Biomas principais** com proporções sorteadas e normalizadas para somar 100% da área navegável:
	 * **Águas Rasas (20%–50%):** Próximo a ilhas/costas, declínio suave, referência espacial e adaptação.
	 * **Águas Oceânicas (40%–80%):** Mar aberto irregular, depressões, fossas médias e reentrâncias/arcos largos (sem túneis fechados que quebrem câmera/colisão).
	 * **Águas Abissais (5%–15%):** Fossas gigantes afuniladas, escuridão intensa, tensão máxima e sinais do predador.
   * Integrar a barreira do núcleo de forma coerente (leitura ambiental/correnteza/névoa/aviso) para que o limite não pareça um corte seco artificial.
3. **Progressão de Missões, Economia e Equipamentos (Bloco 2C):**
   * **Missão 1:** Superfície (pescador à deriva na névoa, baleia normal ao fundo).
   * **Missão 2:** Mar raso (tutorial do cabo, oxigênio e caixa preta; sombras/peixes fugindo, ainda sem o predador).
   * **Missão 3+:** Mar aberto/profundo (introdução dos *tells* do predador, corte de cabo e chamados de rádio).
   * **Economia e Upgrades:** Pagamento escalonado por desempenho + mínimo garantido, custo fixo de reposição de cabo, reputação recuperável e equipamentos funcionais (sonar, rádio melhorado, holofote, tanque extra).
4. **Finale em Duas Fases (Bloco 2D):**
   * **Fase 1 (Superfície / Tempestade):** Resgate guiado por gritos que degradam até o silêncio; sobreviventes adicionam peso real ao barco.
   * **Fase 2 (Submerso / Calmaria Tensa):** Quando o último grito cessa, o som corta e a tempestade acalma; o jogador mergulha para recolher os corpos sob risco do predador.

---

## 4. Etapas de Produção *(Não Obrigatório — Guia de Referência)*

> *Nota: Esta divisão serve apenas como guia organizacional para manter o escopo enxuto e evitar retrabalho; a ordem pode ser adaptada conforme os testes no Godot.*

* **Etapa 1 — Base Jogável e Sobrevivência (Concluída / Estabilizada):** Barco, mergulho 6DOF, cabo elástico, corte do cabo com *tells*, oxigênio/agonia, clima/névoa, barreira do núcleo e painel de Debug (`wwssadadzx`).
* **Etapa 2 — Atmosfera Viva e Ameaça Indireta (Atual):** Cardume bioluminescente com fuga/silêncio súbito e rastros do predador não-mostrado, integrados ao Debug.
* **Etapa 3 — Geografia Procedural e Contratos:** Geração determinística por `seed` (pontos de terra + 3 biomas normalizados dentro do núcleo), sistema de missões 1 a 4+, economia, reputação e equipamentos.
* **Etapa 4 — Finale e Polimento:** Implementação das duas fases do *finale*, revisão de leitura ambiental/sonora, balanceamento de tempos (sessões de 6–10 min) e limpeza de cena/assets.

---

## 5. Regras Técnicas e de Colaboração (Para Seguir em Todos os Prompts)

1. **Versionamento e Caminho do Projeto:**
   * O projeto oficial reside em `~/games-repo/ocorrencia-47` (branch `main` no GitHub `Alisson-Soares/-Games`).
   * Nunca versionar `.godot/`, arquivos temporários ou chaves privadas.
2. **Integridade de Cena e Scripts (`main.tscn`):**
   * Ao editar cenas ou shaders, **nunca deixar propriedades duplicadas** (como parâmetros repetidos em `ShaderMaterial` no `main.tscn`).
   * Preservar referências críticas entre nós (`Boat`, `Ocean`, `CameraRig`, `TetherCable`, `CableCutManager`, `Diver`, `OxygenSystem`, `WeatherSystem`).
   * Garantir que nós visuais de interface/overlay usem `mouse_filter = Control.MOUSE_FILTER_IGNORE` (`2`) para não bloquear cliques.
3. **Padrão de Arte e Colisão (Blender → Godot 4.7):**
   * Exportar em `.glb` com escala aplicada (`Ctrl + A`), pivôs coerentes (hélices, sinalizador, carretel, escada) e `CollisionShape3D` simples e diretos no corpo físico (sem malhas côncavas pesadas).
   * Evitar túneis fechados no terreno submerso; usar fendas abertas, cânions e fossas afuniladas para não prender câmera ou jogador.
4. **Modo Debug (`wwssadadzx`):**
   * Toda nova mecânica ou sistema (clima, corte de cabo, rastros do predador, cardume, `seed`/biomas) deve expor um gatilho ou inspetor simples no painel de Debug para validação rápida em `F5`.
5. **Escopo Controlado por Tarefa:**
   * Implementar **um bloco ou ajuste focado por vez**, sem antecipar sistemas futuros nem quebrar mecânicas já validadas.
```

---

### Como usar esse arquivo no seu fluxo com o Antigravity

1. **Salve o arquivo dentro do projeto:** clique para salvar/exportar como `ocorrencia_47_design_e_regras.md` (ou `GDD_REGRAS.md`) na raiz de `~/games-repo/ocorrencia-47/` e faça um `git add` + `git commit` + `git push`.
2. **Ao abrir um chat novo no Antigravity:** basta dizer no início do prompt: *"Leia `ocorrencia_47_design_e_regras.md` na raiz do projeto e siga todas as regras dele antes de implementar..."* — assim você economiza contexto e evita que ele fuja da visão do jogo.

Quer que eu ajuste alguma seção ou gere também um segundo `.md` separado só com o **checklist técnico de pipeline Blender ↔ Godot** (cores HEX, pivôs, máscaras de água e colisão)?
