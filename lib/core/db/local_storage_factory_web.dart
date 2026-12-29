import 'local_storage_repository.dart';
import 'web_storage_repository.dart';

LocalStorageRepository createPlatformStorageRepository() =>
    WebStorageRepository();
