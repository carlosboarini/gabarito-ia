import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/state/app_store.dart';
import 'router.dart';
import 'theme/app_colors.dart';
import 'theme/app_theme.dart';

class GabaritoIaApp extends ConsumerStatefulWidget {
  const GabaritoIaApp({super.key});

  @override
  ConsumerState<GabaritoIaApp> createState() => _GabaritoIaAppState();
}

class _GabaritoIaAppState extends ConsumerState<GabaritoIaApp> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(appStoreProvider.notifier).initialize());
  }

  @override
  Widget build(BuildContext context) {
    final initialized = ref.watch(
      appStoreProvider.select((s) => s.initialized),
    );

    if (!initialized) {
      return MaterialApp(
        title: 'Gabarito IA',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: const Scaffold(
          backgroundColor: AppColors.papel,
          body: Center(
            child: CircularProgressIndicator(color: AppColors.azulBic),
          ),
        ),
      );
    }

    return MaterialApp.router(
      title: 'Gabarito IA',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: appRouter,
    );
  }
}
