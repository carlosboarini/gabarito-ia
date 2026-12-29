import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/classroom_models.dart';
import '../models/template_spec.dart';
import '../state/app_store.dart';
import 'local_storage_repository.dart';

/// Fallback de persistência para Web e testes de widget em memória.
class WebStorageRepository implements LocalStorageRepository {
  WebStorageRepository({this.storageKey = 'gabarito_ia_state_v1'});

  final String storageKey;

  @override
  String get engineLabel => 'Armazenamento Web (SharedPreferences)';

  @override
  Future<AppState?> loadState(List<TemplateSpec> fallbackPresets) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(storageKey);
      if (saved == null || saved.isEmpty) return null;
      final json = jsonDecode(saved) as Map<String, dynamic>;
      final loadedTemplates = (json['templates'] as List<dynamic>)
          .map((e) => TemplateSpec.fromJson(e as Map<String, dynamic>))
          .toList();
      return AppState(
        initialized: true,
        templates: loadedTemplates.isNotEmpty ? loadedTemplates : fallbackPresets,
        classes: (json['classes'] as List<dynamic>)
            .map((e) => SchoolClass.fromJson(e as Map<String, dynamic>))
            .toList(),
        exams: (json['exams'] as List<dynamic>)
            .map((e) => Exam.fromJson(e as Map<String, dynamic>))
            .toList(),
        answerKeys: (json['answerKeys'] as List<dynamic>)
            .map((e) => AnswerKeyItem.fromJson(e as Map<String, dynamic>))
            .toList(),
        submissions: (json['submissions'] as List<dynamic>)
            .map((e) => Submission.fromJson(e as Map<String, dynamic>))
            .toList(),
        sheetExports: (json['sheetExports'] as Map<String, dynamic>).map(
          (k, v) => MapEntry(
            k,
            SheetExportState.fromJson(v as Map<String, dynamic>),
          ),
        ),
        profile: TeacherProfile.fromJson(
          json['profile'] as Map<String, dynamic>,
        ),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveFullState(AppState state) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, jsonEncode(state.toJson()));
    } catch (_) {
      // Silencioso em ambientes sem storage persistente.
    }
  }

  @override
  Future<void> deleteExam(String examId) async {
    // Na web, o AppStore já persiste o estado completo atualizado logo após.
  }

  @override
  Future<void> close() async {}
}
