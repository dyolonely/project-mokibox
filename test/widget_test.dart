import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mokibox/app/app.dart';

void main() {
  testWidgets('MokiBox menampilkan shell navigasi', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MokiBoxApp()));

    expect(find.text('Login diperlukan'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Create'), findsOneWidget);
    expect(find.text('Notifikasi'), findsOneWidget);
    expect(find.text('Profil'), findsOneWidget);
  });
}
