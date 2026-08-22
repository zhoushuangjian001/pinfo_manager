import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:population_workbench/app/session/package_session.dart';

void main() {
  test('invalid directory selection does not enter repair state', () async {
    final directory = await Directory.systemTemp.createTemp(
      'population_session_invalid_selection_test_',
    );
    addTearDown(() {
      if (directory.existsSync()) {
        directory.deleteSync(recursive: true);
      }
    });

    final container = ProviderContainer();
    addTearDown(container.dispose);

    final canLogin = await container
        .read(packageSessionControllerProvider.notifier)
        .selectPackageDirectory(directory.path);
    final session = container.read(packageSessionControllerProvider);

    expect(canLogin, isFalse);
    expect(session.hasPackage, isFalse);
    expect(session.requiresRepair, isFalse);
    expect(session.lastError, contains('缺少 package.json'));
  });
}
