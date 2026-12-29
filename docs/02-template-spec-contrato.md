# 02 — Contrato `TemplateSpec v1`

O **`TemplateSpec v1`** é o contrato declarativo em JSON que garante flexibilidade total na montagem da folha de gabarito mantendo **100% de consistência geométrica** entre:
1. O **Preview ao vivo** no editor Flutter (`SheetLivePreview`);
2. O **Gerador de PDF vetorial** (`PdfSheetGenerator`);
3. O **Motor de Leitura Óptica** (`OmrEngine` / OpenCV).

- Schema formal (Draft `2020-12`): [`template_spec.v1.schema.json`](../schemas/template_spec.v1.schema.json)
- Exemplos prontos:
  - [`preset_10q_4up_preprinted.json`](../schemas/examples/preset_10q_4up_preprinted.json)
  - [`preset_20q_2up_misto_discursiva.json`](../schemas/examples/preset_20q_2up_misto_discursiva.json)
  - [`preset_45q_1up_enem.json`](../schemas/examples/preset_45q_1up_enem.json)

---

## 1. Convenção de Página A4 e Layouts N-up

Todas as dimensões de layout físico são definidas em **milímetros (`mm`)** sobre uma folha A4 (`210.0 × 297.0 mm`).

| `cardsPerPage` | Orientação da Página | Grade de Cartões | Dimensão Aproximada do Cartão* | Economia de Papel | Uso Típico |
| :---: | :---: | :---: | :---: | :---: | :--- |
| `1` | `portrait` | `1 × 1` | `190 × 277 mm` (`outerMarginMm: 10`) | 0% | Simulados de 30–180 questões (ex.: ENEM) |
| `1` | `landscape` | `1 × 1` | `277 × 190 mm` (`outerMarginMm: 10`) | 0% | Provas largas em 3–4 colunas |
| `2` | `portrait` | `1 col × 2 lin` | `194 × 137.5 mm` (`outerMarginMm: 8`, `cutGapMm: 6`) | **50%** | Provas bimestrais de 10–40 questões |
| `4` | `portrait` | `2 col × 2 lin` | `97 × 140.5 mm` (`outerMarginMm: 6`, `cutGapMm: 4`) | **75%** | Quizzes / listas rápidas de 5–20 questões |

*\*Valores antes de descontar a `quietZoneMm` interna e a metade do lado dos marcadores ArUco.*

### Linhas de corte (`cutLine: true`)
- Para `cardsPerPage == 2`: linha horizontal tracejada exatamente no centro (`y = heightMm / 2`), com pequeno ícone de tesoura nas extremidades externas à área dos fiduciais.
- Para `cardsPerPage == 4`: cruz tracejada em `x = widthMm / 2` e `y = heightMm / 2`.
- Cada cartão recortado carrega **independentemente** os seus 4 marcadores ArUco e o seu QR Code, tolerando cortes manuais imprecisos de até ±3 mm.

---

## 2. Marcadores Fiduciais ArUco (`DICT_4X4_50`)

Os 4 marcadores fiduciais definem o sistema de coordenadas do cartão e substituem os quadrados pretos simples usados por aplicativos legados.

| Posição no Cartão | Campo em `fiducials.markerIds` | ID ArUco |
| :--- | :--- | :---: |
| Canto superior esquerdo | `topLeft` | **`0`** |
| Canto superior direito | `topRight` | **`1`** |
| Canto inferior direito | `bottomRight` | **`2`** |
| Canto inferior esquerdo | `bottomLeft` | **`3`** |

### Tamanhos mínimos e `quietZoneMm`

| `cardsPerPage` | `sizeMm` recomendado | `quietZoneMm` mínima | Largura mínima efetiva na câmera (1080p) |
| :---: | :---: | :---: | :---: |
| `4` | `7.0 mm` | `2.5 mm` | ~45 px |
| `2` | `8.5 mm` | `2.8 mm` | ~55 px |
| `1` | `10.0 mm` | `3.0 mm` | ~65 px |

> **Regra de ouro de impressão:** nenhum texto, linha de tabela, ícone de tesoura ou QR Code pode invadir a faixa branca de `quietZoneMm` ao redor de cada ArUco.

---

## 3. Sistema de Coordenadas Normalizadas (`computedLayout`)

O `LayoutCalculator` executa duas etapas:
1. Resolve todas as caixas em milímetros dentro da área útil delimitada pelos **centros dos 4 marcadores ArUco** (`fiducialBoxMm.width × fiducialBoxMm.height`).
2. Normaliza cada bolha e região do QR para o intervalo `[0.0 .. 1.0]`:

```text
cx_norm = (cx_mm - origin_x_mm) / fiducialBoxMm.width
cy_norm = (cy_mm - origin_y_mm) / fiducialBoxMm.height
r_norm  = (diameterMm / 2.0) / fiducialBoxMm.width
```

No OpenCV, a imagem capturada é retificada por homografia para o quadrilátero canônico de tamanho:

```text
W_px = round(fiducialBoxMm.width  * canonicalPxPerMm)
H_px = round(fiducialBoxMm.height * canonicalPxPerMm)
```

O valor padrão de `canonicalPxPerMm` é **`10.0`** (para um cartão `1/A4` de `180 × 267 mm`, gera `1800 × 2670 px`; para `4/A4` de `86 × 130 mm`, gera `860 × 1300 px`). Para converter `r_norm` de volta para pixels na imagem retificada, multiplica-se por `W_px` (mantendo a escala isotrópica em ambos os eixos, ou usando `r_x = r_norm * W_px` e `r_y = r_norm * W_px` já que `W_px / H_px == width / height`).

---

## 4. Modos de Identificação do Aluno (`studentId.mode`)

| Modo | Comportamento no PDF | Comportamento no Scanner | Quando Recomendado |
| :--- | :--- | :--- | :--- |
| **`qr_preprinted`** | Gera **1 cartão por aluno ativo** da turma no mesmo PDF, já com Nome, Turma e `studentRef` no QR Code | Identifica o aluno automaticamente ao ler o QR (zero erro de bolha!) | Ensino Fundamental I/II e turmas onde preencher matrícula gera atraso ou erro |
| **`roll_bubbles`** | Gera um PDF genérico (pode ser fotocopiado) com grade de `rollDigits` (`1..6`) colunas de bolhas `0..9` | Lê a grade de dígitos e busca `roll_number` na turma vinculada | Provas com fotocópia em lote / simulados |
| **`manual_on_scan`** | Não imprime grade de matrícula; exibe apenas campo manuscrito de Nome | Após escanear, professor toca no nome do aluno numa lista rápida (com busca e filtro dos ainda não corrigidos) | Turmas pequenas ou alunos sem nº de chamada padronizado |

Quando `studentId.allowPaperSetBubble == true`, o `LayoutCalculator` adiciona uma mini-linha de bolhas (`A`, `B`, ...) para casos em que o caderno não foi pré-gravado no QR.

---

## 5. Tipos de Seção (`sections[].type`)

Um modelo suporta de `1` a `8` seções combinadas na mesma folha:

| Tipo | Campos Obrigatórios | Opções Permitidas | Exemplo de Uso |
| :--- | :--- | :--- | :--- |
| **`mcq`** | `startQuestionNumber`, `questionCount`, `options`, `weightCorrect`, `weightWrong` | `2` a `5` alternativas (ex.: `A–E`, `A–D`, `A–C`, `1–5`) | Questões objetivas tradicionais |
| **`true_false`** | Mesmos de `mcq`, porém `options` tem exatamente `2` itens | `["V", "F"]` ou `["C", "E"]` | Itens de Verdadeiro/Falso ou Certo/Errado |
| **`discursive_score`** | `discursiveConfig` (`integerMin`, `integerMax`, `decimalValues`, `filledBy: "teacher"`) | Grade com linha de inteiros (ex.: `0..3`) e linha de decimais (ex.: `.0`, `.5`) | Professor marca à caneta a nota da parte discursiva para o app somar automaticamente com a parte objetiva |

> **Regra de numeração:** seções `mcq` e `true_false` não podem ter intervalos de questões sobrepostos (`startQuestionNumber .. startQuestionNumber + questionCount - 1`).

---

## 6. Ergonomia de Bolhas (`bubbleStyle`)

| `sizePreset` | `diameterMm` padrão | `strokeWidthMm` | Espaçamento H/V mínimo | Indicação |
| :---: | :---: | :---: | :---: | :--- |
| **`P`** | `3.4 mm` | `0.22 mm` | `1.2 / 1.0 mm` | Simulados densos (45–100q em 1/A4) |
| **`M`** | `4.2 mm` | `0.25 mm` | `1.4 / 1.2 mm` | Padrão recomendado (equilíbrio espaço × legibilidade) |
| **`G`** | `5.0 mm` | `0.28 mm` | `1.6 / 1.4 mm` | Séries iniciais, baixa visão e simulados até 45q em 1/A4 |

- `shape`: `"circle"` (padrão) ou `"oval"` (largura `1.25 × diameterMm`, útil para letras mais legíveis dentro da bolha).
- `labelPlacement`: `"inside"` (letra impressa em cinza suave `50%` dentro da bolha para não atrapalhar o contraste do OMR) ou `"column_header"` (letras apenas no topo de cada coluna — visual estilo ENEM, ainda mais limpo para leitura óptica).
- `sampleInnerRatio`: padrão **`0.72`** (o OpenCV lê apenas o disco interno de raio `0.72 × r`, descartando completamente o anel preto da borda impressa).

---

## 7. Algoritmo de Auto-Fit e Detecção de Overflow

O `LayoutCalculator` valida instantaneamente cada mudança no editor de folha seguindo esta ordem determinística:

1. Calcula a **área útil do cartão** (`contentRect`) descontando `outerMarginMm`, metade de `cutGapMm`, `fiducials.sizeMm` e `fiducials.quietZoneMm`.
2. Reserva a faixa do **Cabeçalho** (altura mínima `12 mm` no modo `compact: true`, `24–38 mm` no modo padrão) e posiciona o **QR Code** (`qr.sizeMm + 2 * qr.quietZoneMm`) no canto definido por `qr.position`.
3. Se `studentId.mode == 'roll_bubbles'`, reserva a largura de `rollDigits` colunas × (`diameterMm + minHorizontalGapMm`) e altura de `10` linhas (`0..9`) + cabeçalho.
4. Distribui as `sections` nas colunas disponíveis (`1..4`), respeitando `breakBeforeSection` e altura de título de seção (`5.5 mm`).
5. Para cada coluna, compara `requiredHeightMm` com `availableHeightMm`.
6. **Se houver overflow**, o `LayoutCalculator` retorna `LayoutValidationResult.overflow` com a lista ordenada de **sugestões aplicáveis em 1 toque**:
   - (a) Aumentar o número de colunas (ex.: `2 → 3`);
   - (b) Reduzir o tamanho da bolha (`G → M → P`);
   - (c) Ativar `header.compact = true` ou mudar `labelPlacement` para `column_header`;
   - (d) Aumentar o espaço da folha (`4/A4 → 2/A4` ou `2/A4 → 1/A4`).

O gerador de PDF **nunca** exporta um modelo em estado de overflow sem que o problema seja resolvido.

---

## 8. Payload Compacto do QR Code

Formato textual delimitado por pipe (`|`), com correção de erro nível **`M`** (suporta até ~15% de sujeira/falha de toner, cabendo em QR Versão 2 ou 3 mesmo em cartões `4/A4`):

```text
v1|<examId8>|<tplHash6>|<paperSet>|<studentRef>
```

| Campo | Tamanho | Exemplo | Descrição |
| :--- | :---: | :--- | :--- |
| versão | `2 chars` | `v1` | Permite evoluir o protocolo sem quebrar cartões antigos |
| `examId8` | `8 chars` | `a9f31c02` | Identificador único curto da prova (`exams.exam_code8`) |
| `tplHash6` | `6 chars` | `7b4e11` | Primeiros 6 hex do SHA-256 de `template_snapshot_json` |
| `paperSet` | `1 char` | `A` | Caderno (`A`..`F`) |
| `studentRef` | `0..8 chars` | `017` ou vazio | Preenchido apenas no modo `qr_preprinted` |

**Exemplo genérico (`roll_bubbles`):** `v1|a9f31c02|7b4e11|A|` (22 bytes)
**Exemplo pré-identificado (`qr_preprinted`):** `v1|a9f31c02|7b4e11|A|017` (25 bytes)

### Regras de validação na leitura
- Se `examId8` não corresponder à prova aberta no scanner: exibe aviso *"Este cartão pertence à prova '<Título>' — abrir ela agora?"*.
- Se `tplHash6` divergir do snapshot atual: bloqueia a leitura automática e pede para conferir o modelo da folha (evita pontuar bolhas fora de posição).
- Se o QR estiver danificado/ilegível após 3 tentativas, o scanner permite fallback manual (`Selecionar Prova / Caderno / Aluno`) usando o layout da prova aberta, desde que os 4 marcadores ArUco tenham sido detectados corretamente.
