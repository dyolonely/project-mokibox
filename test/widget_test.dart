import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mokibox/app/app.dart';

void main() {
  testWidgets('MokiBox menampilkan shell navigasi', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MokiBoxApp()));

    expect(find.text('Masuk ke Hutan Moki'), findsOneWidget);
    expect(find.text('Jelajah'), findsOneWidget);
    expect(find.text('Kotak Moki'), findsOneWidget);
    expect(find.text('Kabar Moki'), findsOneWidget);
    expect(find.text('Profil Moki'), findsOneWidget);
  });
}
