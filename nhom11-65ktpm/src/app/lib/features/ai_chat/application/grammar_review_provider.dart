import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/contracts/auth_repository.dart';
import '../data/ai_chat_repository.dart';
import '../data/models/ai_chat_models.dart';

/// Các điểm ngữ pháp hay sai trong những phiên AI gần đây; khách chưa đăng nhập thì rỗng.
/// Tải lại khi đổi tài khoản và mỗi khi có thêm một câu được phân tích.
final grammarReviewProvider = FutureProvider<List<GrammarReviewItem>>(
  (ref) async {
    final user = await ref
        .watch(currentUserProvider.future)
        .then<Object?>((u) => u, onError: (_, _) => null);
    if (user == null) return const [];
    return ref.watch(aiChatRepositoryProvider).getGrammarReview();
  },
  // Lỗi hiện ngay kèm nút thử lại ở màn ôn; Trang chủ chỉ ẩn thẻ gợi ý.
  retry: (_, _) => null,
);
