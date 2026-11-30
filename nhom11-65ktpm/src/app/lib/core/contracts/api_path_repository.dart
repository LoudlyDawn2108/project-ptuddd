import '../network/api_client.dart';
import 'models/path.dart';
import 'path_repository.dart';

class ApiPathRepository implements PathRepository {
  final ApiClient _api;

  ApiPathRepository(this._api);

  @override
  Future<PathMap> loadPath() async {
    final response = await _api.get('/path');

    if (response is! Map) {
      throw const FormatException('Dữ liệu lộ trình không hợp lệ.');
    }

    final json = Map<String, dynamic>.from(response);
    final rawStages = json['stages'];

    if (rawStages is! List) {
      throw const FormatException('Không tìm thấy danh sách chặng học.');
    }

    final stages = rawStages.map((rawStage) {
      if (rawStage is! Map) {
        throw const FormatException('Dữ liệu chặng học không hợp lệ.');
      }

      final stage = Map<String, dynamic>.from(rawStage);
      final rawNodes = stage['nodes'];

      if (rawNodes is! List) {
        throw const FormatException('Dữ liệu bài học không hợp lệ.');
      }

      final nodes = rawNodes.map((rawNode) {
        if (rawNode is! Map) {
          throw const FormatException('Dữ liệu nút học không hợp lệ.');
        }

        final node = Map<String, dynamic>.from(rawNode);

        return PathNode(
          id: (node['id'] as num).toInt(),
          title: node['title'] as String,
          order: (node['order_index'] as num).toInt(),
          lessonId: (node['lesson_id'] as num?)?.toInt(),
          status: _parseStatus(node['status'] as String),
          bestScore: (node['best_score'] as num?)?.toDouble(),
          stars: (node['stars'] as num).toInt(),
          xpReward: (node['xp_reward'] as num).toInt(),
        );
      }).toList();

      return PathStage(
        id: (stage['id'] as num).toInt(),
        title: stage['title'] as String,
        order: (stage['order_index'] as num).toInt(),
        level: stage['level'] as String?,
        nodes: nodes,
      );
    }).toList();

    return PathMap(
      stages: stages,
      nextNodeId: (json['next_node_id'] as num?)?.toInt(),
      totalNodes: (json['total_nodes'] as num).toInt(),
      completedNodes: (json['completed_nodes'] as num).toInt(),
    );
  }

  NodeStatus _parseStatus(String value) {
    switch (value) {
      case 'locked':
        return NodeStatus.locked;
      case 'available':
        return NodeStatus.available;
      case 'completed':
        return NodeStatus.completed;
      default:
        throw FormatException('Trạng thái nút học không hợp lệ: $value');
    }
  }
}
