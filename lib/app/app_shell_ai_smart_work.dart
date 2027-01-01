part of 'app_shell.dart';

extension _AppShellAiSmartWork on _AppShellState {
  Future<Map<String, Object?>> _readAiSmartWork(
    Map<String, Object?> args,
  ) async {
    final account = _runtime.activeAccount;
    if (account == null || !_hasApplicationAccess) {
      throw const AiToolException('no_active_account', '请先选择账户');
    }
    final info = BusinessAccess.info;
    final services = BusinessAccess.services;
    if (!info && !services) {
      throw const AiToolException('data_unavailable', '此数据暂不可用');
    }
    final revision = _dataSyncRevision;
    final demo = _demoMode;
    final offline = _settings.offlineMode;
    void check() {
      _aiCheckRefreshAccount(account.studentId);
      if (_runtime.activeAccount?.authMode != account.authMode ||
          revision != _dataSyncRevision ||
          demo != _demoMode ||
          offline != _settings.offlineMode ||
          info != BusinessAccess.info ||
          services != BusinessAccess.services) {
        throw const AiToolException('data_changed', '数据来源已变更，请重新查询');
      }
    }

    final section = (args['section'] as String? ?? '').trim();
    final id = AiCachedBusinessData.smartWorkSectionId(section);
    final online = !offline &&
        !demo &&
        account.authMode != AuthMode.jwxt &&
        !AiNetworkScope.isLocalRead &&
        AiNetworkScope.currentTicket != null;
    var snapshot = demo && !_runtime.isDemoAccount
        ? DemoModeData.smartWork(const SmartWorkPersonalSnapshot())
        : await _runtime.readSmartWorkCached();
    check();
    var failed = false;
    var refreshed = false;
    var verified = false;

    Future<void> attempt(Future<void> Function() load) async {
      check();
      try {
        await load();
      } on AiToolException {
        rethrow;
      } catch (_) {
        failed = true;
      }
      check();
    }

    if (online && info && id != null) {
      await attempt(() async {
        final result = await _runtime.loadSmartWorkPersonalSection(id);
        if (result.superseded) {
          throw const AiToolException('data_changed', '学工数据已变更，请重新查询');
        }
        snapshot = result.snapshot;
        failed = result.sessionExpired ||
            result.failures.isNotEmpty ||
            (snapshot.studentProfile?.sectionErrors[id] ?? '').isNotEmpty;
        refreshed = result.fetchedSections?.contains(id) == true;
        verified = refreshed || result.fetchedSections?.isEmpty == true;
      });
    } else if (online && info && section != '个人信息') {
      await attempt(() async {
        final reuse = _runtime.smartWorkPersonalMenuFresh &&
            snapshot.menuItems.isNotEmpty;
        final menu = await _runtime.loadSmartWorkPersonalMenu();
        check();
        snapshot = snapshot.copyWith(menuItems: menu);
        if (section.isEmpty) {
          refreshed = !reuse;
          verified = true;
          return;
        }
        final item = menu.where((item) => item.name == section).singleOrNull;
        if (item == null) return;
        final previous = snapshot.genericRecords[item.name];
        final records = await _runtime.loadSmartWorkGeneric(
          name: item.name,
          url: item.url,
        );
        snapshot = snapshot.copyWith(
          genericRecords: {...snapshot.genericRecords, item.name: records},
        );
        refreshed = previous == null || previous.updatedAt != records.updatedAt;
        verified = true;
      });
    }
    if (online && services && section.isEmpty) {
      await attempt(() async {
        final reuse = _runtime.smartWorkServiceMenuFresh &&
            snapshot.serviceMenu.isNotEmpty;
        final menu = await _runtime.loadSmartWorkServiceMenu();
        snapshot = snapshot.copyWith(serviceMenu: menu);
        refreshed = refreshed || !reuse;
        verified = true;
      });
    }
    check();

    final result = AiCachedBusinessData.smartWork(
      info ? snapshot : SmartWorkPersonalSnapshot(serviceMenu: snapshot.serviceMenu),
      args,
    );
    final hasServices = services &&
        (snapshot.serviceMenuUpdatedAt != null ||
            snapshot.serviceMenu.isNotEmpty);
    if (!info) {
      result.remove('sections');
      result.remove('hint');
      result['total'] = (result['services'] as List).length;
      result['available'] = hasServices;
    }
    if (!services) result.remove('services');
    if (section.isEmpty && hasServices) result['available'] = true;
    final available = result['available'] == true;
    if (available && !online) {
      result['cached'] = true;
      result['freshness'] = 'unknown';
      if (offline) result['offline'] = true;
    } else {
      result.addAll(AiAppAcademicData.readStatus(
        available: available,
        refreshed: refreshed && !failed,
        validCache: verified && !failed,
        failed: failed,
        pending: false,
        offline: offline,
      ));
    }
    if (section.isEmpty) result['freshnessScope'] = 'directory';
    result['discoverActions'] = {
      'tool': 'huazhu_list_actions',
      'arguments': {
        'category': 'smart_work',
        if (args['query'] != null) 'query': args['query'],
      },
    };
    return result;
  }
}
