import '../models/template_spec.dart';
import '../state/app_store.dart';
import 'local_storage_factory_web.dart'
    if (dart.library.io) 'local_storage_factory_io.dart';

/// Contrato de persistência local do Gabarito IA.
///
/// - Android / iOS / Desktop / VM tests: `SqliteStorageRepository` (`sqlite3`)
/// - Web: `WebStorageRepository` (`SharedPreferences`)
abstract class LocalStorageRepository {
  String get engineLabel;

  Future<AppState?> loadState(List<TemplateSpec> fallbackPresets);

  Future<void> saveFullState(AppState state);

  Future<void> deleteExam(String examId);

  Future<void> close();
}

LocalStorageRepository createDefaultLocalStorageRepository() =>
    createPlatformStorageRepository();
