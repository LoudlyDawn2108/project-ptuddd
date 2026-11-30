import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../../core/contracts/models/path.dart';
import '../../../core/contracts/path_repository.dart';
import '../../../core/network/api_client.dart';

/// Bản thật của [PathRepository], gọi API `/api/path` qua [ApiClient].
///
/// Tự động fallback sang [fallback] (thường là `FakePathRepository`) khi người
/// dùng chưa đăng nhập hoặc gặp lỗi mạng / API để app vẫn hiển thị lộ trình.
class ApiPathRepository implements PathRepository {
  final ApiClient _api;
  final PathRepository? _fallback;

  ApiPathRepository(this._api, [this._fallback]);

  @override
  Future<PathMap> loadPath() async {
    if (!await _hasToken()) {
      return _fallbackOrThrow(UnauthorizedException('Chưa đăng nhập.'));
    }

    try {
      final response = await _api.get('/path');
      return parsePathMap(response);
    } on NetworkException catch (error) {
      return _fallbackOrThrow(error);
    } on ApiException catch (error) {
      return _fallbackOrThrow(error);
    } on http.ClientException catch (error) {
      return _fallbackOrThrow(error);
    } on FormatException catch (error) {
      return _fallbackOrThrow(error);
    }
  }

  /// Báo hoàn thành node không phải bài học (ví dụ `stage_test`) lên server.
  Future<PathMap> completeNode(int nodeId, {double score = 100}) async {
    if (!await _hasToken()) {
      return _fallbackOrThrow(UnauthorizedException('Chưa đăng nhập.'));
    }

    try {
      final response = await _api.post(
        '/path/nodes/$nodeId/complete',
        body: {'score': score},
      );
      return parsePathMap(response);
    } on NetworkException catch (error) {
      return _fallbackOrThrow(error);
    } on ApiException catch (error) {
      return _fallbackOrThrow(error);
    } on http.ClientException catch (error) {
      return _fallbackOrThrow(error);
    } on FormatException catch (error) {
      return _fallbackOrThrow(error);
    }
  }

  Future<bool> _hasToken() async {
    final token = await _api.storage.getToken();
    return token != null && token.isNotEmpty;
  }

  Future<PathMap> _fallbackOrThrow(Object error) async {
    final fallback = _fallback;
    if (fallback != null) {
      debugPrint('PathRepository: dùng lộ trình cục bộ ($error).');
      return fallback.loadPath();
    }
    throw error;
  }

  /// Parse JSON `PathOut` từ `/api/path` thành [PathMap].
  static PathMap parsePathMap(dynamic raw) {
    if (raw is! Map<String, dynamic>) {
      throw const FormatException('Dữ liệu lộ trình từ API không hợp lệ.');
    }
    final rawStages = raw['stages'];
    if (rawStages is! List) {
      throw const FormatException('Thiếu danh sách chặng trong lộ trình.');
    }

    final stages = [
      for (final item in rawStages) _parseStage(item),
    ]..sort((a, b) => a.order.compareTo(b.order));

    final nextNodeId = _optionalInt(raw['next_node_id'], 'next_node_id');
    final totalNodes =
        _optionalInt(raw['total_nodes'], 'total_nodes') ??
        stages.fold<int>(0, (sum, stage) => sum + stage.nodes.length);
    final completedNodes =
        _optionalInt(raw['completed_nodes'], 'completed_nodes') ??
        stages.fold<int>(
          0,
          (sum, stage) =>
              sum +
              stage.nodes.where((n) => n.status == NodeStatus.completed).length,
        );

    return PathMap(
      stages: stages,
      nextNodeId: nextNodeId,
      totalNodes: totalNodes,
      completedNodes: completedNodes,
    );
  }

  static PathStage _parseStage(dynamic raw) {
    if (raw is! Map<String, dynamic>) {
      throw const FormatException('Dữ liệu chặng từ API không hợp lệ.');
    }
    final id = _requiredInt(raw['id'], 'stage.id');
    final title = _requiredString(raw['title'], 'stage.title');
    final order = _requiredInt(raw['order_index'], 'stage.order_index');
    final level = _optionalString(raw['level'], 'stage.level');
    final rawNodes = raw['nodes'];
    if (rawNodes is! List) {
      throw const FormatException('Thiếu danh sách node trong chặng.');
    }

    final nodes = [
      for (final item in rawNodes) _parseNode(item),
    ]..sort((a, b) => a.order.compareTo(b.order));

    return PathStage(
      id: id,
      title: title,
      order: order,
      level: level,
      nodes: nodes,
    );
  }

  static PathNode _parseNode(dynamic raw) {
    if (raw is! Map<String, dynamic>) {
      throw const FormatException('Dữ liệu node từ API không hợp lệ.');
    }
    final id = _requiredInt(raw['id'], 'node.id');
    final title = _requiredString(raw['title'], 'node.title');
    final order = _requiredInt(raw['order_index'], 'node.order_index');
    // Kiểm tra node_type đúng kiểu chuỗi theo PathNodeOut.
    _optionalString(raw['node_type'], 'node.node_type');
    final lessonId = _optionalInt(raw['lesson_id'], 'node.lesson_id');
    final lessonCode = _optionalString(raw['lesson_code'], 'node.lesson_code');
    final status = _parseStatus(_requiredString(raw['status'], 'node.status'));
    final bestScore = _optionalDouble(raw['best_score'], 'node.best_score');
    final stars =
        _optionalInt(raw['stars'], 'node.stars') ?? starsForScore(bestScore);
    final xpReward = _optionalInt(raw['xp_reward'], 'node.xp_reward') ?? 20;

    return PathNode(
      id: id,
      title: title,
      order: order,
      lessonId: lessonId,
      lessonCode: lessonCode,
      status: status,
      bestScore: bestScore,
      stars: stars,
      xpReward: xpReward,
    );
  }

  static NodeStatus _parseStatus(String raw) {
    switch (raw) {
      case 'completed':
        return NodeStatus.completed;
      case 'available':
        return NodeStatus.available;
      case 'locked':
        return NodeStatus.locked;
      default:
        throw FormatException('Trạng thái node không hợp lệ: $raw');
    }
  }

  static int _requiredInt(dynamic value, String field) {
    if (value is int) return value;
    throw FormatException('Trường $field phải là số nguyên.');
  }

  static int? _optionalInt(dynamic value, String field) {
    if (value == null) return null;
    if (value is int) return value;
    throw FormatException('Trường $field phải là số nguyên hoặc null.');
  }

  static double? _optionalDouble(dynamic value, String field) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    throw FormatException('Trường $field phải là số hoặc null.');
  }

  static String _requiredString(dynamic value, String field) {
    if (value is String) return value;
    throw FormatException('Trường $field phải là chuỗi.');
  }

  static String? _optionalString(dynamic value, String field) {
    if (value == null) return null;
    if (value is String) return value;
    throw FormatException('Trường $field phải là chuỗi hoặc null.');
  }
}
