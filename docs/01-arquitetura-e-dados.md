# 01 — Arquitetura e Modelo de Dados

Este documento define a arquitetura de software do **Gabarito IA**, as decisões técnicas principais (ADRs), o schema completo do banco local **SQLite (`Drift`)** e as regras de negócio transversais.

---

## 1. Princípios Arquiteturais

1. **Offline-first absoluto:** o professor deve conseguir criar modelos, gerar PDFs, cadastrar turmas, definir gabaritos, escanear provas e visualizar relatórios **sem nenhuma conexão com a internet**.
2. **Fonte única de verdade (`TemplateSpec v1`):** o mesmo contrato declarativo alimenta o preview no editor, o gerador vetorial de PDF e o motor de leitura óptica (OpenCV).
3. **Isolamento de processamento pesado:** toda operação de visão computacional roda em `Isolate` dedicado usando `opencv_dart` (FFI C++), mantendo a UI Flutter em 60 fps.
4. **Imutabilidade de provas aplicadas:** ao criar uma prova, uma cópia congelada do modelo (`templateSnapshotJson`) é gravada na tabela `exams`, garantindo que edições futuras no modelo jamais corrompam a leitura de provas antigas.
5. **Privacidade por padrão (LGPD):** os dados de alunos, notas e imagens das folhas permanecem exclusivamente no dispositivo do professor e, quando explicitamente exportados, na pasta `Gabarito IA/` do Google Drive do próprio professor.

---

## 2. Estrutura de Diretórios (`Feature-First + Clean Layers`)

```text
lib/
├── main.dart
├── app/
│   ├── app.dart                      # MaterialApp.router, tema claro/escuro, locale pt_BR
│   ├── router.dart                   # go_router com ShellRoute (4 abas) + rotas modais
│   └── providers.dart                # Providers globais (DB, Auth, OmrEngine, Preferences)
├── core/
│   ├── db/
│   │   ├── app_database.dart         # Drift database, tabelas, migrações e foreign keys
│   │   ├── tables/                   # Uma classe de tabela por entidade SQLite
│   │   └── daos/                     # DAOs tipados com queries reativas (Stream)
│   ├── models/
│   │   ├── template_spec.dart        # Modelos Freezed alinhados a template_spec.v1.schema.json
│   │   ├── normalized_layout.dart    # NormalizedBubbleMap gerado pelo LayoutCalculator
│   │   └── grading_rules.dart        # Pesos, anulação, arredondamento e status
│   ├── storage/
│   │   └── scan_image_store.dart     # Persistência e compactação WebP/JPEG das folhas recortadas
│   └── utils/
│       ├── score_calculator.dart     # Cálculo determinístico e recálculo retroativo
│       └── item_analysis.dart        # Dificuldade (p), distratores e Discriminação de Kelley (D)
└── features/
    ├── templates/                    # Construtor flexível de folhas + presets + PDF
    │   ├── domain/
    │   │   ├── layout_calculator.dart
    │   │   └── preset_repository.dart
    │   ├── pdf/
    │   │   ├── aruco_renderer.dart   # Matriz DICT_4X4_50 vetorial para PDF/Canvas
    │   │   └── pdf_sheet_generator.dart
    │   └── presentation/
    │       ├── templates_screen.dart
    │       ├── template_editor_screen.dart
    │       └── widgets/sheet_live_preview.dart
    ├── classes/                      # Turmas, alunos e importação via Google Sheets
    │   ├── data/class_repository.dart
    │   └── presentation/
    │       ├── classes_screen.dart
    │       ├── class_detail_screen.dart
    │       └── sheets_import_sheet.dart
    ├── exams/                        # Provas, gabarito (manual ou por scan), anulação
    │   ├── data/exam_repository.dart
    │   └── presentation/
    │       ├── exams_screen.dart
    │       ├── exam_detail_screen.dart
    │       ├── create_exam_screen.dart
    │       └── answer_key_screen.dart
    ├── scanner/                      # Câmera contínua + OpenCV FFI + revisão pós-scan
    │   ├── engine/
    │   │   ├── omr_engine.dart       # Interface abstrata (desacopla opencv_dart)
    │   │   ├── opencv_omr_engine.dart
    │   │   ├── omr_isolate_worker.dart
    │   │   └── qr_payload_codec.dart # Codec v1|<examId8>|<tplHash6>|<paperSet>|<studentRef>
    │   └── presentation/
    │       ├── scanner_screen.dart
    │       ├── scan_review_screen.dart
    │       └── widgets/omr_overlay_painter.dart
    ├── reports/                      # Relatórios locais, boletim compartilhável e Google Sheets
    │   ├── export/
    │   │   ├── student_report_generator.dart
    │   │   └── local_csv_xlsx_exporter.dart
    │   ├── sheets/
    │   │   ├── google_auth_service.dart
    │   │   └── google_sheets_exporter.dart
    │   └── presentation/
    │       ├── exam_report_screen.dart
    │       ├── item_analysis_screen.dart
    │       └── student_report_screen.dart
    └── settings/                     # Cabeçalho padrão, conta Google e calibração do scanner
        └── presentation/settings_screen.dart
```

---

## 3. Diagrama de Componentes e Fluxo de Dados

```mermaid
flowchart TD
    UI["Camada de UI Flutter (4 Abas)"] --> RP["Riverpod Controllers / Notifiers"]
    RP --> DB["Drift / SQLite Local"]
    RP --> FS["Armazenamento Local (Imagens WebP/JPEG)"]
    RP --> LC["LayoutCalculator (TemplateSpec -> BubbleMap)"]
    LC --> PDF["PdfSheetGenerator (ArUco + QR + Bolhas)"]
    LC --> OMR["OmrEngine (Interface Abstrata)"]
    UI --> CAM["Camera Stream (YUV420 / BGRA)"]
    CAM --> ISO["Worker Isolate (opencv_dart / C++ FFI)"]
    ISO --> OMR
    OMR --> CALC["ScoreCalculator & ItemAnalysis"]
    CALC --> DB
    RP --> EXP["LocalExporter (CSV/XLSX/PDF Boletim)"]
    RP --> GS["GoogleSheetsExporter (Sheets v4 + Drive v3)"]
    GS --> API["Google Cloud OAuth 2.0 (drive.file + spreadsheets)"]
```

---

## 4. Decisões Arquiteturais (ADRs Resumidas)

### ADR-01: Offline-first com SQLite (`Drift`) e login Google progressivo
- **Contexto:** escolas brasileiras frequentemente têm Wi-Fi instável ou inexistente em sala de aula.
- **Decisão:** toda a operação local usa `Drift` (SQLite). Não há login obrigatório na abertura do app; o `google_sign_in` é solicitado apenas quando o professor toca em **Importar Turma do Sheets** ou **Exportar para Google Sheets**.
- **Consequência:** abertura instantânea, custo zero de servidor backend para o MVP e maior confiança em relação à privacidade.

### ADR-02: `TemplateSpec v1` como fonte única + snapshot congelado na prova
- **Contexto:** alterar um modelo reutilizável não pode quebrar a leitura de cartões já impressos para provas anteriores.
- **Decisão:** ao criar uma prova em `exams`, serializamos o `TemplateSpec` completo (incluindo `computedLayout` já resolvido) na coluna `template_snapshot_json`. O `tplHash6` gravado no QR Code deriva desse snapshot.
- **Consequência:** consistência absoluta entre impressão e leitura, mesmo meses após o modelo original ser editado ou excluído.

### ADR-03: Marcadores Fiduciais ArUco `DICT_4X4_50` (`ID 0..3`)
- **Contexto:** quadrados pretos simples (como em leitores legados) sofrem falsos positivos com mesas escuras, bordas de caderno ou recortes tortos nos layouts `2/A4` e `4/A4`.
- **Decisão:** usar 4 marcadores **ArUco `DICT_4X4_50`** fixos: `ID 0` (superior esquerdo), `ID 1` (superior direito), `ID 2` (inferior direito), `ID 3` (inferior esquerdo).
- **Consequência:** detecção inequívoca dos 4 cantos, correção automática de rotação (mesmo de ponta-cabeça) e imunidade a variações de escala de impressão (±15%).

### ADR-04: Abstração `OmrEngine` sobre `opencv_dart`
- **Contexto:** `opencv_dart` acelera o MVP por fornecer bindings FFI e binários pré-compilados com `aruco` e `objdetect`, mas aumenta o tamanho do APK/IPA.
- **Decisão:** toda chamada OpenCV fica encapsulada atrás da interface `OmrEngine` em `lib/features/scanner/engine/omr_engine.dart`.
- **Consequência:** se a redução de binário se tornar prioritária na v2, basta criar uma implementação C++ mínima compilada apenas com `core`, `imgproc`, `calib3d` e `objdetect` sem alterar UI, domínio ou testes de negócio.

---

## 5. Schema do Banco de Dados Local (`Drift` / SQLite)

Todas as chaves estrangeiras devem ser ativadas com `PRAGMA foreign_keys = ON;`. Datas são armazenadas em **epoch UTC (milissegundos)** e valores monetários/notas usam `REAL` arredondados conforme `gradingDefaults.roundingDecimals` na camada de domínio.

### 5.1. Tabela `templates`
Armazena presets de fábrica e modelos personalizados do professor.

| Coluna | Tipo SQLite | Restrições | Descrição |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | `PRIMARY KEY` | UUID v4 ou slug do preset (ex.: `preset_10q_4up_preprinted`) |
| `template_version` | `INTEGER` | `NOT NULL DEFAULT 1` | Incrementada a cada edição estrutural |
| `name` | `TEXT` | `NOT NULL` | Nome exibido na galeria |
| `cards_per_page` | `INTEGER` | `NOT NULL CHECK (cards_per_page IN (1, 2, 4))` | Desnormalizado para filtro rápido |
| `student_id_mode` | `TEXT` | `NOT NULL CHECK (student_id_mode IN ('qr_preprinted','roll_bubbles','manual_on_scan'))` | Modo de identificação |
| `question_count` | `INTEGER` | `NOT NULL` | Total de questões objetivas (`mcq` + `true_false`) |
| `spec_json` | `TEXT` | `NOT NULL` | JSON validado contra `template_spec.v1.schema.json` |
| `is_preset` | `INTEGER` | `NOT NULL DEFAULT 0` | `1` para presets somente-leitura (duplicáveis) |
| `updated_at` | `INTEGER` | `NOT NULL` | Timestamp UTC (ms) |

### 5.2. Tabela `classes`

| Coluna | Tipo SQLite | Restrições | Descrição |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | `PRIMARY KEY` | UUID v4 |
| `name` | `TEXT` | `NOT NULL` | Ex.: `9º Ano B` |
| `academic_year` | `INTEGER` | `NOT NULL` | Ex.: `2027` |
| `subject` | `TEXT` | `NULL` | Disciplina opcional padrão |
| `source_sheet_id` | `TEXT` | `NULL` | ID da planilha Google de origem (quando importada) |
| `source_sheet_tab` | `TEXT` | `NULL` | Nome da aba de origem |
| `created_at` | `INTEGER` | `NOT NULL` | Timestamp UTC (ms) |
| `updated_at` | `INTEGER` | `NOT NULL` | Timestamp UTC (ms) |

### 5.3. Tabela `students`

| Coluna | Tipo SQLite | Restrições | Descrição |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | `PRIMARY KEY` | UUID v4 |
| `class_id` | `TEXT` | `NOT NULL REFERENCES classes(id) ON DELETE CASCADE` | Turma proprietária |
| `roll_number` | `INTEGER` | `NOT NULL` | Nº de chamada (usado no modo `roll_bubbles`) |
| `student_ref` | `TEXT` | `NOT NULL` | Código curto alfanumérico (`<= 8 chars`) gravado no QR pré-identificado |
| `name` | `TEXT` | `NOT NULL` | Nome completo do aluno |
| `email` | `TEXT` | `NULL` | E-mail opcional para envio do boletim |
| `active` | `INTEGER` | `NOT NULL DEFAULT 1` | `0` para aluno transferido (preserva histórico) |

- **Índice único:** `UNIQUE(class_id, roll_number)` e `UNIQUE(class_id, student_ref)`.

### 5.4. Tabela `exams`

| Coluna | Tipo SQLite | Restrições | Descrição |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | `PRIMARY KEY` | UUID v4 |
| `exam_code8` | `TEXT` | `NOT NULL UNIQUE` | 8 chars base32/hex gravados no QR (`examId8`) |
| `class_id` | `TEXT` | `NOT NULL REFERENCES classes(id) ON DELETE RESTRICT` | Turma avaliada |
| `template_id` | `TEXT` | `NULL REFERENCES templates(id) ON DELETE SET NULL` | Modelo de origem (referência) |
| `tpl_hash6` | `TEXT` | `NOT NULL` | 6 chars hex do SHA-256 de `template_snapshot_json` |
| `template_snapshot_json` | `TEXT` | `NOT NULL` | Cópia congelada do `TemplateSpec v1` com `computedLayout` |
| `title` | `TEXT` | `NOT NULL` | Ex.: `Avaliação Bimestral — Frações` |
| `subject` | `TEXT` | `NULL` | Disciplina |
| `exam_date` | `INTEGER` | `NOT NULL` | Data da aplicação (epoch UTC ms) |
| `paper_sets_json` | `TEXT` | `NOT NULL DEFAULT '["A"]'` | Ex.: `["A","B"]` |
| `status` | `TEXT` | `NOT NULL CHECK (status IN ('draft','ready','grading','completed'))` | Estágio atual |
| `max_score` | `REAL` | `NOT NULL` | Nota máxima efetiva da prova |
| `created_at` | `INTEGER` | `NOT NULL` | Timestamp UTC (ms) |
| `updated_at` | `INTEGER` | `NOT NULL` | Timestamp UTC (ms) |

### 5.5. Tabela `answer_keys`

| Coluna | Tipo SQLite | Restrições | Descrição |
| :--- | :--- | :--- | :--- |
| `exam_id` | `TEXT` | `NOT NULL REFERENCES exams(id) ON DELETE CASCADE` | Prova |
| `paper_set` | `TEXT` | `NOT NULL DEFAULT 'A'` | Caderno (`A`..`F`) |
| `question_number` | `INTEGER` | `NOT NULL` | Nº da questão (`1..300`) |
| `section_id` | `TEXT` | `NOT NULL` | ID da seção no `template_snapshot_json` |
| `correct_options_json` | `TEXT` | `NOT NULL` | Ex.: `["C"]` (array permite mais de uma correta aceita) |
| `weight_correct` | `REAL` | `NOT NULL` | Pontuação de acerto |
| `weight_wrong` | `REAL` | `NOT NULL DEFAULT 0.0` | Penalidade por erro (`<= 0`) |
| `weight_blank` | `REAL` | `NOT NULL DEFAULT 0.0` | Penalidade por questão em branco (`<= 0`) |
| `is_annulled` | `INTEGER` | `NOT NULL DEFAULT 0` | `1` quando questão anulada (ponto atribuído a todos) |

- **Chave primária composta:** `PRIMARY KEY (exam_id, paper_set, question_number)`.

### 5.6. Tabela `submissions`

| Coluna | Tipo SQLite | Restrições | Descrição |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | `PRIMARY KEY` | UUID v4 |
| `exam_id` | `TEXT` | `NOT NULL REFERENCES exams(id) ON DELETE CASCADE` | Prova |
| `student_id` | `TEXT` | `NULL REFERENCES students(id) ON DELETE SET NULL` | Aluno vinculado (`NULL` enquanto pendente de identificação) |
| `detected_roll` | `TEXT` | `NULL` | Dígitos lidos na grade `roll_bubbles` |
| `detected_student_ref` | `TEXT` | `NULL` | `studentRef` lido do QR pré-identificado |
| `paper_set` | `TEXT` | `NOT NULL DEFAULT 'A'` | Caderno identificado |
| `answers_json` | `TEXT` | `NOT NULL` | Mapa `{ "1": { "state": "MARKED", "selected": ["B"], "conf": 0.94 } }` |
| `objective_score` | `REAL` | `NOT NULL` | Soma das questões objetivas |
| `discursive_score` | `REAL` | `NOT NULL DEFAULT 0.0` | Nota lida do bloco `discursive_score` (ou editada) |
| `total_score` | `REAL` | `NOT NULL` | Nota final após arredondamento |
| `correct_count` | `INTEGER` | `NOT NULL` | Total de acertos |
| `wrong_count` | `INTEGER` | `NOT NULL` | Total de erros (inclui `MULTIPLE`) |
| `blank_count` | `INTEGER` | `NOT NULL` | Total em branco |
| `annulled_count` | `INTEGER` | `NOT NULL` | Total de anuladas |
| `status` | `TEXT` | `NOT NULL CHECK (status IN ('ok','conflict','edited','unassigned'))` | Estado da correção |
| `warped_image_path` | `TEXT` | `NULL` | Caminho relativo da imagem retificada (WebP/JPEG ~90 KB) |
| `manually_edited` | `INTEGER` | `NOT NULL DEFAULT 0` | `1` se professor ajustou alguma bolha ou matrícula |
| `scanned_at` | `INTEGER` | `NOT NULL` | Timestamp UTC (ms) |

- **Índices:** `CREATE INDEX idx_submissions_exam ON submissions(exam_id);` e `CREATE UNIQUE INDEX idx_submissions_exam_student ON submissions(exam_id, student_id) WHERE student_id IS NOT NULL;` (impede duplicidade silenciosa para o mesmo aluno na mesma prova).

### 5.7. Tabela `sheet_exports`

| Coluna | Tipo SQLite | Restrições | Descrição |
| :--- | :--- | :--- | :--- |
| `id` | `TEXT` | `PRIMARY KEY` | UUID v4 |
| `exam_id` | `TEXT` | `NOT NULL UNIQUE REFERENCES exams(id) ON DELETE CASCADE` | 1 planilha principal por prova (idempotência) |
| `google_sheet_id` | `TEXT` | `NOT NULL` | ID da planilha no Google Drive |
| `google_sheet_url` | `TEXT` | `NOT NULL` | URL direta para abertura no Sheets |
| `folder_id` | `TEXT` | `NULL` | ID da pasta `Gabarito IA/` no Drive |
| `last_synced_at` | `INTEGER` | `NOT NULL` | Timestamp UTC da última exportação bem-sucedida |
| `last_sync_status` | `TEXT` | `NOT NULL CHECK (last_sync_status IN ('synced','pending','error'))` | Estado de sincronização |
| `last_error_message` | `TEXT` | `NULL` | Último erro amigável para retry |
| `synced_submission_count` | `INTEGER` | `NOT NULL DEFAULT 0` | Quantidade de alunos enviados no último sync |

---

## 6. Regras de Negócio Críticas

1. **Recálculo retroativo:** qualquer alteração em `answer_keys` (troca de alternativa correta, peso ou `is_annulled`) dispara dentro de uma única **transação SQLite** o recálculo de todas as linhas de `submissions` daquela prova/caderno, e marca `sheet_exports.last_sync_status = 'pending'` quando existir planilha vinculada.
2. **Questão anulada:** quando `is_annulled = 1`, todos os alunos recebem `weight_correct` integralmente para aquela questão, ela é contabilizada em `annulled_count` (não em `correct_count` nem `wrong_count`) e aparece destacada como `ANULADA` na aba `Análise de Itens`.
3. **Dupla marcação (`MULTIPLE`):** por padrão é pontuada como `weight_wrong` e sinalizada na tela de revisão para confirmação do professor (caso tenha sido apenas sujeira no papel ou rasura leve).
4. **Duplicidade de aluno no scan:** ao identificar um `student_id` já existente em `submissions` para o mesmo `exam_id`, o scanner **bloqueia o auto-save** e exibe o modal *"Aluno já corrigido (Nota X) — Substituir, Corrigir matrícula ou Descartar?"*.
5. **Piso de nota final:** se `gradingDefaults.allowNegativeFinalScore == false`, a nota final é limitada em `max(0.0, total_score)`.
6. **Exclusão segura:** excluir uma prova remove em cascata `answer_keys`, `submissions`, `sheet_exports` e apaga os arquivos de imagem correspondentes em `scan_image_store`, **sem** apagar a planilha no Google Drive do professor.
