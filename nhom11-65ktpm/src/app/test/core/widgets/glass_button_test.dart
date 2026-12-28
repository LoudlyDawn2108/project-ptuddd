import 'package:chailish/core/contracts/models/user_profile.dart';
import 'package:chailish/core/theme/app_theme.dart';
import 'package:chailish/core/widgets/glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('nút hẹp thu nhỏ chữ cho vừa, không cắt nhãn', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Center(
          child: SizedBox(
            width: 110,
            child: GlassButton(label: 'Chữ tiếp theo', icon: Icons.arrow_forward, expand: true, onPressed: () {}),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final label = find.text('Chữ tiếp theo');
    final button = tester.getRect(find.byType(GlassButton));
    final text = tester.getRect(label);
    expect(text.left, greaterThanOrEqualTo(button.left));
    expect(text.right, lessThanOrEqualTo(button.right));
    // Nhãn được dàn đủ chiều rộng tự nhiên (không có dấu "…") rồi mới thu nhỏ.
    expect(tester.widget<Text>(label).overflow, isNull);
    expect(tester.getSize(label).width, greaterThan(text.width));
  });

  test('tên trình độ hiển thị bằng tiếng Việt', () {
    expect(levelLabel('beginner'), 'Mới bắt đầu');
    expect(levelLabel('HSK1'), 'HSK 1');
    expect(levelLabel('khác'), 'khác');
  });
}
