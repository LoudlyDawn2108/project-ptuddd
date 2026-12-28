import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/contracts/contracts.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/glass.dart';
import '../../ai_chat/presentation/widgets/grammar_review_card.dart';
import '../../lessons/presentation/lesson_providers.dart';
import '../domain/daily_plan.dart';
import 'daily_plan_providers.dart';

class _Feature {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final String route;

  const _Feature(this.title, this.subtitle, this.icon, this.color, this.route);
}

const _features = [
  _Feature('Danh Sách Bài Học', 'HSK 1 - HSK 2', Icons.menu_book_outlined, AppColors.clay, AppConstants.lessonsRoute),
  _Feature('Bản Đồ Lộ Trình', 'HSK 1 - HSK 2', Icons.map_outlined, AppColors.sky, AppConstants.roadmapRoute),
  _Feature(
    'Chấm Phát Âm AI',
    'Thanh điệu & Pinyin',
    Icons.mic_none_outlined,
    AppColors.fig,
    AppConstants.pronunciationRoute,
  ),
  _Feature('Luyện Viết Hán Tự', 'Thứ tự nét chuẩn', Icons.brush_outlined, AppColors.heather, AppConstants.writingRoute),
  _Feature(
    'Flashcard SM-2',
    'Ôn tập ngắt quãng',
    Icons.style_outlined,
    AppColors.secondaryDark,
    AppConstants.flashcardRoute,
  ),
];

const Map<String, String> _avatarPresetGlyphs = {
  'preset:panda': '熊',
  'preset:dragon': '龙',
  'preset:lotus': '莲',
  'preset:tea': '茶',
  'preset:sky': '云',
  'preset:star': '星',
};

/// Bài đang học, để Trợ lý AI và Luyện phát âm mở đúng nội dung; `null` nếu chưa tải được.
Future<Lesson?> _currentLesson(WidgetRef ref) async {
  try {
    return await ref.read(currentLessonProvider.future).timeout(const Duration(seconds: 3));
  } catch (_) {
    return null;
  }
}

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _scroll = ScrollController();

  /// 0 → 1 khi tiêu đề lớn cuộn khuất: hiện dần thanh kính + tiêu đề nhỏ (kiểu iOS).
  double _collapse = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final v = (_scroll.offset / 56).clamp(0.0, 1.0);
      if ((v - _collapse).abs() > 0.02 || v == 0 || v == 1) setState(() => _collapse = v);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _openNextNode(BuildContext context, DailyPlanNextNode? node) {
    if (node == null) {
      context.push(AppConstants.roadmapRoute);
      return;
    }
    if (node.lessonId != null) {
      context.push('${AppConstants.lessonsRoute}/${node.lessonId}');
      return;
    }
    // Lấy trình độ theo chặng chứa node (giống Bản đồ lộ trình), không cố định HSK1.
    final level = Uri.encodeQueryComponent(node.stageLevel ?? 'HSK1');
    context.push(
      '/stage-quiz/${node.id}?level=$level&title=${Uri.encodeComponent(node.title)}',
    );
  }

  Future<void> _openAiChat() async {
    final lesson = await _currentLesson(ref);
    if (!mounted) return;
    context.push(
      Uri(
        path: AppConstants.aiChatRoute,
        queryParameters: lesson == null ? null : {'lessonId': '${lesson.id}', 'title': lesson.title},
      ).toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = ref.watch(homeClockProvider)();
    final user = ref.watch(currentUserProvider).asData?.value;
    final events = ref.watch(learningEventsProvider).asData?.value ?? const <LearningEvent>[];
    final dueAsync = ref.watch(srsDueCountProvider);
    final fallbackPlan = DailyPlanData.fromLocal(
      user: user,
      events: events,
      now: now,
      dueCardsCount: dueAsync.asData?.value,
    );
    final planAsync = ref.watch(dailyPlanProvider);
    final plan = planAsync.asData?.value ?? fallbackPlan;

    return GlassScaffold(
      appBar: GlassAppBar(
        backgroundOpacity: _collapse,
        title: Opacity(opacity: _collapse, child: const Text('ChaiLish')),
        actions: [
          // Menu dev: đăng nhập demo, dữ liệu giả, trạng thái hợp đồng (không có ở bản release).
          if (kDebugMode)
            GlassIconButton(
              icon: CupertinoIcons.wrench,
              tooltip: 'Menu dev',
              onPressed: () => context.push(AppConstants.devMenuRoute),
            ),
          GlassIconButton(
            icon: CupertinoIcons.bell,
            tooltip: 'Thông báo',
            onPressed: () => context.push(AppConstants.settingsRoute),
          ),
          GlassIconButton(
            icon: user != null ? CupertinoIcons.person_crop_circle_fill : CupertinoIcons.person_crop_circle,
            tooltip: user != null ? 'Hồ sơ' : 'Tài khoản',
            onPressed: () => context.push(user != null ? AppConstants.profileRoute : AppConstants.loginRoute),
          ),
        ],
      ),
      body: Builder(
        builder: (context) {
          final pad = MediaQuery.paddingOf(context);
          return SingleChildScrollView(
            controller: _scroll,
            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
            padding: EdgeInsets.fromLTRB(16, pad.top + 4, 16, pad.bottom + 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
              // Tiêu đề lớn kiểu iOS
              EntranceAnimation(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('ChaiLish', style: theme.textTheme.displaySmall),
                    Text(
                      '学中文 · Học tiếng Trung mỗi ngày',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              EntranceAnimation(
                index: 1,
                child: _StreakHero(
                  greeting: '${timeOfDayGreeting(now)}, ${user?.shownName ?? 'Học viên'}!',
                  avatarUrl: user?.avatarUrl,
                  displayName: user?.shownName ?? 'Học viên',
                  streakDays: plan.streakDays,
                  xpTotal: plan.xpTotal,
                  minutesToday: plan.minutesToday,
                  dailyGoalMinutes: plan.dailyGoalMinutes,
                  goalProgress: plan.goalProgress,
                ),
              ),
              // Chỉ hiện khi đã có kế hoạch thật: lúc đang tải, fallback chưa biết người dùng
              // đã làm bài đầu vào chưa nên banner sẽ nháy lên rồi biến mất.
              if (planAsync.hasValue && !plan.placementDone) ...[
                const SizedBox(height: 14),
                EntranceAnimation(
                  index: 2,
                  child: _PlacementBanner(
                    onTap: () => context.push(AppConstants.placementTestRoute),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              EntranceAnimation(
                index: 3,
                child: Text('Kế Hoạch Học Hôm Nay', style: theme.textTheme.titleLarge),
              ),
              const SizedBox(height: 12),
              EntranceAnimation(
                index: 4,
                child: _DailyPlanSection(
                  plan: plan,
                  onTapNextNode: () => _openNextNode(context, plan.nextNode),
                  onTapDueCards: () => context.push(AppConstants.flashcardRoute),
                  onTapWeakHanzi: (hanzi) => context.push(
                    hanzi == null
                        ? AppConstants.writingRoute
                        : '${AppConstants.writingRoute}?hanzi=${Uri.encodeComponent(hanzi)}',
                  ),
                ),
              ),
              const GrammarReviewCard(padding: EdgeInsets.only(top: 10)),
              const SizedBox(height: 28),
              EntranceAnimation(index: 5, child: Text('Tính Năng Cốt Lõi', style: theme.textTheme.titleLarge)),
              const SizedBox(height: 12),
              EntranceAnimation(index: 6, child: _FeaturedAiCard(onTap: _openAiChat)),
              const SizedBox(height: 12),
              // 2 cột trên điện thoại, nhiều cột hơn trên máy tính bảng / màn ngang.
              GridView(
                gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 250,
                  mainAxisExtent: MediaQuery.textScalerOf(context).scale(48) + 124,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                ),
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  for (var i = 0; i < _features.length; i++)
                    EntranceAnimation(
                      index: 7 + i,
                      child: _FeatureCard(feature: _features[i]),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              EntranceAnimation(
                index: 12,
                child: GlassCard(
                  onTap: () => context.push(AppConstants.statisticsRoute),
                  child: Row(
                    children: [
                      const CookieIcon(icon: Icons.insights_outlined, color: AppColors.cactus, lobes: 6),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Thống Kê Tiến Độ', style: theme.textTheme.titleMedium),
                            Text(
                              'Biểu đồ thời gian học & thanh điệu',
                              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      Icon(CupertinoIcons.chevron_forward, size: 18, color: theme.colorScheme.onSurfaceVariant),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              EntranceAnimation(
                index: 13,
                child: Row(
                  children: [
                    Expanded(
                      child: GlassCard(
                        key: const Key('home-badges-card'),
                        onTap: () => context.push(AppConstants.badgesRoute),
                        child: Row(
                          children: [
                            const CookieIcon(icon: Icons.workspace_premium_outlined, color: AppColors.warningOrange, lobes: 7),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Huy Hiệu', style: theme.textTheme.titleSmall),
                                  Text(
                                    'Thành tựu',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GlassCard(
                        key: const Key('home-leaderboard-card'),
                        onTap: () => context.push(AppConstants.leaderboardRoute),
                        child: Row(
                          children: [
                            const CookieIcon(icon: Icons.leaderboard_outlined, color: AppColors.sky, lobes: 6),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Xếp Hạng', style: theme.textTheme.titleSmall),
                                  Text(
                                    'Top XP tuần',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Thẻ nổi bật kiểu Expressive: nền gradient đỏ son, lời chào theo giờ,
/// chuỗi ngày học + XP + vòng mục tiêu hôm nay.
class _StreakHero extends StatelessWidget {
  final String greeting;
  final String? avatarUrl;
  final String displayName;
  final int streakDays;
  final int xpTotal;
  final int minutesToday;
  final int dailyGoalMinutes;
  final double goalProgress;

  const _StreakHero({
    required this.greeting,
    required this.avatarUrl,
    required this.displayName,
    required this.streakDays,
    required this.xpTotal,
    required this.minutesToday,
    required this.dailyGoalMinutes,
    required this.goalProgress,
  });

  String _avatarGlyph() {
    final preset = _avatarPresetGlyphs[avatarUrl];
    if (preset != null) return preset;
    final trimmed = displayName.trim();
    return trimmed.isNotEmpty ? trimmed.characters.first.toUpperCase() : '学';
  }

  @override
  Widget build(BuildContext context) {
    // Bóng vẽ bằng RRect (Impeller vẽ bóng superellipse bị lỗi khối vuông),
    // phần nền gradient vẫn giữ hình squircle.
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        boxShadow: [
          BoxShadow(
            color: AppColors.clayDeep.withValues(alpha: 0.24),
            blurRadius: 32,
            spreadRadius: -8,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(32)),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: AppColors.clayGradient,
          ),
        ),
        child: ClipRSuperellipse(
          borderRadius: BorderRadius.circular(32),
          child: Stack(
            children: [
              // Chữ Hán trang trí mờ phía sau
              const Positioned(
                right: -12,
                bottom: -34,
                child: Text(
                  '学',
                  style: TextStyle(fontSize: 150, color: Color(0x1FFFFFFF), fontWeight: FontWeight.w900),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                alignment: Alignment.center,
                                decoration: const BoxDecoration(
                                  color: Color(0x33FFFFFF),
                                  shape: BoxShape.circle,
                                ),
                                child: Text(
                                  _avatarGlyph(),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  greeting,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w600,
                                    fontFamily: 'serif',
                                    fontFamilyFallback: ['Noto Serif', 'Georgia'],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Mục tiêu: $dailyGoalMinutes phút học mỗi ngày',
                            style: const TextStyle(color: Colors.white70, fontSize: 13),
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              GlassSurface(
                                borderRadius: BorderRadius.circular(100),
                                tint: const Color(0x33FFFFFF),
                                shadow: false,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    TweenAnimationBuilder<double>(
                                      tween: Tween(begin: 0.3, end: 1),
                                      duration: const Duration(milliseconds: 1100),
                                      curve: Curves.elasticOut,
                                      builder: (context, s, child) => Transform.scale(scale: s, child: child),
                                      child: const Icon(Icons.local_fire_department, color: AppColors.manilla, size: 20),
                                    ),
                                    const SizedBox(width: 5),
                                    TweenAnimationBuilder<int>(
                                      tween: IntTween(begin: 0, end: streakDays),
                                      duration: const Duration(milliseconds: 700),
                                      curve: Curves.easeOutCubic,
                                      builder: (context, v, _) => Text(
                                        '$v ngày liên tiếp',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              GlassSurface(
                                key: const Key('home-xp-pill'),
                                borderRadius: BorderRadius.circular(100),
                                tint: const Color(0x33FFFFFF),
                                shadow: false,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.bolt_rounded, color: AppColors.manilla, size: 18),
                                    const SizedBox(width: 4),
                                    Text(
                                      '$xpTotal XP',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: goalProgress),
                      duration: const Duration(milliseconds: 1200),
                      curve: AppMotion.springSmooth,
                      builder: (context, v, _) => SizedBox.square(
                        dimension: 76,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox.square(
                              dimension: 76,
                              child: CircularProgressIndicator(
                                value: v.clamp(0.0, 1.0),
                                strokeWidth: 9,
                                strokeCap: StrokeCap.round,
                                color: Colors.white,
                                backgroundColor: Colors.white24,
                              ),
                            ),
                            Text(
                              '$minutesToday′',
                              key: const Key('home-minutes-today'),
                              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlacementBanner extends StatelessWidget {
  final VoidCallback onTap;

  const _PlacementBanner({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      key: const Key('home-placement-banner'),
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          const CookieIcon(icon: Icons.quiz_outlined, color: AppColors.sky, size: 46, lobes: 8),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Kiểm Tra Trình Độ Đầu Vào', style: theme.textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(
                  'Đánh giá nhanh 15 câu để gợi ý lộ trình HSK phù hợp',
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          GlassSurface(
            borderRadius: BorderRadius.circular(100),
            tint: theme.colorScheme.primary.withValues(alpha: 0.14),
            shadow: false,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              'Làm ngay',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DailyPlanSection extends StatelessWidget {
  final DailyPlanData plan;
  final VoidCallback onTapNextNode;
  final VoidCallback onTapDueCards;
  final ValueChanged<String?> onTapWeakHanzi;

  const _DailyPlanSection({
    required this.plan,
    required this.onTapNextNode,
    required this.onTapDueCards,
    required this.onTapWeakHanzi,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final nextNode = plan.nextNode;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (plan.pathAvailable) ...[
          GlassCard(
            key: const Key('daily-plan-next-lesson'),
            onTap: onTapNextNode,
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const CookieIcon(icon: Icons.play_arrow_rounded, color: AppColors.clay, size: 46, lobes: 8),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Bài học tiếp theo', style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w700,
                      )),
                      const SizedBox(height: 2),
                      Text(
                        nextNode?.title ?? 'Khám phá bản đồ lộ trình HSK',
                        style: theme.textTheme.titleSmall,
                      ),
                    ],
                  ),
                ),
                Icon(CupertinoIcons.chevron_forward, size: 18, color: theme.colorScheme.onSurfaceVariant),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (plan.dueCardsCount != null) ...[
          GlassCard(
            key: const Key('daily-plan-srs'),
            onTap: onTapDueCards,
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const CookieIcon(icon: Icons.style_outlined, color: AppColors.secondaryDark, size: 46, lobes: 6),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Ôn tập Flashcard hôm nay', style: theme.textTheme.titleSmall),
                      const SizedBox(height: 2),
                      Text(
                        plan.dueCardsCount! > 0
                            ? '${plan.dueCardsCount} thẻ từ vựng cần ôn hôm nay'
                            : 'Đã hoàn thành tất cả thẻ đến hạn hôm nay',
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                Icon(CupertinoIcons.chevron_forward, size: 18, color: theme.colorScheme.onSurfaceVariant),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        GlassCard(
          key: const Key('daily-plan-weak-hanzi'),
          onTap: plan.weakHanzi.isEmpty ? () => onTapWeakHanzi(null) : null,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const CookieIcon(icon: Icons.brush_outlined, color: AppColors.heather, size: 44, lobes: 7),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Chữ Hán cần viết lại', style: theme.textTheme.titleSmall),
                        const SizedBox(height: 2),
                        Text(
                          plan.weakHanzi.isNotEmpty
                              ? 'Chạm vào chữ dưới 70 điểm để luyện viết ngay'
                              : 'Chưa có chữ viết yếu (< 70 điểm). Bấm để luyện viết thêm.',
                          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (plan.weakHanzi.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final hanzi in plan.weakHanzi)
                      Pressable(
                        key: Key('weak-hanzi-$hanzi'),
                        onTap: () => onTapWeakHanzi(hanzi),
                        child: GlassSurface(
                          borderRadius: BorderRadius.circular(14),
                          tint: AppColors.heather.withValues(alpha: 0.16),
                          shadow: false,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          child: Text(
                            hanzi,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: theme.colorScheme.onSurface,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Thẻ rộng cho Trợ lý AI – tính năng đã hoạt động.
class _FeaturedAiCard extends StatelessWidget {
  final VoidCallback onTap;

  const _FeaturedAiCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      key: const Key('feature-ai-chat'),
      onTap: onTap,
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          const CookieIcon(icon: Icons.smart_toy_outlined, color: AppColors.clay, size: 60, lobes: 12),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Trợ Lý AI Ôn Bài', style: theme.textTheme.titleMedium?.copyWith(fontSize: 18)),
                const SizedBox(height: 2),
                Text(
                  'Hội thoại & Ngữ pháp',
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          GlassSurface(
            borderRadius: BorderRadius.circular(100),
            tint: AppColors.clayDeep.withValues(alpha: 0.92),
            shadow: false,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: const Text(
              'Bắt đầu',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _FeatureCard extends ConsumerWidget {
  final _Feature feature;

  const _FeatureCard({required this.feature});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final dueCount = feature.route == AppConstants.flashcardRoute
        ? ref.watch(srsDueCountProvider)
        : null;
    final subtitle = dueCount?.when(
          data: (count) => '$count thẻ cần ôn hôm nay',
          loading: () => 'Đang tải thẻ ôn tập…',
          error: (_, _) => 'Không tải được số thẻ ôn tập',
        ) ??
        feature.subtitle;
    return GlassCard(
      onTap: () async {
        final lesson = feature.route == AppConstants.pronunciationRoute
            ? await _currentLesson(ref)
            : null;
        if (!context.mounted) return;
        context.push(lesson == null ? feature.route : '${feature.route}?lessonId=${lesson.id}');
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CookieIcon(icon: feature.icon, color: feature.color),
          const Spacer(),
          Text(feature.title, style: theme.textTheme.titleSmall?.copyWith(fontSize: 15)),
          const SizedBox(height: 2),
          Text(subtitle, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}
