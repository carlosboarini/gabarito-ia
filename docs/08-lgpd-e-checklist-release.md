# 08 — LGPD, Privacidade e Checklist de Release v1.0

Guia de conformidade com a **Lei Geral de Proteção de Dados (Lei nº 13.709/2018)**, preenchimento das lojas (Google Play e App Store) e checklist técnico final antes da publicação do **Gabarito IA** (`US-24`).

---

## 1. Arquitetura de Privacidade (Offline-First)

| Categoria de Dado | Onde fica armazenado | Sai do dispositivo? | Retenção / Exclusão |
| :--- | :--- | :--- | :--- |
| Turmas e lista de alunos (`name`, `roll_number`, `email`) | SQLite local (`gabarito_ia.db`) | **Somente** se o professor exportar para o próprio Google Sheets | Removível ao excluir turma ou limpar dados do app |
| Provas, gabaritos e notas calculadas | SQLite local (`gabarito_ia.db`) | **Somente** se o professor acionar envio ao Google Sheets | `ON DELETE CASCADE` ao excluir a prova |
| Recorte retificado do cartão (`JPEG < 120 KB`) | Pasta privada do app (`gabarito_scans/<examId>/`) | **Nunca** enviado a servidores próprios; só entra no PDF se o professor compartilhar o boletim | Removido automaticamente em `deleteExam` via `ScanImageStore` |
| Planilhas Excel (`.xlsx`) e CSV | Pasta local (`gabarito_exports/`) ou download do navegador | **Somente** se o professor compartilhar manualmente | Controle direto do usuário |
| Credenciais Google OAuth | Sessão gerenciada pelo SO / `google_sign_in` | Token trafega apenas entre o aparelho e `googleapis.com` | Botão **Desconectar** revoga sessão local imediatamente |

> **Zero servidor intermediário**: o Gabarito IA não possui backend próprio, não coleta telemetria comportamental, não exibe anúncios e não armazena dados de alunos fora do dispositivo do professor ou da conta Google pessoal do próprio professor.

---

## 2. Modelo de Política de Privacidade (Publicar em HTTPS antes do envio às lojas)

1. **Controlador e Finalidade**: O aplicativo **Gabarito IA** atua como ferramenta local de produtividade docente. O professor (ou instituição de ensino) é o controlador dos dados dos alunos inseridos, utilizados exclusivamente para correção de avaliações e geração de boletins.
2. **Base Legal (LGPD, Art. 7º e Art. 14)**: Execução de atividades pedagógicas legítimas sob responsabilidade da escola ou do professor, com minimização estrita de dados (recomenda-se usar apenas **Nº de chamada** e primeiro nome/iniciais quando possível, especialmente para menores de 18 anos).
3. **Permissões do Dispositivo**:
   - **Câmera**: usada apenas durante a captura dos cartões-resposta e do gabarito do professor. Nenhum vídeo ou foto é gravado em nuvem.
   - **Galeria de Fotos**: acessada apenas quando o professor escolhe manualmente uma imagem para leitura OMR.
   - **Internet / Conta Google (opcional)**: usada apenas mediante ação explícita do professor para ler ou criar planilhas no próprio Google Drive (`drive.file` e `spreadsheets`).
4. **Escopos Mínimos Google**: `https://www.googleapis.com/auth/drive.file` (somente arquivos criados ou abertos pelo app) e `https://www.googleapis.com/auth/spreadsheets`.
5. **Segurança e Retenção**: Os dados residem no armazenamento isolado (*sandbox*) do aplicativo. Excluir uma prova apaga imediatamente as leituras e os arquivos JPEG retificados associados.
6. **Direitos do Titular**: Solicitações de acesso, correção ou exclusão podem ser atendidas diretamente pelo professor dentro do aplicativo (edição de aluno, exclusão de prova ou limpeza de dados).
7. **Contato do Responsável**: *(Substituir pelo e-mail de suporte oficial antes da publicação.)*

---

## 3. Declarações das Lojas

### Google Play — *Data Safety*
- **Coleta de dados pelo desenvolvedor**: **Não** (nenhum dado é enviado a servidores do desenvolvedor).
- **Compartilhamento com terceiros**: **Não**.
- **Uso de câmera/galeria**: processamento local no aparelho para leitura óptica (OMR).
- **Google OAuth**: opcional, acionado apenas pelo usuário para sua própria conta Google.

### Apple App Store — *App Privacy*
- **Dados vinculados ao usuário**: **Nenhum** (sem backend de analytics ou contas proprietárias).
- **Tracking**: **Não**.
- **Strings de permissão (`Info.plist`)**: `NSCameraUsageDescription` e `NSPhotoLibraryUsageDescription` já configuradas em português.

---

## 4. Checklist Técnico de Release v1.0 (`US-24`)

### Código e Qualidade
- [x] `flutter analyze` sem erros ou avisos.
- [x] Bateria automatizada verde (`flutter test`, incluindo SQLite, `ScanImageStore`, `.xlsx`, PDFs, Google Auth/Sheets e benchmark sintético de 60 cartões `US-10`).
- [x] `flutter build web --release` + *Wasm dry run* aprovados.
- [x] Limpeza de imagens órfãs (`ScanImageStore.deleteExamImages`) conectada a `deleteExam`.
- [x] Processamento OMR fora da *main thread* via `compute` (`Isolate`) em Android/iOS.

### Configuração Externa e Assinatura (executar na máquina de release)
- [ ] Cadastrar **Keystore de release Android** (`key.properties` fora do Git) e SHA-1/SHA-256 de produção no Google Cloud Console.
- [ ] Preencher `REVERSED_CLIENT_ID` em `ios/Runner/Info.plist` e configurar Bundle ID / *Signing Team* no Xcode.
- [ ] Ativar **Google Drive API** e **Google Sheets API** no projeto GCP e publicar a tela de consentimento OAuth.
- [ ] Publicar a Política de Privacidade (seção 2) em URL HTTPS pública.

### Bateria Física Final (3 aparelhos distintos)
- [ ] Validar `CV-01`..`CV-24` em condições reais de sala de aula (luz fluorescente, sombra da mão, folha dobrada, lápis fraco, impressora térmica/jato de tinta).
- [ ] Executar **40 leituras seguidas** em cada aparelho sem crash, travamento ou crescimento de memória.
- [ ] Gerar e testar **APK/AAB release** (`flutter build appbundle --release`) e **Archive iOS** (`flutter build ipa --release`).
- [ ] Confirmar geração/abertura do `.xlsx` offline no Microsoft Excel, LibreOffice Calc e Google Sheets.
