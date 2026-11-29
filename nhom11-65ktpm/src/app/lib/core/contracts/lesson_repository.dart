import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../network/api_client.dart';
import 'fake_implementation.dart';
import 'models/lesson.dart';

/// Nguồn bài học + từ vựng. Chủ sở hữu: **Hoa** (#18 API, #19 màn hình, #23 cache offline).
///
/// Bản giả đọc các bài mẫu trong `assets/dev/lessons/` (bản sao của `data/lessons/`).
/// Bản thật lấy snapshot đầy đủ qua `GET /api/lessons`; từng bài vẫn mang contentVersion.
abstract class LessonRepository {
  /// Mọi bài, sắp theo cấp độ rồi thứ tự.
  Future<List<Lesson>> lessons();

  Future<Lesson?> lessonById(int id);

  Future<Lesson?> lessonByCode(String code) async {
    for (final l in await lessons()) {
      if (l.code == code) return l;
    }
    return null;
  }
}

final lessonRepositoryProvider = Provider<LessonRepository>((ref) {
  if (AppConfig.fakeData) return AssetLessonRepository();
  return ApiLessonRepository(
    ref.watch(apiClientProvider),
    fallback: AssetLessonRepository(),
  );
});

class AssetLessonRepository extends LessonRepository with FakeImplementation {
  static const _dir = 'assets/dev/lessons/';
  final AssetBundle _bundle;
  List<Lesson>? _cache;

  AssetLessonRepository({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  @override
  Future<List<Lesson>> lessons() async {
    if (_cache != null) return _cache!;
    final manifest = await AssetManifest.loadFromAssetBundle(_bundle);
    final files = manifest
        .listAssets()
        .where((p) => p.startsWith(_dir) && p.endsWith('.json'))
        .toList();
    final raws = <Map<String, dynamic>>[
      for (final f in files)
        jsonDecode(await _bundle.loadString(f)) as Map<String, dynamic>,
    ];
    raws.sort((a, b) {
      final lv = (a['level'] as String? ?? '').compareTo(
        b['level'] as String? ?? '',
      );
      return lv != 0
          ? lv
          : (a['order'] as int? ?? 0).compareTo(b['order'] as int? ?? 0);
    });
    // Id = thứ tự nạp, trùng với id mà seed_dev.py tạo trên CSDL mới.
    return _cache = [
      for (var i = 0; i < raws.length; i++) Lesson.fromJson(raws[i], id: i + 1),
    ];
  }

  @override
  Future<Lesson?> lessonById(int id) async {
    for (final l in await lessons()) {
      if (l.id == id) return l;
    }
    return null;
  }
}

class ApiLessonRepository extends LessonRepository {
  static const _levelOrder = ['PINYIN', 'HSK1', 'HSK2'];
  static const _snapshotTtl = Duration(minutes: 5);
  static const _fallbackSnapshotTtl = Duration(seconds: 30);

  final ApiClient _api;
  final LessonRepository? fallback;
  final DateTime Function() _clock;
  final Map<String, Lesson> _cache = {};
  bool _hasCompleteSnapshot = false;
  bool _usingFallbackSnapshot = false;
  DateTime? _snapshotLoadedAt;
  Future<List<Lesson>>? _snapshotRequest;

  ApiLessonRepository(this._api, {this.fallback, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  bool get _hasFreshSnapshot {
    final loadedAt = _snapshotLoadedAt;
    return loadedAt != null &&
        _clock().difference(loadedAt) <
            (_usingFallbackSnapshot ? _fallbackSnapshotTtl : _snapshotTtl);
  }

  void invalidateCache() {
    _snapshotLoadedAt = null;
  }

  static int _levelRank(String level) {
    final index = _levelOrder.indexOf(level);
    return index < 0 ? _levelOrder.length : index;
  }

  List<Lesson> _sortedCache() {
    final lessons = _cache.values.toList()
      ..sort((a, b) {
        final rankCmp = _levelRank(a.level).compareTo(_levelRank(b.level));
        if (rankCmp != 0) return rankCmp;
        final orderCmp = a.order.compareTo(b.order);
        return orderCmp != 0 ? orderCmp : a.code.compareTo(b.code);
      });
    return lessons;
  }

  Lesson _parseLesson(dynamic raw) {
    try {
      if (raw is! Map<String, dynamic>) {
        throw const FormatException('Bản ghi bài học từ API không hợp lệ.');
      }
      final serverId = raw['serverId'];
      if (serverId is! int) {
        throw const FormatException('Bài học từ API thiếu serverId hợp lệ.');
      }
      return Lesson.fromJson(raw, id: serverId);
    } on FormatException {
      rethrow;
    } catch (error) {
      throw FormatException('Bản ghi bài học từ API sai kiểu dữ liệu: $error');
    }
  }

  @override
  Future<List<Lesson>> lessons() {
    if (_hasFreshSnapshot) {
      if (_usingFallbackSnapshot) return fallback!.lessons();
      return Future.value(_sortedCache());
    }

    final pending = _snapshotRequest;
    if (pending != null) return pending;

    final request = _fetchSnapshot();
    _snapshotRequest = request;
    return request.whenComplete(() {
      if (identical(_snapshotRequest, request)) _snapshotRequest = null;
    });
  }

  Future<List<Lesson>> _fetchSnapshot() async {
    try {
      final response = await _api.get('/lessons');
      if (response is! List) {
        throw const FormatException('API bài học phải trả về một danh sách.');
      }

      final snapshot = <String, Lesson>{};
      for (final item in response) {
        final lesson = _parseLesson(item);
        snapshot[lesson.code] = lesson;
      }

      if (snapshot.isEmpty && _hasCompleteSnapshot && _cache.isNotEmpty) {
        debugPrint(
          'LessonRepository: API trả danh sách rỗng, giữ snapshot bài học đã cache.',
        );
        _snapshotLoadedAt = _clock();
        return _sortedCache();
      }

      if (snapshot.isEmpty && !_hasCompleteSnapshot && fallback != null) {
        debugPrint(
          'LessonRepository: API chưa có dữ liệu bài học, dùng dữ liệu cục bộ.',
        );
        final fallbackLessons = await fallback!.lessons();
        _usingFallbackSnapshot = true;
        _snapshotLoadedAt = _clock();
        return fallbackLessons;
      }

      _cache
        ..clear()
        ..addAll(snapshot);
      _hasCompleteSnapshot = true;
      _usingFallbackSnapshot = false;
      _snapshotLoadedAt = _clock();
      return _sortedCache();
    } on NetworkException catch (error) {
      return await _offlineLessonsOrRethrow(error);
    } on ApiException catch (error) {
      return await _offlineLessonsOrRethrow(error);
    } on http.ClientException catch (error) {
      return await _offlineLessonsOrRethrow(error);
    } on FormatException catch (error) {
      return await _offlineLessonsOrRethrow(error);
    }
  }

  Future<List<Lesson>> _offlineLessonsOrRethrow(Object error) async {
    if (_hasCompleteSnapshot) {
      _snapshotLoadedAt = _clock();
      return _sortedCache();
    }
    if (fallback != null) {
      debugPrint(
        'LessonRepository: không gọi được API ($error), dùng dữ liệu cục bộ.',
      );
      final fallbackLessons = await fallback!.lessons();
      _usingFallbackSnapshot = true;
      _snapshotLoadedAt = _clock();
      return fallbackLessons;
    }
    throw error;
  }

  @override
  Future<Lesson?> lessonById(int id) async {
    if (fallback != null || _hasCompleteSnapshot) {
      for (final lesson in await lessons()) {
        if (lesson.id == id) return lesson;
      }
      return null;
    }

    for (final lesson in _cache.values) {
      if (lesson.id == id) return lesson;
    }

    try {
      final response = await _api.get('/lessons/$id');
      final lesson = _parseLesson(response);
      _cache[lesson.code] = lesson;
      return lesson;
    } on ApiException catch (error) {
      if (error.statusCode == 404) return null;
      rethrow;
    }
  }
}
