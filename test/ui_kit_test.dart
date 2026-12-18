import 'package:creator_ops_erp/widgets/common/ui_kit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('AppStatusChip displays its label and custom color', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AppStatusChip(label: 'Active', customColor: Colors.green),
        ),
      ),
    );

    final label = tester.widget<Text>(find.text('Active'));
    expect(label.style?.color, Colors.green);
  });
}
