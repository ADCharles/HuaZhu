import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/features/authentication/authentication_page.dart';
import 'package:huazhu/features/authentication/authentication_models.dart';
import 'package:huazhu/data/app_models.dart';
import 'package:huazhu/app/app_edition.dart';
import 'package:huazhu/theme/ecjtu_theme.dart';

void main() {
  testWidgets(
    'first-login selector requires ten consecutive empty-password taps',
    (tester) async {
      var calls = 0;
      AuthModeDetails.originalLoginSystem = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: EcjtuTheme.light,
          home: AuthenticationPage(
            savedAccounts: const [],
            status: AuthenticationStatus.idle,
            onLogin:
                ({
                  required studentId,
                  required authMode,
                  required password,
                  required captcha,
                  required remember,
                  preserveSavedCredentials = false,
                }) async {
                  calls++;
                  throw StateError('unexpected login');
                },
          ),
        ),
      );
      await tester.pumpAndSettle();
      final hint = find.text('请使用「智慧交大」账号密码登录');
      expect(hint, findsOneWidget);
      final input = find.byType(EditableText);
      await tester.enterText(input.first, '1111');
      final button = find.text('登录').last;
      await tester.ensureVisible(button);
      Future<void> taps(int count) async {
        for (var i = 0; i < count; i++) {
          await tester.tap(button);
          await tester.pump(const Duration(milliseconds: 50));
        }
      }

      await taps(5);
      await tester.enterText(input.at(1), 'x');
      await tester.enterText(input.at(1), '');
      await tester.ensureVisible(button);
      await taps(9);
      expect(hint, findsOneWidget);
      expect(find.text('网页版'), findsNothing);
      await taps(1);
      await tester.pumpAndSettle();
      expect(
        find.text('网页版'),
        AppEdition.isDevelopment ? findsWidgets : findsNothing,
      );
      expect(hint, AppEdition.isDevelopment ? findsNothing : findsOneWidget);
      expect(calls, 0);
    },
  );
}
