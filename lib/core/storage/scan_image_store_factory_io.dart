import 'scan_image_store.dart';
import 'scan_image_store_io.dart';

ScanImageStore createPlatformScanImageStore() => IoScanImageStore();
