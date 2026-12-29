# 05 — Integração Nativa com Google Sheets

A integração com **Google Sheets** é cidadã de primeira classe no **Gabarito IA**: funciona diretamente do celular do professor via **Google Sign-In + Google Sheets API v4 + Drive API v3**, **sem backend intermediário** e usando os escopos mínimos recomendados pelo Google.

---

## 1. Autenticação OAuth 2.0 e Escopos Mínimos

| Escopo OAuth 2.0 | Finalidade | Motivo da Escolha |
| :--- | :--- | :--- |
| `https://www.googleapis.com/auth/drive.file` | Criar a pasta `Gabarito IA/` e ler/atualizar **apenas** arquivos criados ou explicitamente selecionados pelo usuário no app | Evita a auditoria demorada/custosa de escopo restrito do Google Drive (`drive` completo) e protege a privacidade do professor |
| `https://www.googleapis.com/auth/spreadsheets` | Ler abas na importação de turmas e escrever dados, fórmulas e formatação condicional na exportação | Necessário para o `batchUpdate` das 3 abas |

### Configuração necessária no Google Cloud Console (Pré-requisito do Marco 4)
1. Criar projeto dedicado (`gabarito-ia-prod` e `gabarito-ia-dev`).
2. Ativar as APIs **Google Sheets API** e **Google Drive API**.
3. Configurar a **Tela de Consentimento OAuth** (tipo *Externo*, em português, listando os 2 escopos acima e link de Política de Privacidade).
4. Criar credenciais:
   - **Android:** OAuth Client ID com `package_name` + **SHA-1** de debug e de release (Google Play App Signing).
   - **iOS:** OAuth Client ID com `Bundle ID` e `REVERSED_CLIENT_ID` adicionado em `Info.plist`.
5. **Login progressivo:** o usuário nunca é forçado a conectar sua conta Google para usar o app offline; o fluxo `google_sign_in` só dispara quando ele toca em **Importar do Sheets** ou **Exportar para Google Sheets**.

---

## 2. Importação de Turmas via Google Sheets

### Fluxo técnico
1. Professor cola o **link da planilha** (regex extrai `spreadsheetId` de `/spreadsheets/d/<ID>/...`) ou seleciona um arquivo já criado/autorizado.
2. App chama `spreadsheets.get(fields: "properties.title,sheets.properties")` para listar as abas.
3. App lê as primeiras 10 linhas da aba escolhida (`spreadsheets.values.get`) e sugere o mapeamento automático das colunas procurando por nomes comuns em português:
   - `Nº de Chamada`: `nº`, `numero`, `chamada`, `matricula`, `roll`;
   - `Nome`: `nome`, `aluno`, `estudante`, `name`;
   - `E-mail` (opcional): `email`, `e-mail`, `contato`.
4. Professor confirma o mapeamento na prévia e toca em **Importar**.
5. **Deduplicação e integridade:**
   - Linhas com nome vazio são ignoradas e contabilizadas no aviso;
   - Se a coluna `Nº de Chamada` estiver ausente ou vazia, o app gera numeração sequencial `1..N`;
   - Ao re-importar uma turma já existente, alunos existentes são atualizados por `roll_number` e novos alunos são inseridos (preservando `student_id` e histórico de notas anteriores).

---

## 3. Exportação Idempotente (1 Toque) em 3 Abas

### Convenção no Google Drive
- Na primeira exportação, o app procura (ou cria) a pasta raiz **`Gabarito IA/`** no Drive do professor usando `drive.files.list` / `drive.files.create`.
- Cria uma planilha nomeada: `<Título da Prova> — <Turma> (<DD-MM-AAAA>)`.
- Salva `google_sheet_id`, `google_sheet_url` e `folder_id` na tabela local `sheet_exports`.
- **Idempotência:** em exportações subsequentes (ex.: depois de escanear os alunos que faltaram ou após anular a questão 7), o app **atualiza a mesma planilha** sem criar arquivos duplicados e sem quebrar links já compartilhados com a coordenação.

### Aba 1 — `Resumo da Turma`
Visão consolidada pronta para fechamento de bimestre.

| Col | Cabeçalho | Tipo / Origem | Observação |
| :---: | :--- | :--- | :--- |
| `A` | `Nº` | Inteiro | `students.roll_number` |
| `B` | `Aluno` | Texto | `students.name` |
| `C` | `Nota Final` | Número (`0.00`) | `submissions.total_score` |
| `D` | `% Acerto` | Porcentagem (`0.0%`) | Fórmula `=IF(E2+F2+G2=0, 0, E2/(E2+F2+G2))` |
| `E` | `Acertos` | Inteiro | `submissions.correct_count` |
| `F` | `Erros` | Inteiro | `submissions.wrong_count` |
| `G` | `Em Branco` | Inteiro | `submissions.blank_count` |
| `H` | `Anuladas` | Inteiro | `submissions.annulled_count` |
| `I` | `Objetiva` | Número | `submissions.objective_score` |
| `J` | `Discursiva` | Número (opcional) | Exibida somente se o modelo tiver `discursive_score` |
| `K` | `Caderno` | Texto | `A`, `B`, ... |
| `L` | `Status` | Texto | `Corrigida`, `Revisada`, `Pendente`, `Conflito` |
| `M` | `Data da Correção` | Data/Hora | Formato `DD/MM/YYYY HH:mm` |

- **Bloco de Estatísticas (abaixo do último aluno + 1 linha em branco):**
  - `Média`: `=AVERAGE(C2:C39)`
  - `Mediana`: `=MEDIAN(C2:C39)`
  - `Maior Nota`: `=MAX(C2:C39)`
  - `Menor Nota`: `=MIN(C2:C39)`
  - `Total Corrigidas`: `=COUNTIF(L2:L39, "Corrigida")+COUNTIF(L2:L39, "Revisada")`

### Aba 2 — `Matriz de Respostas`
Grade completa para auditoria e conferência pedagógica.

- **Linha 1 (cabeçalho congelado):** `Nº` | `Aluno` | `Caderno` | `Q01` | `Q02` | ... | `Qn` | `Nota Final`
- **Linha 2 (gabarito oficial, fundo azul claro):** `—` | `GABARITO OFICIAL` | `A` | `C` | `A` | ... | `V` | `<maxScore>`
- **Linhas 3+ (alunos):** valor marcado (`A`, `B`, `C`, `D`, `E`, `V`, `F`), `-` (em branco) ou `MULTI` (dupla marcação).
- **Regras de formatação condicional via `batchUpdate` (`addConditionalFormatRule`):**
  - **Verde claro (`#D9EAD3`):** resposta igual ao gabarito (`=D3=D$2`);
  - **Vermelho claro (`#F4CCCC`):** resposta diferente do gabarito e não vazia/não `-` (`=AND(D3<>"-", D3<>"", D3<>D$2, D$2<>"ANUL.")`);
  - **Cinza claro (`#EFEFEF`):** em branco (`=D3="-"`);
  - **Amarelo claro (`#FFF2CC`):** questão anulada (`=D$2="ANUL."`).

> Quando a prova tiver múltiplos cadernos (`A`, `B`), adiciona-se uma coluna de referência ou uma sub-aba/linha de gabarito por caderno para que a formatação condicional compare sempre contra o gabarito correto.

### Aba 3 — `Análise de Itens`
Diagnóstico estatístico automático para revisão em sala e melhoria das próximas provas.

| Col | Cabeçalho | Cálculo / Fórmula |
| :---: | :--- | :--- |
| `A` | `Questão` | `Q01` .. `Qn` |
| `B` | `Seção` | Título da seção no modelo |
| `C` | `Gabarito` | Alternativa correta ou `ANULADA` |
| `D` | `% Acerto (p)` | Proporção de alunos que acertaram (`0.0%`) |
| `E` | `Dificuldade` | `Fácil` ($p \ge 0.70$), `Média` ($0.30 \le p < 0.70$), `Difícil` ($p < 0.30$) |
| `F` | `Discriminação (D)` | Índice de Kelley: $D = p_{\text{top }27\%} - p_{\text{bottom }27\%}$ |
| `G` | `Diagnóstico` | `Ótima` ($D \ge 0.30$), `Aceitável` ($0.15 \le D < 0.30$), `Revisar!` ($D < 0.15$) |
| `H..` | `%A`, `%B`, `%C`, `%D`, `%E`, `%Branco`, `%Multi` | Distribuição percentual das escolhas dos alunos (evidencia distratores) |

- **Semáforo condicional na coluna `Diagnóstico`:** verde para `Ótima`, amarelo para `Aceitável`, vermelho para `Revisar!`.
- **Nota para turmas pequenas:** quando houver menos de 10 provas corrigidas, a coluna `Discriminação (D)` exibe `N/A (mín. 10)` para evitar conclusões estatísticas distorcidas.

---

## 4. Ordem Atômica de Execução (`spreadsheets.batchUpdate`)

1. Limpar intervalos das 3 abas (ou garantir criação das abas ausentes preservando IDs internos das abas).
2. Gravar todos os valores e fórmulas em uma única chamada `spreadsheets.values.batchUpdate` (`valueInputOption: "USER_ENTERED"`).
3. Aplicar estilos (cabeçalho em negrito, linhas congeladas, largura automática de colunas, formatos numéricos/percentuais e regras de formatação condicional) em uma única chamada `spreadsheets.batchUpdate`.
4. Atualizar `sheet_exports` no SQLite com `last_synced_at = now()`, `last_sync_status = 'synced'` e `synced_submission_count`.

---

## 5. Resiliência e Tratamento de Erros

| Cenário | Comportamento do App |
| :--- | :--- |
| **Sem internet no momento do toque** | Mantém `last_sync_status = 'pending'`, exibe aviso *"Sem conexão — dados salvos localmente; tente sincronizar quando voltar à internet"* e permite exportação local `.xlsx`/`.csv`. |
| **Planilha excluída manualmente no Drive (`404`)** | Não quebra o app: exibe diálogo *"A planilha anterior não foi encontrada. Deseja criar uma nova planilha atualizada?"* e substitui `google_sheet_id` apenas após confirmação. |
| **Token expirado / revogado (`401` / `403`)** | Tenta renovação silenciosa 1 vez (`signInSilently`); se falhar, solicita reconexão amigável mantendo o status `pending`. |
| **Limite de taxa da API (`429` / `503`)** | Backoff exponencial com jitter (3 tentativas: `1 s`, `2 s`, `4 s`) antes de reportar erro temporário. |
| **Permissão negada ao importar link não autorizado (`403`)** | Orienta o professor a selecionar o arquivo pelo fluxo autorizado ou colar a lista de alunos diretamente. |
