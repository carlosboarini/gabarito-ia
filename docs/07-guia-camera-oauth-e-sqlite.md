# 07 — Guia de Produção: Câmera, Google Sign-In (OAuth 2.0) e SQLite

Este guia reúne tudo o que é necessário para publicar o **Gabarito IA** em **Android** e **iOS** reais usando as camadas já integradas no código (`camera`, `image_picker`, `google_sign_in`, `GoogleSheetsApiClient` e `SqliteStorageRepository`).

---

## 1. Google Sign-In (OAuth 2.0) e Google Sheets API v4

O app usa **login progressivo** e apenas os **escopos mínimos**:
- `https://www.googleapis.com/auth/drive.file` (cria a pasta `Gabarito IA/` e edita somente arquivos criados/autorizados pelo usuário);
- `https://www.googleapis.com/auth/spreadsheets` (lê turmas e grava as 3 abas com fórmulas e formatação condicional).

### Passo a passo no Google Cloud Console
1. Crie um projeto no Google Cloud Console (ex.: `gabarito-ia-prod`).
2. Em **APIs e Serviços → Biblioteca**, ative:
   - **Google Sheets API**
   - **Google Drive API**
3. Em **Tela de permissão OAuth**:
   - Tipo: **Externo** (ou Interno se for uso escolar em domínio próprio).
   - Adicione os dois escopos acima e o link de Política de Privacidade.
4. Em **Credenciais → Criar credenciais → ID do cliente OAuth**:

#### Android
Obtenha a impressão digital **SHA-1** de debug (e também a SHA-1 da chave de upload/Play App Signing para release):
```bash
keytool -list -v \
  -keystore ~/.android/debug.keystore \
  -alias androiddebugkey \
  -storepass android \
  -keypass android
```
Cadastre no Google Cloud Console:
- **Nome do pacote:** `app.gabaritoia.gabarito_ia`
- **SHA-1:** copiado da saída acima.

#### iOS
- **ID do pacote (Bundle ID):** mesmo valor de `PRODUCT_BUNDLE_IDENTIFIER` no Xcode.
- Baixe o `GoogleService-Info.plist` (ou copie o `REVERSED_CLIENT_ID`).
- Em `ios/Runner/Info.plist`, descomente o bloco `CFBundleURLTypes` (já preparado) e substitua `com.googleusercontent.apps.SEU_CLIENT_ID` pelo seu `REVERSED_CLIENT_ID`.

#### Web (opcional)
Em `web/index.html`, adicione dentro de `<head>`:
```html
<meta name="google-signin-client_id" content="SEU_CLIENT_ID.apps.googleusercontent.com">
```

---

## 2. Câmera ao Vivo, Importação de Foto e OpenCV Nativo

### Permissões já configuradas
- **Android** (`android/app/src/main/AndroidManifest.xml`): `CAMERA`, `INTERNET`, `uses-feature camera` e `autofocus` (`required="false"`), e `android:label="Gabarito IA"`.
- **iOS** (`ios/Runner/Info.plist`): `CFBundleDisplayName = Gabarito IA`, `NSCameraUsageDescription` e `NSPhotoLibraryUsageDescription`.

### Fluxo implementado no `ScannerScreen`
- **Câmera ao vivo (`camera`):** inicializa a câmera traseira em `ResolutionPreset.high`, captura via `takePicture()` e envia os bytes diretamente para `VisionOmrEngine.processImageBytes(...)`.
- **Importar foto (`image_picker`):** disponível na barra superior e como fallback quando o dispositivo/navegador não tem câmera (ideal para corrigir provas digitalizadas em scanner de mesa).
- **Teste OMR:** mantém os 6 cenários sintéticos pixel a pixel (inclusive *Sombra diagonal* e *Folha girada 180°*) para validação sem papel impresso.

### Opcional: ativar acelerador C++ `opencv_dart`
Em uma máquina com **Android NDK** / **Xcode** instalados:
1. Adicione `opencv_dart` em `pubspec.yaml`.
2. Implemente `processImageBytes` em `lib/features/scanner/engine/opencv_omr_engine.dart` usando `cv.aruco.ArucoDetector(DICT_4X4_50)` + `cv.warpPerspective` + `cv.GaussianBlur`, lembrando de chamar `.dispose()` em todos os `cv.Mat`.
3. Troque `omrEngineProvider` em `lib/core/state/app_store.dart` de `VisionOmrEngine` para `OpenCvOmrEngine`.

---

## 3. Persistência Relacional SQLite (`gabarito_ia.db`)

- Implementação: `lib/core/db/sqlite_storage_repository.dart` (`sqlite3` + `sqlite3_flutter_libs`).
- DDL oficial: `lib/core/db/schema_sql.dart` (7 tabelas: `templates`, `classes`, `students`, `exams`, `answer_keys`, `submissions`, `sheet_exports` + `app_settings`).
- Fallback automático na Web: `WebStorageRepository` (`SharedPreferences`) via import condicional em `lib/core/db/local_storage_repository.dart`.
- **Integridade garantida no motor SQLite:**
  - `PRAGMA foreign_keys = ON;`
  - `ON DELETE CASCADE` de `exams` para `answer_keys`, `submissions` e `sheet_exports`;
  - `UNIQUE INDEX idx_submissions_exam_student` impedindo duplicidade silenciosa do mesmo aluno na mesma prova;
  - Versionamento em `PRAGMA user_version = 1` (para futuras migrações incrementais `1 → 2`, basta adicionar o bloco `if (currentVersion < 2)` em `_configureAndMigrate`).
