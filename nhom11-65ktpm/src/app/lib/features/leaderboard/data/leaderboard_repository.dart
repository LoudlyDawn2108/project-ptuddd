import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/contracts/auth_repository.dart';
import '../../../core/contracts/models/user_profile.dart';
import '../../../core/network/api_client.dart';

enum LeaderboardPeriod {
  week('week', 'Tuần này'),
  all('all', 'Tất cả');

  final String wire;
  final String label;
  const LeaderboardPeriod(this.wire, this.label);
}

class LeaderboardEntry {
  final String userId;
  final String displayName;
  final String? avatarUrl;
  final String level;
  final int xp;
  final int rank;

  const LeaderboardEntry({
    required this.userId,
    required this.displayName,
    this.avatarUrl,
    required this.level,
    required this.xp,
    required this.rank,
  });

  factory LeaderboardEntry.fromJson(Map<String, dynamic> json) {
    return LeaderboardEntry(
      userId: json['user_id'] as String,
      displayName: (json['display_name'] as String?)?.trim().isNotEmpty == true
          ? json['display_name'] as String
          : 'Học viên',
      avatarUrl: json['avatar_url'] as String?,
      level: json['level'] as String? ?? 'beginner',
      xp: (json['xp'] as num?)?.toInt() ?? 0,
      rank: (json['rank'] as num?)?.toInt() ?? 1,
    );
  }
}

class LeaderboardData {
  final LeaderboardPeriod period;
  final List<LeaderboardEntry> top;
  final int? myRank;
  final int? myXp;
  final bool isOfflineFallback;

  const LeaderboardData({
    required this.period,
    required this.top,
    this.myRank,
    this.myXp,
    this.isOfflineFallback = false,
  });

  factory LeaderboardData.fromJson(Map<String, dynamic> json) {
    final periodWire = json['period'] as String? ?? 'week';
    final period = periodWire == 'all' ? LeaderboardPeriod.all : LeaderboardPeriod.week;
    final rawTop = json['top'] as List? ?? const [];
    return LeaderboardData(
      period: period,
      top: [
        for (final item in rawTop)
          LeaderboardEntry.fromJson(item as Map<String, dynamic>),
      ],
      myRank: (json['my_rank'] as num?)?.toInt(),
      myXp: (json['my_xp'] as num?)?.toInt(),
    );
  }
}

class LeaderboardRepository {
  final ApiClient _api;

  LeaderboardRepository(this._api);

  Future<LeaderboardData> fetchLeaderboard({
    LeaderboardPeriod period = LeaderboardPeriod.week,
    int limit = 20,
    UserProfile? currentUser,
  }) async {
    if (AppConfig.fakeData) {
      return _fakeLeaderboard(period: period, currentUser: currentUser);
    }

    final endpoint = '/leaderboard?period=${period.wire}&limit=$limit';
    try {
      final json = await _api.get(endpoint, requireAuth: true);
      return LeaderboardData.fromJson(json as Map<String, dynamic>);
    } on UnauthorizedException {
      // Nếu token đã hết hạn và không refresh được, vẫn hiển thị bảng xếp hạng công khai.
      try {
        final json = await _api.get(endpoint, requireAuth: false);
        return LeaderboardData.fromJson(json as Map<String, dynamic>);
      } on NetworkException {
        return LeaderboardData(
          period: period,
          top: const [],
          isOfflineFallback: true,
        );
      }
    } on NetworkException {
      return LeaderboardData(
        period: period,
        top: const [],
        isOfflineFallback: true,
      );
    }
  }

  LeaderboardData _fakeLeaderboard({
    required LeaderboardPeriod period,
    UserProfile? currentUser,
  }) {
    final multiplier = period == LeaderboardPeriod.all ? 4 : 1;
    final entries = <LeaderboardEntry>[
      LeaderboardEntry(
        userId: 'demo-lb-1',
        displayName: 'Minh Anh',
        avatarUrl: 'preset:dragon',
        level: 'HSK2',
        xp: 540 * multiplier,
        rank: 1,
      ),
      LeaderboardEntry(
        userId: 'demo-lb-2',
        displayName: 'Hoàng Nam',
        avatarUrl: 'preset:panda',
        level: 'HSK2',
        xp: 465 * multiplier,
        rank: 2,
      ),
      LeaderboardEntry(
        userId: 'demo-lb-3',
        displayName: 'Thảo Vy',
        avatarUrl: 'preset:lotus',
        level: 'HSK1',
        xp: 390 * multiplier,
        rank: 3,
      ),
      LeaderboardEntry(
        userId: 'demo-lb-4',
        displayName: 'Quốc Bảo',
        avatarUrl: 'preset:tea',
        level: 'HSK1',
        xp: 310 * multiplier,
        rank: 4,
      ),
      LeaderboardEntry(
        userId: 'demo-lb-5',
        displayName: 'Khánh Linh',
        avatarUrl: 'preset:sky',
        level: 'HSK1',
        xp: 225 * multiplier,
        rank: 5,
      ),
      LeaderboardEntry(
        userId: 'demo-lb-6',
        displayName: 'Tuấn Kiệt',
        avatarUrl: 'preset:star',
        level: 'beginner',
        xp: 140 * multiplier,
        rank: 6,
      ),
    ];

    if (currentUser == null) {
      return LeaderboardData(period: period, top: entries);
    }

    final myXp = currentUser.xpTotal > 0 ? currentUser.xpTotal : 185 * multiplier;
    final combined = [
      ...entries,
      LeaderboardEntry(
        userId: currentUser.id,
        displayName: currentUser.shownName,
        avatarUrl: currentUser.avatarUrl,
        level: currentUser.level,
        xp: myXp,
        rank: 1,
      ),
    ]..sort((a, b) => b.xp.compareTo(a.xp));

    final ranked = <LeaderboardEntry>[
      for (var i = 0; i < combined.length; i++)
        LeaderboardEntry(
          userId: combined[i].userId,
          displayName: combined[i].displayName,
          avatarUrl: combined[i].avatarUrl,
          level: combined[i].level,
          xp: combined[i].xp,
          rank: i + 1,
        ),
    ];
    final mine = ranked.firstWhere((e) => e.userId == currentUser.id);
    return LeaderboardData(
      period: period,
      top: ranked,
      myRank: mine.rank,
      myXp: mine.xp,
    );
  }
}

final leaderboardRepositoryProvider = Provider<LeaderboardRepository>(
  (ref) => LeaderboardRepository(ref.watch(apiClientProvider)),
);

final leaderboardPeriodProvider =
    NotifierProvider<LeaderboardPeriodNotifier, LeaderboardPeriod>(
  LeaderboardPeriodNotifier.new,
);

class LeaderboardPeriodNotifier extends Notifier<LeaderboardPeriod> {
  @override
  LeaderboardPeriod build() => LeaderboardPeriod.week;

  void select(LeaderboardPeriod period) => state = period;
}

final leaderboardProvider = FutureProvider<LeaderboardData>((ref) async {
  final period = ref.watch(leaderboardPeriodProvider);
  final user = await ref
      .watch(currentUserProvider.future)
      .then<UserProfile?>((value) => value, onError: (_, _) => null);
  return ref
      .watch(leaderboardRepositoryProvider)
      .fetchLeaderboard(period: period, currentUser: user);
});
