import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_chat_app/features/realtime_chat/presentation/conversations_screen.dart';

void main() {
  test('message stream uses an async generator to forward live updates', () {
    final source = File('lib/features/realtime_chat/data/chat_repository.dart')
        .readAsStringSync();
    expect(
      source,
      matches(
        RegExp(
          r'Stream<ChatPageData>\s+watchMessages\(\s*String conversationId,\s*ChatType type,?\s*\)\s*async\*',
        ),
      ),
    );
    expect(source, contains('yield* connection.switchMap((connected)'));
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('conversation card casts a shadow in $mode and keeps tap', (
      tester,
    ) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          darkTheme: ThemeData.dark(),
          themeMode: mode,
          home: Scaffold(
            body: ConversationCardSurface(
              child: ListTile(
                title: const Text('Bạn học'),
                onTap: () => tapped = true,
              ),
            ),
          ),
        ),
      );
      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find.descendant(
                      of: find.byType(ConversationCardSurface),
                      matching: find.byType(DecoratedBox),
                    ),
                  )
                  .decoration
              as BoxDecoration;
      expect(decoration.boxShadow, isNotEmpty);
      expect(decoration.borderRadius, BorderRadius.circular(16));
      final material = tester.widget<Material>(
        find.descendant(
          of: find.byType(ConversationCardSurface),
          matching: find.byType(Material),
        ),
      );
      expect(
        material.color,
        Theme.of(tester.element(find.text('Bạn học')))
            .colorScheme
            .surfaceContainerLow,
      );
      await tester.tap(find.text('Bạn học'));
      expect(tapped, isTrue);
    });
  }
}
