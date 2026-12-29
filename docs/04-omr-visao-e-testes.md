# 04 — Motor OMR, Visão Computacional e Matriz de Testes

Este documento especifica o pipeline de visão computacional do **`OmrEngine`** (executado em C++ via `opencv_dart` dentro de um `Isolate` dedicado) e define a bateria de validação automatizada e física necessária antes do lançamento.

---

## 1. Metas de Qualidade (SLAs Técnicos)

| Métrica | Meta Obrigatória |
| :--- | :--- |
| **Acurácia em marcações válidas** (caneta azul/preta ou lápis escuro) | **≥ 99,5%** |
| **Falsos positivos silenciosos em conflitos** (`MULTIPLE`, `AMBIGUOUS`, rasura) | **0%** (todo caso ambíguo deve ir para revisão) |
| **Tempo médio de leitura por cartão** (smartphone Android intermediário) | **`< 250 ms`** (homografia + QR + bolhas) |
| **Taxa de frames do preview na UI** | **≥ 30 fps** (processamento ArUco a `8–10 fps` no Worker) |
| **Uso de memória adicional do Worker `Isolate`** | **`< 80 MB`** (liberação explícita de `cv.Mat`) |
| **Robustez a escala/margem de impressão** | **±15%** (ex.: "Ajustar à página" em impressoras comuns) |

---

## 2. Pipeline Algorítmico Passo a Passo

```mermaid
flowchart TD
    F["Frame YUV420 / BGRA"] --> Y["Extrai plano Y (luminância)"]
    Y --> AR["ArucoDetector (DICT_4X4_50)"]
    AR --> CHK{"4 IDs (0,1,2,3) presentes?"}
    CHK -- Não --> F
    CHK -- Sim --> STB{"Estabilidade 2 frames < 12px e Foco Laplaciano OK?"}
    STB -- Não --> F
    STB -- Sim --> HOM["getPerspectiveTransform + warpPerspective (10 px/mm)"]
    HOM --> QR["Decodifica QR em qrRegion"]
    QR --> NORM["Remoção de sombra (gray / GaussianBlur)"]
    NORM --> SAMPLE["Amostragem radial interna (0.72 * r) de cada bolha"]
    SAMPLE --> CLS["Classificação adaptativa por linha (MARKED / BLANK / MULTIPLE / AMBIGUOUS)"]
    CLS --> OUT["Resultado + Imagem anotada compactada (~90 KB)"]
```

### Etapa 1 — Pré-filtro no Stream de Câmera (`~8–10 fps`)
- No Android (`YUV420`), lê **apenas o plano Y** (zero custo de conversão `YUV -> RGB`). No iOS (`BGRA`), converte apenas a região reduzida para cinza.
- Reduz a resolução de detecção se o lado maior ultrapassar `1280 px` (mantendo escala proporcional para mapear cantos de volta à imagem de alta resolução).
- Executa `ArucoDetector` com `DICT_4X4_50`. Só avança quando exatamente os 4 IDs **`0, 1, 2, 3`** são detectados formando um quadrilátero convexo que ocupa entre `35%` e `95%` da menor dimensão da tela.

### Etapa 2 — Estabilidade e Nitidez (Auto-Captura)
- **Estabilidade temporal:** entre 2 frames consecutivos, o deslocamento euclidiano máximo de cada um dos 4 cantos deve ser **`< 12 px`**.
- **Nitidez (anti-blur):** calcula a variância do Laplaciano (`cv.Laplacian`) sobre a região interna do cartão; rejeita frames abaixo do limiar padrão `laplacianMinVar = 85.0` (ajustável na calibração).
- Quando ambos passam, o Worker aciona a captura da imagem completa (sem comprimir em JPEG intermediário).

### Etapa 3 — Retificação por Homografia
- Mapeia os centros dos 4 marcadores `(ID 0, ID 1, ID 2, ID 3)` para:
  - `(0, 0)`, `(W_px, 0)`, `(W_px, H_px)`, `(0, H_px)`, onde `W_px = round(fiducialBoxMm.width * canonicalPxPerMm)` e `H_px = round(fiducialBoxMm.height * canonicalPxPerMm)` (`canonicalPxPerMm = 10.0`).
- Usa `cv.getPerspectiveTransform` + `cv.warpPerspective` com interpolação bilinear (`INTER_LINEAR`).
- Como os IDs ArUco são únicos por canto, cartões de ponta-cabeça ou rotacionados em `90° / 180° / 270°` são corrigidos automaticamente.

### Etapa 4 — Leitura do QR Code (`qrRegion`)
- Recorta `qrRegion` (com margem extra de segurança de `20%` em cada lado para tolerar pequenas imprecisões de perspectiva).
- Executa decodificação QR (OpenCV `QRCodeDetector` + tentativa com binarização adaptativa se a primeira falhar).
- Faz parse do payload `v1|<examId8>|<tplHash6>|<paperSet>|<studentRef>` usando `QrPayloadCodec`.

### Etapa 5 — Normalização de Iluminação (Remoção de Sombra)
- Converte a imagem retificada para escala de cinza `gray` (`CV_8UC1`).
- Calcula o fundo estimado `bg = GaussianBlur(gray, ksize, sigma)` com kernel proporcional ao cartão (ex.: `ksize` ímpar ≈ `max(31, round(W_px * 0.04))`).
- Normaliza: `norm = clamp((gray / max(bg, 1)) * 255, 0, 255)`.
- Resultado: sombras projetadas pela mão ou pelo celular e papéis levemente amarelados/reciclados ficam com fundo quase branco uniforme, preservando o contraste real da tinta.

### Etapa 6 — Amostragem e Classificação Adaptativa de Bolhas
- Para cada bolha `(cx, cy, r)` em `computedLayout`:
  - Converte para pixels (`px_x = cx * W_px`, `px_y = cy * H_px`, `px_r = r * W_px`).
  - Aplica máscara circular interna com raio **`sampleInnerRatio * px_r`** (padrão `0.72 * px_r`) — descarta o contorno impresso e reduz ruído de pequenos desalinhamentos.
  - Calcula a **escuridão média** `darkness = 1.0 - (mean(norm[mask]) / 255.0)` (`0.0` = branco puro, `1.0` = preto sólido).
  - Calcula também a **fração de pixels escuros** `darkRatio = count(norm[mask] < 165) / totalPixels`.
  - Escore combinado da bolha: `score = 0.65 * darkness + 0.35 * darkRatio`.

#### Calibração dinâmica do próprio cartão
- `baseline` = percentil 20 de `score` de todas as bolhas do cartão (representa o nível de cinza de uma bolha **vazia** naquela impressão/iluminação específica, absorvendo papel mais escuro ou letra impressa dentro da bolha).
- `delta = max(0.0, score - baseline)` para cada bolha da questão.

#### Regras de decisão por linha (Questão / Dígito de Matrícula)
Parâmetros padrão (configuráveis em `Configurações > Calibração do Scanner`):
- `T_MARK = 0.28` (mínimo de `delta` para considerar bolha preenchida)
- `T_MAYBE = 0.14` (zona cinzenta: lápis claro ou rasura mal apagada)
- `GAP_DOMINANT = 0.12` (margem mínima entre a 1ª e a 2ª mais escura em marcação limpa)

| Condição | Estado | Ação no App |
| :--- | :---: | :--- |
| Todas as bolhas com `delta < T_MAYBE` | **`BLANK`** | Aceita como em branco |
| Exatamente 1 bolha com `delta >= T_MARK` **e** `(delta1 - delta2) >= GAP_DOMINANT` | **`MARKED`** | Aceita com confiança proporcional a `delta1 - delta2` |
| 2 ou mais bolhas com `delta >= T_MARK` | **`MULTIPLE`** | Pontua como erro (`weightWrong`) e sinaliza revisão laranja `⚠` |
| Maior `delta` em `[T_MAYBE, T_MARK)` **ou** `delta1 >= T_MARK` com `(delta1 - delta2) < GAP_DOMINANT` | **`AMBIGUOUS`** | Pausa auto-save e destaca para confirmação humana em 1 toque |

### Etapa 7 — Liberação de Memória e Persistência
- Todos os `cv.Mat` intermediários são descartados via `.dispose()` dentro de blocos `finally` (evita vazamento de memória nativa em sessões de 100+ provas seguidas).
- Salva a imagem retificada redimensionada (largura máx. `960 px`, qualidade WebP/JPEG `72%`, ~80–120 KB) para overlay histórico e boletim individual.

---

## 3. Estratégia de Validação Automatizada

1. **Testes Unitários (Dart puro):** validação de `QrPayloadCodec`, `LayoutCalculator`, `ScoreCalculator` e `ItemAnalysis` (incluindo limites de arredondamento e anulação).
2. **Dataset Sintético Gerado Automaticamente:**
   - Renderizar os 3 presets (`10q 4/A4`, `20q 2/A4`, `45q 1/A4`) em PNG de alta resolução.
   - Um script aplica perturbações controladas (preenchimento realístico com ruído, dupla marcação, preenchimento fraco, perspectiva até 25°, rotação 90°/180°/270°, sombra em gradiente, ruído gaussiano e escala 85%–115%) gerando ≥ 300 imagens rotuladas.
   - Rodar o `OmrEngine` em CI/headless garantindo `>= 99.5%` de acurácia antes de cada merge em código de visão.
3. **Bateria Física Real (pré-release):**
   - Imprimir os 3 presets em pelo menos 2 impressoras diferentes (laser P&B e jato de tinta modo rascunho).
   - Preencher ≥ 50 cartões com caneta azul, caneta preta, lápis HB, rasuras e borracha; testar sob luz fluorescente, luz solar indireta e sombra lateral em 3 smartphones (Android entrada, Android intermediário e iPhone).

---

## 4. Matriz de Casos de Teste de Visão Computacional (`CV-01`..`CV-24`)

| ID | Categoria | Condição de Teste | Resultado Esperado | Critério de Aprovação |
| :--- | :--- | :--- | :--- | :--- |
| `CV-01` | Geometria | Cartão `1/A4` fotografado de frente, iluminação uniforme | Todas as questões e matrícula lidas corretamente | 100% exato |
| `CV-02` | Geometria | Cartão inclinado (perspectiva de ~20° no eixo X ou Y) | Homografia corrige e lê todas as bolhas | ≥ 99,5% |
| `CV-03` | Geometria | Cartão de ponta-cabeça (`180°`) ou rotacionado (`90°`/`270°`) | IDs ArUco `0..3` orientam automaticamente | 100% exato |
| `CV-04` | Impressão | PDF impresso em "Ajustar à página" (escala `92%`) | Coordenadas normalizadas compensam redução | 100% exato |
| `CV-05` | Impressão | PDF impresso ampliado/cortado com margem desigual (`108%`) | Coordenadas relativas aos fiduciais preservam leitura | ≥ 99,5% |
| `CV-06` | Impressão | Impressora jato de tinta em **modo rascunho** (linhas/ArUco claros) | Fiduciais, QR e bolhas reconhecidos sem falha | ≥ 99% |
| `CV-07` | Iluminação | Sombra diagonal forte da mão/celular cobrindo metade do cartão | Normalização Gaussiana remove gradiente | ≥ 99% |
| `CV-08` | Iluminação | Luz fluorescente fraca (~150 lux) em sala de aula | Auto-captura e leitura corretas | ≥ 98,5% |
| `CV-09` | Câmera | Foto propositalmente tremida (motion blur) | Rejeitada pela variância do Laplaciano (não pontua erro) | 100% rejeitada |
| `CV-10` | Câmera | Fundo com mesa escura ou caderno quadriculado ao redor | ArUco `DICT_4X4_50` não gera falso positivo | 0 falsos cantos |
| `CV-11` | Escrita | Preenchimento padrão com caneta esferográfica **preta** | Estado `MARKED` em todas as opções marcadas | 100% |
| `CV-12` | Escrita | Preenchimento padrão com caneta esferográfica **azul claro** | Estado `MARKED` sem cair em `BLANK` | ≥ 99% |
| `CV-13` | Escrita | Preenchimento com **lápis grafite HB** firme | Estado `MARKED` | ≥ 99% |
| `CV-14` | Escrita | Preenchimento parcial ("um X" ou bolha meio preenchida) | Estado `MARKED` ou `AMBIGUOUS` (nunca `BLANK` silencioso) | 100% sinalizado |
| `CV-15` | Rasura | Duas bolhas preenchidas na mesma questão | Estado `MULTIPLE` + revisão destacada | 100% detectado |
| `CV-16` | Rasura | Bolha marcada a lápis e apagada com leve resíduo | `MARKED` na opção final ou `AMBIGUOUS` se resíduo forte | 0 erro silencioso |
| `CV-17` | Layout N-up | Cartão `2/A4` recortado com tesoura (borda torta ±3 mm) | `quietZoneMm` preserva detecção dos 4 ArUco | 100% exato |
| `CV-18` | Layout N-up | Cartão `4/A4` (`preset_10q_4up_preprinted`) com bolha `M` | 4 ArUco (`7 mm`) + QR (`14 mm`) + 10 questões lidos | ≥ 99,5% |
| `CV-19` | Seções | Cartão misto `preset_20q_2up_misto_discursiva` (`A–E` + `V/F` + discursiva) | Lê objetivas, `V/F` e soma corretamente nota discursiva (`0,0–3,0`) | 100% exato |
| `CV-20` | QR | Cartão de **outra prova** (`examId8` divergente) | Avisa usuário e oferece trocar para a prova correta | 100% detectado |
| `CV-21` | QR | Cartão com `tplHash6` divergente do snapshot | Bloqueia leitura automática para não desalinhar notas | 100% bloqueado |
| `CV-22` | QR | QR parcialmente riscado/manchado (~10% oclusão) | Correção nível `M` ainda decodifica payload | ≥ 95% |
| `CV-23` | Performance | Sessão contínua de **40 cartões seguidos** em Android intermediário | Latência média `< 250 ms`/cartão, zero travamento/crash | Sem OOM; `< 250 ms` |
| `CV-24` | Matrícula | Dígito de chamada duplicado ou em branco na grade `roll_bubbles` | Pausa auto-save e solicita seleção manual do aluno | 100% detectado |
