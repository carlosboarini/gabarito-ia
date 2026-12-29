import 'local_storage_repository.dart';
import 'sqlite_storage_repository.dart';

LocalStorageRepository createPlatformStorageRepository() =>
    SqliteStorageRepository();
