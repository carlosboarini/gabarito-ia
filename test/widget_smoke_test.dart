import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gabarito_ia/app/app.dart';
import 'package:gabarito_ia/core/db/web_storage_repository.dart';
import 'package:gabarito_ia/core/state/app_store.dart';
import 'package:gabarito_ia/core/storage/scan_image_store_web.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('navega pelas 4 abas e abre o editor FolhaViva sem erros', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStorageRepositoryProvider.overrideWithValue(
            WebStorageRepository(),
          ),
          scanImageStoreProvider.overrideWithValue(
            MemoryScanImageStore(),
          ),
        ],
        child: const GabaritoIaApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Provas e correções'), findsOneWidget);
    expect(find.text('Avaliação bimestral de frações'), findsOneWidget);

    await tester.tap(find.text('Modelos'));
    await tester.pumpAndSettle();
    expect(find.text('Monte o gabarito do seu jeito'), findsOneWidget);

    await tester.tap(find.text('Personalizar').first);
    await tester.pumpAndSettle();
    expect(find.text('Editor de folha'), findsOneWidget);
    expect(find.text('Visualizar PDF'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Turmas'));
    await tester.pumpAndSettle();
    expect(find.text('Suas turmas e listas'), findsOneWidget);

    await tester.tap(find.text('Ajustes'));
    await tester.pumpAndSettle();
    expect(find.text('Cabeçalho padrão das folhas'), findsOneWidget);
  });
}
