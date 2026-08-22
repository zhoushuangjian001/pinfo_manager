import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:population_workbench/app/app.dart';

void main() {
  testWidgets('starts at package selection', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: PopulationWorkbenchApp()),
    );
    await tester.pumpAndSettle();

    expect(find.text('选择 U盘数据包'), findsOneWidget);
    expect(find.text('选择数据包目录'), findsOneWidget);
  });
}
