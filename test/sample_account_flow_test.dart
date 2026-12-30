import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/app/runtime_services.dart';
import 'package:huazhu/data/app_models.dart';
import 'package:huazhu/data/client_data.dart';
import 'package:huazhu/data/demo_accounts.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppRuntimeServices runtime;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    runtime = AppRuntimeServices();
  });
  tearDown(() => runtime.dispose());

  final id = DemoAccounts.ids.first;
  Future<AccountIdentity> signIn({bool remember = true}) => runtime.login(
    studentId: id,
    authMode: AuthMode.mobile,
    password: DemoAccounts.password,
    remember: remember,
  );

  test('仅本地数据源可直接恢复示例会话，兼容已有账号', () async {
    final first = await runtime.restoreAuthentication();
    expect(first.hasLocalAccess, useLocalCatalog);
    expect(first.account?.studentId, useLocalCatalog ? id : null);
    expect((await runtime.readAccounts()).length, useLocalCatalog ? 1 : 0);
    expect(await runtime.hasSavedPassword(id, AuthMode.mobile), isFalse);
    await runtime.authentication.accounts.upsert(DemoAccounts.identity(2));
    final next = await runtime.restoreAuthentication();
    expect(next.hasLocalAccess, useLocalCatalog);
    expect(next.account?.studentId, useLocalCatalog ? DemoAccounts.ids.last : null);
    runtime.activeAccount = null;
    await expectLater(
      runtime.login(studentId: id, authMode: AuthMode.mobile, password: 'wrong'),
      throwsStateError,
    );
    expect(runtime.activeAccount, isNull);
  });

  test('登录、恢复、退出、切换和本地数据隔离', () async {
    final account = await signIn();
    expect(account.studentId, id);
    expect((await runtime.readAcademicSnapshot(id)).scores, isNotNull);
    expect(await runtime.readExperimentCatalog(id), isNotNull);
    runtime.activeAccount = null;
    expect((await runtime.restoreAuthentication()).isAuthenticated, isTrue);
    await runtime.logoutAccount(id);
    expect((await runtime.restoreAuthentication()).hasLocalAccess, isFalse);
    final second = DemoAccounts.ids.last;
    await runtime.login(
      studentId: second,
      authMode: AuthMode.mobile,
      password: DemoAccounts.password,
    );
    expect(runtime.activeAccount?.studentId, second);
    expect((await runtime.loginSaved(id)).studentId, id);
    expect((await runtime.readAccounts()).length, 2);
    if (useLocalCatalog) {
      await expectLater(
        runtime.login(studentId: 'unknown', authMode: AuthMode.mobile),
        throwsStateError,
      );
    }
  });

  test('未勾选记住密码时不保存凭据', () async {
    await signIn(remember: false);
    expect(runtime.activeAccount?.studentId, id);
    expect(await runtime.hasSavedPassword(id, AuthMode.mobile), isFalse);
    runtime.activeAccount = null;
    expect((await runtime.restoreAuthentication()).hasLocalAccess, useLocalCatalog);
    await expectLater(runtime.loginSaved(id), throwsStateError);
  });
}
