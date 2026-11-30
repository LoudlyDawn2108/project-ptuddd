import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../../core/config/app_config.dart';
import '../../../core/contracts/models/quiz.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/secure_storage_service.dart';
import '../domain/placement_evaluator.dart';

/// Phản hồi từ `POST /api/placement-test`.
class PlacementSubmitResponse {
  final String assignedLevel;
  final double score;
  final int unlockedCount;
  final bool placementDone;
  final String? startingNodeTitle;
  final String? startingStageTitle;

  const PlacementSubmitResponse({
    required this.assignedLevel,
    required this.score,
    required this.unlockedCount,
    required this.placementDone,
    this.startingNodeTitle,
    this.startingStageTitle,
  });

  factory PlacementSubmitResponse.fromJson(Map<String, dynamic> json) {
    final startingNode = json['starting_node'] as Map<String, dynamic>?;
    return PlacementSubmitResponse(
      assignedLevel: json['assigned_level'] as String,
      score: (json['score'] as num).toDouble(),
      unlockedCount: json['unlocked_count'] as int? ?? 0,
      placementDone: json['placement_done'] as bool? ?? true,
      startingNodeTitle: startingNode?['title'] as String?,
      startingStageTitle: startingNode?['stage_title'] as String?,
    );
  }
}

/// Đọc bộ câu hỏi kiểm tra đầu vào từ asset và đồng bộ kết quả lên server.
class PlacementRepository {
  static const String assetPath = 'assets/data/quizzes/placement.json';

  final ApiClient _api;
  final SecureStorageService _storage;
  final AssetBundle _bundle;

  PlacementRepository(
    this._api,
    this._storage, {
    AssetBundle? bundle,
  }) : _bundle = bundle ?? rootBundle;

  Future<List<QuizQuestion>> loadQuestions() async {
    final raw = await _bundle.loadString(assetPath);
    return QuizQuestion.listFromJsonString(raw);
  }

  Future<PlacementSubmitResponse?> submitResult({
    required Map<String, int> answers,
    required PlacementEvaluationResult evaluation,
    required int durationSec,
    required String eventId,
  }) async {
    if (AppConfig.fakeData) return null;
    final token = await _storage.getToken();
    if (token == null || token.isEmpty) return null;

    try {
      final response = await _api.post(
        '/placement-test',
        body: {
          'answers': [
            for (final entry in answers.entries)
              {
                'question_id': entry.key,
                'selected_index': entry.value,
              },
          ],
          'breakdown': evaluation.toBreakdownJson(),
          'score': evaluation.scorePercent,
          'duration_sec': durationSec,
          'event_id': eventId,
        },
      );
      if (response is Map<String, dynamic>) {
        return PlacementSubmitResponse.fromJson(response);
      }
      return null;
    } on ApiException catch (e) {
      debugPrint('PlacementRepository: API lỗi ($e), giữ kết quả cục bộ.');
      return null;
    } on NetworkException catch (e) {
      debugPrint('PlacementRepository: ngoại tuyến ($e), giữ kết quả cục bộ.');
      return null;
    }
  }
}
