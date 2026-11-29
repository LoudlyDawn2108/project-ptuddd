import 'dart:convert';

import 'package:flutter/services.dart';

import '../../../core/contracts/hanzi_repository.dart';
import '../../../core/contracts/models/hanzi.dart';

/// [HanziRepository] reading Make Me a Hanzi stroke data from bundled assets.
class AssetHanziRepository implements HanziRepository {
  static const String defaultAssetPath = 'assets/data/hanzi_strokes.json';

  final AssetBundle _bundle;
  final String assetPath;

  _HanziAssetData? _cache;
  Future<_HanziAssetData>? _loading;

  AssetHanziRepository({
    AssetBundle? bundle,
    this.assetPath = defaultAssetPath,
  }) : _bundle = bundle ?? rootBundle;

  Future<_HanziAssetData> _ensureLoaded() {
    if (_cache != null) return Future.value(_cache!);
    return _loading ??= _load().whenComplete(() => _loading = null);
  }

  Future<_HanziAssetData> _load() async {
    final raw = await _bundle.loadString(assetPath);
    final decoded = jsonDecode(raw);

    final byChar = <String, HanziStrokes>{};
    String? license;
    String? attribution;

    if (decoded is Map<String, dynamic>) {
      license = decoded['license'] as String?;
      attribution = decoded['attribution'] as String?;
      final entries = decoded['characters'];
      if (entries is Map<String, dynamic>) {
        for (final entry in entries.entries) {
          final value = entry.value;
          if (value is Map<String, dynamic>) {
            final model = HanziStrokes.fromJson(value);
            byChar[model.hanzi] = model;
          }
        }
      } else {
        for (final entry in decoded.entries) {
          final value = entry.value;
          if (value is Map<String, dynamic> && value.containsKey('strokes')) {
            final model = HanziStrokes.fromJson(value);
            byChar[model.hanzi] = model;
          }
        }
      }
    } else if (decoded is List) {
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          final model = HanziStrokes.fromJson(item);
          byChar[model.hanzi] = model;
        }
      }
    }

    final data = _HanziAssetData(
      byChar: Map.unmodifiable(byChar),
      available: List.unmodifiable(byChar.keys),
      license: license,
      attribution: attribution,
    );
    _cache = data;
    return data;
  }

  Future<String?> get license async => (await _ensureLoaded()).license;

  Future<String?> get attribution async => (await _ensureLoaded()).attribution;

  @override
  Future<List<String>> available() async => (await _ensureLoaded()).available;

  @override
  Future<HanziStrokes?> strokes(String hanzi) async =>
      (await _ensureLoaded()).byChar[hanzi];
}

class _HanziAssetData {
  final Map<String, HanziStrokes> byChar;
  final List<String> available;
  final String? license;
  final String? attribution;

  const _HanziAssetData({
    required this.byChar,
    required this.available,
    this.license,
    this.attribution,
  });
}
