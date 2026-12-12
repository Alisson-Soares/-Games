# Arquitetura de Movimentação e Câmera — Ocorrência 47

## 1. Visão Geral
O jogador controla o operador de um barco de resgate marítimo. A locomoção é dividida em **três estados principais mutuamente exclusivos**, com submodos e regras claras de câmera para evitar conflitos de controle, colisão e estado durante a transição entre barco, cabine e mar.

---

## 2. Estados Principais de Movimentação

### 2.1. Pilotando (`PILOTING`)
* **Contexto:** O jogador assume o leme e os controles da embarcação.
* **Piloto Automático (Cruise Control):** O jogador pode travar uma velocidade-alvo para frente, permitindo que o barco mantenha o curso continuamente mesmo quando o jogador sair do painel para caminhar pelo convés ou entrar na água (sujeito a correnteza/deriva conforme regras do jogo).
* **Câmeras Disponíveis (alternáveis durante a pilotagem):**
  1. **Visão da Cabine (1ª Pessoa):** Perspectiva subjetiva do piloto dentro da cabine, com leitura direta dos instrumentos e para-brisa.
  2. **Visão Externa (3ª Pessoa):** Câmera orbital/elevada acompanhando o barco (referência: *Dredge*), respeitando o limite mínimo acima da superfície da água.
* **Memória de Preferência:** Ao iniciar a pilotagem, o sistema ativa automaticamente o **último modo de câmera utilizado** pelo jogador nesse estado.

---

### 2.2. Andando (`WALKING`)
* **Contexto:** Locomoção a pé sobre superfícies sólidas (convés, interior da cabine, doca ou estruturas).
* **Submodos de Velocidade:**
  * **Andar (Padrão):** Movimento controlado e estável para espaços internos e convés em movimento.
  * **Correr (Sprint):** Aumento de velocidade para deslocamento rápido no convés ou doca.
* **Câmera:**
  * **Padrão:** 1ª pessoa.
  * **Arquitetura Extensível:** O controlador de câmera deve manter suporte previsto para alternância futura para 3ª pessoa sem refatorar a física de locomoção.
* **Acoplamento ao Barco:** Enquanto estiver sobre o barco, o movimento do jogador acompanha a translação e rotação da embarcação nas ondas sem deslizar ou atravessar o casco/cabine.

---

### 2.3. Nadando (`SWIMMING`)
* **Contexto:** Locomoção aquática (superfície e mergulho submerso em 6DOF).
* **Submodos de Nado:**
  1. **Nado Livre (`SWIM_FREE` — Padrão):**
     * **Ativação:** Entrar na água sem estar conectado à corda.
     * **Características:** Maior velocidade e liberdade de deslocamento no mar.
     * **Risco:** Não há vínculo físico nem referência direcional/HUD apontando para o barco.
  2. **Nado Vinculado (`SWIM_LINKED`):**
     * **Ativação:** Interagir/clicar na corda (carretel) no barco para amarrar-se antes de entrar na água.
     * **Características:** Velocidade de nado reduzida pelo arrasto da corda; possui limite físico e elástico que impede o afastamento além do comprimento máximo; serve como referência espacial e física de retorno ao barco.
     * **Ruptura:** Pode transicionar forçadamente para `SWIM_FREE` caso a corda seja cortada durante o mergulho.

---

## 3. Regras de Transição (Máquina de Estados)

| Origem | Destino | Condição / Gatilho | Comportamento Esperado |
| :--- | :--- | :--- | :--- |
| `WALKING` (na cabine) | `PILOTING` | Interagir (`interact`) no painel de controle do barco | Trava locomoção a pé; ativa controles do barco; restaura última câmera de pilotagem usada. |
| `PILOTING` | `WALKING` | Interagir novamente para soltar o painel / sair do leme | Libera controles manuais do leme (mantendo piloto automático se ativo); retorna para câmera `WALKING` (1ª pessoa). |
| `WALKING` / `PILOTING` | `SWIMMING` (`SWIM_FREE`) | Entrar na água (descendo escada ou pulando do barco) **sem** estar preso à corda | Desativa colisão/locomoção terrestre; ativa física aquática e HUD/atmosfera de água. |
| `WALKING` | `SWIMMING` (`SWIM_LINKED`) | Interagir na corda para amarrar-se **e** entrar na água | Ativa física aquática + restrição elástica/física da corda ligada à âncora do barco. |
| `SWIMMING` (`SWIM_LINKED`) | `SWIMMING` (`SWIM_FREE`) | Corte/rompimento da corda | Remove vínculo físico e referência do barco; libera velocidade padrão de nado livre e dispara estado de emergência. |
| `SWIMMING` | `WALKING` | **Condição composta simultânea:**<br>1. Sair da água;<br>2. Pisar em uma superfície sólida;<br>3. Não estar em estado `PILOTING`. | Desativa física de nado e vínculo (ou recolhe estado aquático); ativa locomoção a pé em 1ª pessoa sobre a superfície. |

---

## 4. Diretrizes Arquiteturais para o Código (Godot)

1. **Estado Único como Fonte da Verdade:**
   * Centralizar o estado atual (`PILOTING`, `WALKING`, `SWIMMING`) e subestados (`is_linked`, `is_sprinting`, `last_pilot_camera_mode`) em um gerenciador explícito (`PlayerStateMachine` / `PlayerController`), evitando booleanos soltos espalhados entre barco, mergulhador e câmera.
2. **Desacoplamento de Câmera (`CameraRig`):**
   * A câmera deve apenas observar o estado ativo do jogador e aplicar o perfil correspondente (`PILOT_CABIN_FP`, `PILOT_BOAT_TP`, `WALK_FP`, `WALK_TP_FUTURE`, `SWIM_FP`), gerenciando captura de mouse (`MOUSE_MODE_CAPTURED`) e limites de altura da água de forma isolada.
3. **Independência do Piloto Automático:**
   * O sistema de propulsão do barco (`BoatController`) deve separar **entrada direta do jogador** de **velocidade-alvo do piloto automático**, permitindo que o barco continue navegando sozinho enquanto o jogador está em `WALKING` ou `SWIMMING`.
4. **Vínculo da Corda como Componente Modular:**
   * O estado `has_tether_attached` deve ser definido na interação com o carretel no barco e consumido automaticamente no momento da transição para `SWIMMING`, garantindo que entrar na água sem clicar na corda sempre caia em `SWIM_FREE`.