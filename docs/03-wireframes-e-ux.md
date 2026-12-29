# 03 — Wireframes e Experiência de Uso (UX)

A interface do **Gabarito IA** foi desenhada para o **professor individual em contexto de sala de aula**: poucas opções por tela, uso confortável com uma mão, alto contraste para leitura em ambientes claros, feedback tátil/sonoro no scanner e zero jargão técnico.

---

## 1. Mapa de Navegação (4 Abas + Fluxos Modais)

```mermaid
flowchart LR
    T1["Aba 1: Provas"] --> NE["Nova Prova (Modal)"]
    T1 --> ED["Detalhe da Prova"]
    ED --> PDF["Preview e Compartilhar PDF"]
    ED --> AK["Gabarito (Toque ou Scan)"]
    ED --> SC["Scanner OMR em Tempo Real"]
    SC --> RV["Revisão Pós-Scan / Conflitos"]
    ED --> RP["Relatório da Turma"]
    RP --> IA["Análise de Itens"]
    RP --> SR["Boletim Individual (WhatsApp/PDF)"]
    RP --> GS["Sincronizar Google Sheets"]

    T2["Aba 2: Modelos"] --> TE["Construtor Flexível de Folha"]
    TE --> PDF2["Teste de Impressão PDF"]

    T3["Aba 3: Turmas"] --> CD["Detalhe da Turma / Alunos"]
    T3 --> IMP["Importar Turma (Colar ou Sheets)"]

    T4["Aba 4: Configurações"] --> GAUTH["Conta Google (OAuth)"]
    T4 --> CAL["Calibração do Scanner"]
```

---

## 2. Wireframes das Telas Principais

### 2.1. Aba 1 — Provas (Home) e Detalhe da Prova

```text
┌────────────────────────────────────┐   ┌────────────────────────────────────┐
│ Gabarito IA              [🔍] [⚙️] │   │ ← Avaliação Bimestral    [⋮]       │
│────────────────────────────────────│   │ 9º Ano B • 20 questões • 2 por A4  │
│ [Todas]  [Em correção]  [Concluídas│   │────────────────────────────────────│
│                                    │   │  ┌─────────┬─────────┬──────────┐  │
│ ┌────────────────────────────────┐ │   │  │ 32 / 38 │   7,4   │  Em dia  │  │
│ │ Avaliação Bimestral — Frações  │ │   │  │ Corrig. │  Média  │  Sheets  │  │
│ │ 9º Ano B • 28/12/2026          │ │   │  └─────────┴─────────┴──────────┘  │
│ │ ██████████████░░  32/38        │ │   │  ████████████████░░░░░░  84%       │
│ │ Média: 7,4   •   2 por A4      │ │   │                                    │
│ │ [ Escanear ]    [ Relatório ]  │ │   │ ┌──────────────┐ ┌──────────────┐  │
│ └────────────────────────────────┘ │   │ │ 📄 Gerar PDF │ │ ✓ Gabarito   │  │
│                                    │   │ │ (38 alunos)  │ │ (20/20 def.) │  │
│ ┌────────────────────────────────┐ │   │ └──────────────┘ └──────────────┘  │
│ │ Quiz 10q — Equações            │ │   │                                    │
│ │ 8º Ano A • Pré-identificado    │ │   │ ┌────────────────────────────────┐ │
│ │ ░░░░░░░░░░░░░░░░  0/30         │ │   │ │  📷  ESCANEAR CARTÕES (32/38)  │ │
│ │ [ Gerar PDF ]   [ Gabarito ]   │ │   │ └────────────────────────────────┘ │
│ └────────────────────────────────┘ │   │                                    │
│                        ┌─────────┐ │   │ Alunos pendentes (6)  [Ver todos]  │
│                        │ + Prova │ │   │ • 04 Bruno Lima        Pendente    │
│                        └─────────┘ │   │ • 11 Carla Souza       Pendente    │
│────────────────────────────────────│   │ • 19 Diego Alves       Conflito ⚠  │
│  [Provas] [Modelos] [Turmas] [Cfg] │   │ ────────────────────────────────── │
└────────────────────────────────────┘   │ [📊 Relatórios]  [🟢 Google Sheets]│
                                         └────────────────────────────────────┘
```

- **Estado vazio (`Provas`):** ilustração leve + texto *"Crie sua primeira prova em 30 segundos"* + 2 CTAs: **Criar Nova Prova** e **Explorar Modelos de Folha**.
- **Atalhos contextuais no card:** quando `gabarito` ainda não foi preenchido, o botão primário muda para `Definir Gabarito`; após pronto, vira `Escanear`.

---

### 2.2. Construtor Flexível de Folha (`TemplateEditorScreen`)

O diferencial central do produto: tela dividida entre **Preview vetorial fiel ao PDF** (topo) e **controles modulares em 4 abas** (base).

```text
┌────────────────────────────────────┐
│ ← Novo Modelo     [Duplicar] [Salvar]
│────────────────────────────────────│
│  ┌──────────────────────────────┐  │
│  │  ▢  CABECALHO COMPACTO  ⊞QR │  │  ← Preview ao vivo em proporção real
│  │     Nome: _______________    │  │    (tocar expande em tela cheia)
│  │     1 ○A ○B ○C ○D ○E         │  │
│  │     2 ○A ○B ○C ○D ○E         │  │
│  │  ┄┄┄┄┄┄┄ linha de corte ┄┄┄  │  │
│  │  ▢     (2º cartão/A4)   ▢    │  │
│  └──────────────────────────────┘  │
│  ⚠ Não coube na página (faltam 8mm)│  ← Banner dinâmico de Auto-Fit
│  [ Ajustar p/ 3 colunas ]  [M → P] │
│────────────────────────────────────│
│ [Página] [Ident.] [Seções] [Cabec.]│
│                                    │
│ Cartões por folha A4:              │
│   ( ) 1/A4    (•) 2/A4    ( ) 4/A4 │
│ Orientação:   (•) Retrato ( ) Pais.│
│ Linha de corte pontilhada:   [ON]  │
│ Tamanho das bolhas:  [P] [•M] [G]  │
│ Formato:        (•) Círculo ( ) Oval│
│ Letra: (•) Na bolha ( ) No topo    │
│                                    │
│        [ Pré-visualizar PDF ]      │
└────────────────────────────────────┘
```

#### Conteúdo das 4 abas do Editor
1. **`Página`:** `cardsPerPage` (`1 / 2 / 4`), orientação (`portrait / landscape`), margens, `cutLine`, `bubbleStyle` (`P / M / G`, círculo/oval, letra dentro/no topo).
2. **`Ident.`:** seletor entre `Pré-identificado (QR + Nome por aluno)`, `Bolhas de Nº de Chamada (1–6 dígitos)` e `Manual no scan`, mais toggle de cadernos (`A`, `B`, `C`, `D`).
3. **`Seções`:** lista reordenável com `+ Adicionar Seção` (`Múltipla Escolha`, `V/F ou C/E`, `Nota Discursiva`), colunas (`1..4`), quebra antes da seção, peso de acerto/erro e número inicial.
4. **`Cabec.`:** toggles rápidos (Logo, Escola, Título, Disciplina, Data, Nota Máxima, Instruções em português, Modo compacto) e campos manuscritos.

- **Feedback imediato:** se houver overflow, o botão `Salvar` continua permitindo rascunho, mas `Pré-visualizar PDF` fica bloqueado até aplicar uma sugestão de Auto-Fit ou ajustar manualmente.

---

### 2.3. Cadastro de Gabarito (`AnswerKeyScreen`)

```text
┌────────────────────────────────────┐
│ ← Gabarito — Avaliação Bimestral   │
│ Caderno: [● A] [ B ]      20 / 20  │
│────────────────────────────────────│
│ ┌────────────────────────────────┐ │
│ │ 📷 Escanear Gabarito Professor │ │  ← Preenche todas as bolhas em 2s!
│ └────────────────────────────────┘ │
│                                    │
│ Q01  (A) (B) (●C) (D) (E)   [0,4] │
│ Q02  (●A) (B) (C) (D) (E)   [0,4] │
│ Q03  (A) (B) (C) (D) (E) [ANULADA] │  ← Toque longo ou ícone de lixeira/ban
│ Q04  (A) (●B) (C) (D) (E)   [0,4] │
│ ...                                │
│ Q16  (●V) (F)               [0,2] │
│────────────────────────────────────│
│ ℹ Ao salvar, 32 provas já corrigi- │
│   das serão recalculadas na hora.  │
│              [ Salvar Gabarito ]   │
└────────────────────────────────────┘
```

- **Regra de segurança:** alterar gabarito ou anular questão quando `submissions > 0` abre confirmação resumindo o impacto (*"32 notas serão recalculadas e a planilha no Google Sheets ficará pendente de atualização"*).

---

### 2.4. Scanner OMR em Tempo Real e Revisão Pós-Scan

```text
┌────────────────────────────────────┐   ┌────────────────────────────────────┐
│ [✕]  28/38 lidos  •  Caderno A [⚡]│   │ ← Revisão  •  Ana Beatriz (#07)    │
│                                    │   │────────────────────────────────────│
│    ┏━━                      ━━┓    │   │   ┌────────────────────────────┐   │
│    ┃   ┌──────────────────┐   ┃    │   │   │  [Imagem retificada]       │   │
│    ┃   │  Alinhe os 4     │   ┃    │   │   │  Q01  ●C (verde ✓)         │   │
│    ┃   │  marcadores nos  │   ┃    │   │   │  Q02  ●B (verm. ✕) ○A (am.)│   │
│    ┃   │  cantos do cartão│   ┃    │   │   │  Q03  ●A ●D (laranja ⚠)    │   │
│    ┃   └──────────────────┘   ┃    │   │   └────────────────────────────┘   │
│    ┗━━                      ━━┛    │   │  Toque em qualquer questão abaixo  │
│                                    │   │  para corrigir manualmente:        │
│    [✓] 4 ArUco detectados          │   │  Q03 [⚠ Dupla] (A)(B)(C)(D)(E)     │
│        Segure firme...             │   │  Discursiva: [ 2,5 ▾ ]             │
│────────────────────────────────────│   │────────────────────────────────────│
│ Auto-salvar: [ON]   [ Capturar ]   │   │ Nota: 7,6 / 10,0  (15✓ 4✕ 1⚠)     │
└────────────────────────────────────┘   │ [Descartar]   [ Salvar e Próximo ] │
                                         └────────────────────────────────────┘
```

#### Sinais visuais, sonoros e táteis
- **Cantoneiras brancas:** buscando fiduciais.
- **Cantoneiras verdes + vibração curta:** 4 ArUco encontrados, checando foco/estabilidade.
- **Bip agudo + flash branco sutil:** frame capturado e processado em `< 250 ms`.
- **Som grave duplo:** conflito detectado (duplicidade, rasura `MULTIPLE`, marcação `AMBIGUOUS` ou matrícula ausente) → **pausa o auto-save** e abre a tela de revisão focando exatamente o item problemático.

#### Modal de Duplicidade
```text
┌────────────────────────────────────┐
│ ⚠ Cartão já corrigido              │
│ Ana Beatriz (#07) já possui nota   │
│ 7,2 registrada às 14:18.           │
│                                    │
│ [ Substituir pela nova leitura ]   │
│ [ Trocar aluno manualmente     ]   │
│ [ Descartar esta leitura       ]   │
└────────────────────────────────────┘
```

---

### 2.5. Aba 3 — Gestão de Turmas e Importação via Google Sheets

```text
┌────────────────────────────────────┐   ┌────────────────────────────────────┐
│ Turmas                      [+Nova]│   │ ← Importar do Google Sheets        │
│────────────────────────────────────│   │────────────────────────────────────│
│ ┌────────────────────────────────┐ │   │ 1. Link ou ID da planilha:         │
│ │ 9º Ano B (2027)    38 alunos   │ │   │ [ https://docs.google.com/...   ]  │
│ │ 🟢 Vinculada ao Google Sheets  │ │   │                                    │
│ └────────────────────────────────┘ │   │ 2. Aba selecionada: [ Lista ▾ ]    │
│ ┌────────────────────────────────┐ │   │ 3. Mapeamento de colunas:          │
│ │ 8º Ano A (2027)    30 alunos   │ │   │    Nº Chamada: [ Col A — Nº ▾ ]    │
│ │ Local                          │ │   │    Nome:       [ Col B — Nome ▾ ]  │
│ └────────────────────────────────┘ │   │    E-mail:     [ Col C — (opc.) ▾] │
│                                    │   │────────────────────────────────────│
│ Atalhos de criação rápida:         │   │ Prévia (38 alunos detectados):     │
│ [ 📋 Colar lista de nomes (texto) ]│   │  01  Alice Ferreira                │
│ [ 🟢 Importar do Google Sheets    ]│   │  02  Arthur Mendes                 │
│                                    │   │  03  Beatriz Costa                 │
│────────────────────────────────────│   │  ⚠ 0 duplicatas • 0 vazios         │
│  [Provas] [Modelos] [Turmas] [Cfg] │   │         [ Importar 38 Alunos ]     │
└────────────────────────────────────┘   └────────────────────────────────────┘
```

---

### 2.6. Relatórios, Análise de Itens e Sincronização Google Sheets

```text
┌────────────────────────────────────┐   ┌────────────────────────────────────┐
│ ← Relatório — Avaliação Bimestral  │   │ ← Análise de Itens (32 provas)     │
│ [Resumo] [Itens] [Alunos]          │   │────────────────────────────────────│
│────────────────────────────────────│   │ Filtro: [Mais erradas ▾]           │
│ Média: 7,4  Mediana: 7,6  Máx: 9,8 │   │                                    │
│                                    │   │ Q07 • Difícil (22% acerto) ⚠       │
│ Distribuição de notas:             │   │ Gab: C | A:12% B:53% C:22% D:13%   │
│ 0-2  ▏ 1                           │   │ Discriminação (D): -0,08 (Revisar!)│
│ 2-4  ▍ 2                           │   │                                    │
│ 4-6  ██ 6                          │   │ Q12 • Média (66% acerto) ✓         │
│ 6-8  ██████ 15                     │   │ Gab: A | A:66% B:16% C:9% D:9%     │
│ 8-10 ███ 8                         │   │ Discriminação (D): +0,42 (Ótima)   │
│────────────────────────────────────│   │                                    │
│ Boletim individual: tocar no aluno │   │ Q03 • ANULADA (ponto p/ todos)     │
│ abre imagem anotada + botão enviar │   │────────────────────────────────────│
│ no WhatsApp / E-mail / PDF.        │   │ ℹ Legenda D (Kelley):              │
│────────────────────────────────────│   │   ≥ 0,30 Ótima | < 0,15 Revisar    │
│ [🟢 Atualizar Google Sheets] [XLSX]│   └────────────────────────────────────┘
└────────────────────────────────────┘
```

- **Sheet de status do Google Sheets:** exibe timestamp do último envio, link direto *"Abrir no Google Sheets"*, quantidade de alunos sincronizados e botão de retry caso esteja offline/com erro.

---

## 3. Diretrizes de Acessibilidade e Ergonomia

- Alvo mínimo de toque em botões e bolhas de edição: **`48 × 48 dp`**.
- Nunca depender apenas de cor para distinguir status (sempre combinar **cor + ícone/texto**: verde `✓`, vermelho `✕`, laranja `⚠`).
- Contraste mínimo **WCAG AA (4.5:1)** em todos os textos e badges sobre fundos claros/escuros.
- Feedback háptico opcional desativável nas configurações do scanner.
