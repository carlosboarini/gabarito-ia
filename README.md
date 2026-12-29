# Gabarito IA — Especificação de Produto e Arquitetura

Aplicativo mobile **offline-first** voltado ao **professor individual** para criação flexível de folhas de gabarito (cartões-resposta), leitura óptica instantânea (OMR) pela câmera do celular, análise pedagógica local e integração nativa com o **Google Sheets**.

---

## 1. Proposta de Valor e Diferenciais vs. EvalBee

| Dimensão | EvalBee (Referência) | Gabarito IA (Nossa Proposta) |
| :--- | :--- | :--- |
| **Público-alvo** | Escolas, cursinhos e professores (muitos menus corporativos) | **Professor individual** no Brasil — fluxo enxuto em 4 abas |
| **Flexibilidade da folha** | Layouts relativamente fixos, voltados a padrões indianos/ingleses | **Construtor modular declarativo (`TemplateSpec v1`)**: 1, 2 ou 4 cartões por folha A4, seções mistas (`A–E` + `V/F` + nota discursiva), bolhas `P/M/G`, cabeçalho em português |
| **Identificação do aluno** | Foco em grade de matrícula por bolhas | **3 modos**: pré-identificado por aluno (Nome + QR individual), bolhas de nº de chamada (1–6 dígitos) ou manual no scan |
| **Marcadores de alinhamento** | Quadrados simples sujeitos a ruído de mesa/borda | **4 marcadores ArUco `DICT_4X4_50` (`ID 0..3`)** — imunes a rotação, dobra leve e escala de impressão (±15%) |
| **Operação offline** | Parcial (recursos avançados exigem nuvem) | **100% offline-first** (SQLite/Drift + PDF vetorial + OpenCV nativo local) |
| **Planilhas / Relatórios** | Exportação CSV/Excel manual | **Integração nativa Google Sheets API v4** (importa turmas + exporta 3 abas formatadas com fórmulas em 1 toque, de forma idempotente) |

---

## 2. Stack Tecnológica Definida

| Camada | Tecnologia | Papel |
| :--- | :--- | :--- |
| **App Mobile** | **Flutter `3.50.0` (Dart `3.14.0`)** | Base única Android e iOS, UI 60 fps e preview fiel da folha |
| **Estado e Modelos** | `flutter_riverpod` + `freezed` + `json_serializable` | Estado previsível, modelos imutáveis (`TemplateSpec`) e serialização segura |
| **Motor OMR Nativo** | **`opencv_dart` (FFI C++)** em `Isolate` dedicado | Detecção ArUco, homografia, QR e classificação de bolhas em `< 250 ms` |
| **Câmera** | `camera` | Stream `YUV420` (Android) / `BGRA` (iOS) com análise do plano de luminância (Y) |
| **Geração de PDF** | `pdf` (`pw.Document`) + `printing` | PDF vetorial offline em milímetros exatos com ArUco, QR e linhas de corte |
| **Banco Local** | **`drift` (SQLite tipado)** + `path_provider` | Persistência offline-first, migrações versionadas e consultas analíticas |
| **Google Sheets / Auth** | `google_sign_in` + `googleapis` (`sheets/v4`, `drive/v3`) | OAuth 2.0 progressivo com escopos mínimos (`drive.file` + `spreadsheets`) |

---

## 3. Índice da Documentação

| Documento | Descrição |
| :--- | :--- |
| [01 — Arquitetura e Dados](docs/01-arquitetura-e-dados.md) | Camadas Feature-First, diagrama de componentes, ADRs, schema completo SQLite (`Drift`) e regras de negócio/LGPD |
| [02 — Contrato `TemplateSpec v1`](docs/02-template-spec-contrato.md) | Geometria A4, layouts 1/2/4 por página, fiduciais ArUco, QR compacto, seções mistas, ergonomia de bolhas e algoritmo Auto-Fit |
| [03 — Wireframes e UX](docs/03-wireframes-e-ux.md) | Mapa de navegação (4 abas), wireframes ASCII anotados de todos os fluxos, estados vazios e tratamento de conflitos |
| [04 — Motor OMR, Visão e Testes](docs/04-omr-visao-e-testes.md) | Pipeline OpenCV C++ passo a passo, classificação adaptativa de bolhas, dataset sintético e 24 casos de teste (`CV-01`..`CV-24`) |
| [05 — Integração Google Sheets](docs/05-integracao-google-sheets.md) | OAuth 2.0 com escopos mínimos, importação de turmas, exportação idempotente em 3 abas (`batchUpdate`), fórmulas e resiliência |
| [06 — Backlog e Sprints](docs/06-backlog-e-sprints.md) | 6 Épicos, 4 Marcos, 8 Sprints de 1 semana, histórias com critérios de aceite (`US-01`..`US-24`), DoD e checklist pré-Marco 1 |
| [07 — Guia Câmera, OAuth e SQLite](docs/07-guia-camera-oauth-e-sqlite.md) | Configuração prática de Google Sign-In (SHA-1 / iOS / Web), permissões de câmera, `opencv_dart` e migrações SQLite |
| [08 — LGPD e Checklist de Release](docs/08-lgpd-e-checklist-release.md) | Política de privacidade LGPD, declarações Play Store/App Store e checklist final de publicação v1.0 |
| [Política de Privacidade (HTML)](docs/privacidade.html) | Página HTTPS pronta para GitHub Pages / Play Store / App Store |

### Schemas e Modelos de Referência

| Arquivo | Descrição |
| :--- | :--- |
| [template_spec.v1.schema.json](schemas/template_spec.v1.schema.json) | JSON Schema Draft `2020-12` formal para validação de qualquer modelo `TemplateSpec v1` |
| [preset_10q_4up_preprinted.json](schemas/examples/preset_10q_4up_preprinted.json) | Preset **Quiz 10q (`A–E`) — 4 cartões por A4** pré-identificado por QR |
| [preset_20q_2up_misto_discursiva.json](schemas/examples/preset_20q_2up_misto_discursiva.json) | Preset **Prova Bimestral 20q — 2 cartões por A4** (15 `A–E` + 5 `V/F` + nota discursiva `0,0–3,0`) |
| [preset_45q_1up_enem.json](schemas/examples/preset_45q_1up_enem.json) | Preset **Simulado 45q estilo ENEM — 1 cartão por A4** (3 colunas, 2 disciplinas, cadernos A e B) |

---

## 4. Fluxo Principal do Produto

```text
Turmas (manual / colar lista / Sheets)
   └─► Modelo Flexível de Folha (TemplateSpec v1)
          └─► Nova Prova (congela templateSnapshotJson)
                 ├─► Gerar PDF Vetorial (genérico ou pré-identificado por aluno)
                 ├─► Definir Gabarito (toque manual ou "Escanear Gabarito do Professor")
                 ├─► Scanner OMR (ArUco → Homografia → QR → Bolhas → Revisão)
                 └─► Relatórios Locais + Exportação 1-toque para Google Sheets (3 abas)
```

---

## 5. Resumo dos 4 Marcos (8 Sprints)

| Marco | Sprints | Entregáveis Principais | Critério de Saída |
| :--- | :--- | :--- | :--- |
| **Marco 1 — Núcleo e PDF** | S1–S2 | Fundação Flutter/Drift, `TemplateSpec v1`, `LayoutCalculator` com Auto-Fit, Editor visual de folhas e `PdfSheetGenerator` (1/2/4 por A4 com ArUco + QR) | PDFs reais impressos em impressora comum com margens, fiduciais e linhas de corte validados |
| **Marco 2 — Motor OMR e Câmera** | S3–S4 | `OmrEngine` (`opencv_dart` em `Isolate`), câmera em tempo real com captura automática, overlay colorido e revisão manual de conflitos | ≥ 99,5% de acurácia em marcações válidas, 0% falsos positivos silenciosos em conflitos, `< 250 ms`/folha |
| **Marco 3 — Fluxo Completo e Relatórios** | S5–S6 | Turmas, Provas, Gabarito por scan, anulação com recálculo retroativo, Análise de Itens e boletim individual compartilhável (imagem/PDF) | Turma de 30 alunos corrigida offline em `< 2 min` com relatórios coerentes |
| **Marco 4 — Google Sheets e Release** | S7–S8 | Google Sign-In progressivo, importação de turmas via Sheets, exportação idempotente em 3 abas formatadas, testes finais e build de loja | Exportação/re-exportação após anular questão atualiza as 3 abas sem erro + release Android/iOS pronto |

---

## 6. Como rodar o app

```bash
flutter pub get
flutter analyze
flutter test
flutter run -d chrome      # Preview rápido mobile/web
flutter build web --release
```
