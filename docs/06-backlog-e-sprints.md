# 06 — Backlog e Planejamento de Sprints

Roadmap executável para entregar a **v1.0 do Gabarito IA** em **4 Marcos / 8 Sprints de 1 semana** (8 semanas totais para um desenvolvedor focado), dividido em **6 Épicos**.

---

## 1. Visão Geral dos Marcos e Sprints

| Marco | Sprint | Foco Principal | Épicos |
| :--- | :---: | :--- | :--- |
| **Marco 1 — Núcleo e PDF** | **S1** | Fundação Flutter, `Drift`/SQLite, navegação 4 abas e modelos `TemplateSpec v1` | E1, E2 |
| **Marco 1 — Núcleo e PDF** | **S2** | `LayoutCalculator` com Auto-Fit, Editor visual de folhas e `PdfSheetGenerator` (ArUco + QR) | E2 |
| **Marco 2 — Motor OMR e Câmera** | **S3** | `OmrEngine` (`opencv_dart` em `Isolate`), dataset sintético e calibração | E3 |
| **Marco 2 — Motor OMR e Câmera** | **S4** | Câmera em tempo real, auto-captura, overlay colorido, revisão de conflitos e bateria física | E3 |
| **Marco 3 — Fluxo e Relatórios** | **S5** | Gestão de Turmas, Provas, gabarito manual / por scan e recálculo retroativo | E4 |
| **Marco 3 — Fluxo e Relatórios** | **S6** | Painel de relatórios, Análise de Itens, boletim individual compartilhável e exportação XLSX/CSV | E5 |
| **Marco 4 — Google Sheets e Release** | **S7** | Google Sign-In progressivo, importação de turmas e exportação idempotente em 3 abas | E6 |
| **Marco 4 — Google Sheets e Release** | **S8** | Testes ponta a ponta, otimização de tamanho/memória, checklist LGPD e build de loja | E6 |

---

## 2. Backlog Detalhado por Épico

### Épico 1 — Fundação Flutter, `Drift`/SQLite e Navegação (Sprint 1)

| ID | História | Pri. | Pts | Dep. | Critérios de Aceite |
| :--- | :--- | :---: | :---: | :---: | :--- |
| `US-01` | Configurar projeto Flutter `3.50`, `Riverpod`, `go_router`, tema claro/escuro e `pt-BR` | `P0` | 3 | — | App compila no Android/iOS com `ShellRoute` das 4 abas (`Provas`, `Modelos`, `Turmas`, `Configurações`) e lints sem alertas. |
| `US-02` | Implementar banco local `Drift` com as 7 tabelas e `PRAGMA foreign_keys = ON` | `P0` | 5 | `US-01` | Migração inicial cria `templates`, `classes`, `students`, `exams`, `answer_keys`, `submissions` e `sheet_exports`; testes de DAO validam cascatas e índices únicos. |
| `US-03` | Implementar modelos Freezed `TemplateSpec v1` e seed dos 3 presets de fábrica | `P0` | 3 | `US-02` | Os 3 JSONs em `schemas/examples/` carregam sem erro no boot, respeitando `template_spec.v1.schema.json`. |
| `US-04` | Implementar `ScanImageStore` para salvar/excluir imagens retificadas compactadas | `P1` | 2 | `US-02` | Salva imagens WebP/JPEG `< 120 KB`; excluir uma prova remove seus arquivos locais sem deixar órfãos. |

---

### Épico 2 — Construtor Flexível de Folha e PDF Vetorial (Sprints 1–2)

| ID | História | Pri. | Pts | Dep. | Critérios de Aceite |
| :--- | :--- | :---: | :---: | :---: | :--- |
| `US-05` | Implementar `LayoutCalculator` com coordenadas normalizadas e Auto-Fit | `P0` | 8 | `US-03` | Calcula `fiducialBoxMm`, `qrRegion`, `rollDigits` e `bubbles` para `1/A4`, `2/A4` e `4/A4`; detecta overflow e retorna sugestões acionáveis. Testes unitários cobrem os 3 presets. |
| `US-06` | Implementar `ArucoRenderer` vetorial (`DICT_4X4_50`, IDs `0..3`) e `QrPayloadCodec` | `P0` | 5 | `US-05` | Gera matrizes exatas para os IDs `0..3` com `quietZoneMm >= 2.5 mm`; `QrPayloadCodec` faz encode/decode com validação de versão e hash. |
| `US-07` | Implementar `PdfSheetGenerator` (genérico e pré-identificado por aluno) | `P0` | 8 | `US-06` | Gera PDFs offline em mm exatos para `1/A4`, `2/A4` e `4/A4` com linhas pontilhadas de corte, cabeçalho customizável, seções mistas (`mcq`, `true_false`, `discursive_score`) e 1 cartão/aluno no modo `qr_preprinted`. |
| `US-08` | Construir `TemplateEditorScreen` com preview ao vivo e banner de Auto-Fit | `P0` | 8 | `US-05`, `US-07` | As 4 abas (`Página`, `Ident.`, `Seções`, `Cabec.`) atualizam o preview em tempo real; botões de Auto-Fit corrigem overflow em 1 toque; bloqueia exportação PDF enquanto houver overflow. |

---

### Épico 3 — Motor OMR Nativo e Câmera em Tempo Real (Sprints 3–4)

| ID | História | Pri. | Pts | Dep. | Critérios de Aceite |
| :--- | :--- | :---: | :---: | :---: | :--- |
| `US-09` | Criar interface `OmrEngine`, implementação `opencv_dart` e `OmrIsolateWorker` | `P0` | 13 | `US-06` | Executa em `Isolate`: extrai plano Y, detecta ArUco `0..3`, faz homografia (`10 px/mm`), lê QR, remove sombra Gaussiana e classifica bolhas (`MARKED`, `BLANK`, `MULTIPLE`, `AMBIGUOUS`). Todos os `cv.Mat` liberados via `.dispose()`. |
| `US-10` | Gerar script/bateria de dataset sintético (≥ 300 cartões) e testes automatizados de visão | `P0` | 5 | `US-07`, `US-09` | Pipeline roda contra imagens com rotação, perspectiva, sombra, escala 85–115%, dupla marcação e preenchimento fraco atingindo `>= 99.5%` de acurácia válida e `0%` erro silencioso em conflitos. |
| `US-11` | Construir `ScannerScreen` com câmera contínua, feedback visual/sonoro e auto-captura | `P0` | 8 | `US-09` | Cantoneiras mudam para verde quando 4 ArUco são detectados e estáveis (`delta < 12 px`, Laplaciano OK); dispara bip/vibração e captura em `< 250 ms`. |
| `US-12` | Construir `ScanReviewScreen` com overlay colorido, edição manual e modal de duplicidade | `P0` | 8 | `US-11` | Exibe bolhas verdes/vermelhas/amarelas/laranjas sobre imagem retificada; permite editar qualquer questão/discursiva em 1 toque; pausa auto-save em conflitos e duplicidades. |

---

### Épico 4 — Turmas, Provas, Gabarito e Recálculo (Sprint 5)

| ID | História | Pri. | Pts | Dep. | Critérios de Aceite |
| :--- | :--- | :---: | :---: | :---: | :--- |
| `US-13` | Implementar gestão de Turmas e Alunos (manual + colar lista de texto) | `P0` | 5 | `US-02` | Permite criar/editar turmas, colar 40 nomes de uma vez com numeração automática e inativar aluno sem perder histórico. |
| `US-14` | Implementar criação de Provas com snapshot congelado (`templateSnapshotJson`) | `P0` | 5 | `US-08`, `US-13` | Gera `examCode8` e `tplHash6`; editar o modelo original posteriormente não altera a prova nem a leitura dos seus cartões já impressos. |
| `US-15` | Construir `AnswerKeyScreen` (toque manual, anulação e **"Escanear Gabarito do Professor"**) | `P0` | 8 | `US-12`, `US-14` | Professor pode definir gabarito tocando nas bolhas ou escaneando uma folha preenchida; suporta múltiplos cadernos (`A..F`). |
| `US-16` | Implementar `ScoreCalculator` com recálculo retroativo transacional | `P0` | 5 | `US-15` | Alterar gabarito, peso ou anular questão recalcula todas as `submissions` da prova dentro de uma transação SQLite e marca `sheet_exports.last_sync_status = 'pending'`. |

---

### Épico 5 — Relatórios Locais e Análise de Itens (Sprint 6)

| ID | História | Pri. | Pts | Dep. | Critérios de Aceite |
| :--- | :--- | :---: | :---: | :---: | :--- |
| `US-17` | Implementar `ItemAnalysis` (dificuldade $p$, distratores e índice de discriminação $D$ de Kelley) | `P0` | 5 | `US-16` | Calcula corretamente $D = p_{\text{top }27\%} - p_{\text{bottom }27\%}$ quando $N \ge 10$ (ou exibe `N/A`); destaca questões anuladas e com $D < 0.15$. |
| `US-18` | Construir `ExamReportScreen` (histograma, KPIs, filtro por status) e `ItemAnalysisScreen` | `P0` | 5 | `US-17` | Exibe média, mediana, maior/menor nota, distribuição e ranking das questões mais erradas, funcionando 100% offline. |
| `US-19` | Construir `StudentReportScreen` com boletim visual/PDF compartilhável (WhatsApp/E-mail) | `P1` | 5 | `US-18` | Gera imagem/PDF individual contendo nota, resumo por seção e foto retificada/anotada do cartão; abre folha nativa de compartilhamento. |
| `US-20` | Implementar exportação local offline em `.csv` e `.xlsx` | `P1` | 3 | `US-18` | Gera planilha local com abas equivalentes (`Resumo`, `Matriz`, `Análise de Itens`) mesmo sem internet. |

---

### Épico 6 — Integração Google Sheets e Release v1.0 (Sprints 7–8)

| ID | História | Pri. | Pts | Dep. | Critérios de Aceite |
| :--- | :--- | :---: | :---: | :---: | :--- |
| `US-21` | Implementar `GoogleAuthService` com OAuth 2.0 progressivo (`drive.file` + `spreadsheets`) | `P0` | 5 | `US-01` | Login só é pedido ao usar Sheets; renova token silenciosamente; botão de desconectar limpa sessão com segurança. |
| `US-22` | Construir assistente de importação de turmas via Google Sheets (`SheetsImportSheet`) | `P0` | 5 | `US-13`, `US-21` | Cola link ou seleciona planilha, lista abas, mapeia colunas (`Nº`, `Nome`, `E-mail`) com prévia e faz deduplicação segura. |
| `US-23` | Implementar `GoogleSheetsExporter` idempotente em 3 abas via `batchUpdate` | `P0` | 8 | `US-18`, `US-21` | Cria pasta `Gabarito IA/`, cria/atualiza planilha única por prova com `Resumo da Turma` (fórmulas), `Matriz de Respostas` (formatação condicional) e `Análise de Itens`; trata erros `401/403/404/429` e modo offline. |
| `US-24` | Hardening pré-release: calibração do scanner, testes E2E, revisão LGPD e builds Android/iOS | `P0` | 8 | `US-10`..`US-23` | Bateria física (`CV-01`..`CV-24`) aprovada em 3 aparelhos; APK/AAB release assinado; Política de Privacidade publicada; zero crash em 40 scans seguidos. |

---

## 3. Definição de Pronto (DoD)

Uma história só é considerada **Pronta** quando:
- [ ] Código segue as camadas definidas em [`01-arquitetura-e-dados.md`](01-arquitetura-e-dados.md) e passa em `flutter analyze` sem erros ou warnings novos.
- [ ] Regras de domínio têm testes unitários cobrindo caminhos felizes e casos de borda.
- [ ] Mudanças em `TemplateSpec` mantêm compatibilidade com [`template_spec.v1.schema.json`](../schemas/template_spec.v1.schema.json) e os 3 presets.
- [ ] Mudanças no `OmrEngine` passam na bateria sintética sem queda de acurácia e com liberação explícita de memória nativa (`cv.Mat.dispose()`).
- [ ] Telas validam acessibilidade básica (`48 × 48 dp` mínimos, cor + ícone/texto, contraste WCAG AA) e modo offline.

---

## 4. Checklist Antes de Iniciar o Marco 1

- [x] Stack confirmada: **Flutter `3.50.0` + `opencv_dart` (FFI nativo) + `Drift`/SQLite + Google Sheets API v4**.
- [x] Nome do projeto definido: **Gabarito IA** (`gabarito_ia`).
- [x] Contrato `TemplateSpec v1` e 3 presets validados.
- [x] Wireframes, pipeline OMR, matriz `CV-01`..`CV-24` e especificação Google Sheets concluídos.
- [x] Aprovação do usuário para criar o projeto Flutter em `/home/antigravity/gabarito_ia/` e concluir as entregas de código da v1.0 (`US-01`..`US-24` em software: SQLite, `ScanImageStore`, `VisionOmrEngine` com `Isolate`, benchmark sintético, foto retificada + overlay, PDF individual, `.xlsx` offline, Google Auth/Sheets e guia LGPD).
- [ ] *(Necessário antes da publicação em loja)* Criar projeto no Google Cloud Console (SHA-1 Android / Bundle ID iOS), publicar Política de Privacidade HTTPS e executar bateria física `CV-01`..`CV-24` em 3 aparelhos.
