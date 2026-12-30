part of 'app_shell.dart';

extension _AppShellAiPages on _AppShellState {
  void _registerAiAcademicRefresh(AiBridge bridge) {
    bool available() =>
        mounted &&
        _hasApplicationAccess &&
        _runtime.activeAccount != null &&
        !_settings.offlineMode &&
        !_dataSyncLoading &&
        !_runtime.isDemoAccount;
    bridge.registerAction(
      AiSemanticAction(
        id: 'curriculum.refresh',
        title: '获取培养方案',
        description: '获取当前账户最新培养方案',
        kind: AiActionKind.button,
        isAvailable: () => available() && !_curriculumLoading,
        invoke: (_) async {
          final account = _runtime.activeAccount!.studentId;
          _runtime.http.invalidateAcademicFeature(
            'curriculum',
            studentId: account,
          );
          await _requestCurriculum();
          _aiCheckRefreshAccount(account);
          if (_curriculumSyncState == SettingsSyncState.error) {
            throw const AiToolException('fetch_failed', '培养方案暂未获取成功');
          }
        },
      ),
    );
    bridge.registerAction(
      AiSemanticAction(
        id: 'experiments.refresh',
        title: '获取实验安排',
        description: '获取当前或指定学期的实验安排',
        kind: AiActionKind.button,
        isAvailable: () => available() && _experimentSyncState != SettingsSyncState.pending,
        arguments: [AiActionArgument(name: 'term', title: '学期', maxLength: 16)],
        invoke: (args) async {
          final term = args['term'] as String?;
          if (term != null &&
              term != 'all' &&
              !RegExp(r'^20\d{2}\.[12]$').hasMatch(term)) {
            throw const AiToolException('invalid_arguments', '请选择有效学期');
          }
          final account = _runtime.activeAccount!.studentId;
          await _runtime.recovery.runManualRequest(
            () => _loadExperimentsWithRecovery(term: term),
          );
          _aiCheckRefreshAccount(account);
        },
      ),
    );
    for (final entry in const {
      'schedule': '课程表',
      'exams': '考试安排',
      'retakes': '补考安排',
    }.entries) {
      bridge.registerAction(
        AiSemanticAction(
          id: '${entry.key}.refresh',
          title: '获取${entry.value}',
          description: '获取当前账户最新${entry.value}',
          kind: AiActionKind.button,
          isAvailable: () =>
              available() &&
              (entry.key == 'schedule'
                  ? !_arrangementLoading
                  : !_examRequestsPending.contains(entry.key)),
          invoke: (_) async {
            final account = _runtime.activeAccount!.studentId;
            await _requestArrangementData(
              manual: true,
              requestedFeature: entry.key,
            );
            _aiCheckRefreshAccount(account);
            final error = entry.key == 'schedule'
                ? _arrangementError
                : _examRequestErrors[entry.key];
            if (error != null) throw AiToolException('fetch_failed', error);
          },
        ),
      );
    }
  }

  void _aiCheckRefreshAccount(String account) {
    if (!mounted ||
        !_hasApplicationAccess ||
        _runtime.activeAccount?.studentId != account) {
      throw const AiToolException('account_changed', '当前账户已变更');
    }
  }

  void _registerAiPages(AiBridge bridge) {
    bool available() =>
        mounted && _hasApplicationAccess && _runtime.activeAccount != null;
    bool smart() =>
        available() && _runtime.activeAccount!.authMode != AuthMode.jwxt;
    bridge.registerAction(
      AiSemanticAction(
        id: 'accounts.close',
        title: '返回账户管理前的页面',
        description: '关闭当前账户管理层，不读取或修改登录凭据',
        kind: AiActionKind.openFeature,
        isAvailable: () => available() && _showAccountManager,
        invoke: (_) => _setState(() {
          _showAccountManager = false;
          _accountManagerStartEditor = false;
          _accountManagerStartExisting = false;
          _accountManagerCaptchaOnly = false;
        }),
      ),
    );
    bridge.registerAction(
      AiAppBusinessActions.namedOpen<SmartWorkPersonalMenuItem>(
        id: 'smart_work.record',
        title: '打开个人业务记录',
        feature: 'smart_work',
        description:
            '按 source:smart_work 目录中真实功能名称 name 打开个人业务记录，包括已有动态菜单；非固定按钮白名单，结果再用对应 section 读取',
        available: smart,
        readItems: () => _runtime.loadSmartWorkPersonalMenu(),
        label: (item) => item.name,
        open: (item) async {
          final account = _runtime.activeAccount!.studentId;
          _dismissAiPage();
          _openWorkbenchDestination(WorkbenchDestination.smartWork);
          final page = switch (item.name) {
            '学籍信息' => SmartWorkPageView.profile,
            '体测成绩' => SmartWorkPageView.sport,
            '综测信息' => SmartWorkPageView.evaluation,
            '我的奖学金' => SmartWorkPageView.scholarships,
            _ => SmartWorkPageView.generic,
          };
          if (page == SmartWorkPageView.generic) {
            await _runtime.loadSmartWorkGeneric(name: item.name, url: item.url);
          }
          _aiCheckRefreshAccount(account);
          _setState(() {
            _smartWorkPage = page;
            _smartWorkGenericTarget = page == SmartWorkPageView.generic
                ? SmartWorkGenericTarget(name: item.name, url: item.url)
                : null;
          });
          _aiAttribution!.bindPage(features: _aiPageFeatures);
          await WidgetsBinding.instance.endOfFrame;
        },
      ),
    );
    bridge.registerAction(
      AiAppBusinessActions.namedOpen<SmartWorkServiceMenuItem>(
        id: 'smart_work.service',
        title: '打开学工功能',
        feature: 'smart_work',
        description:
            '按 source:smart_work services 中的真实功能名称 name 打开学校动态功能菜单对应原页面',
        available: () => smart() && !_settings.offlineMode,
        readItems: () => _runtime.loadSmartWorkServiceMenu(),
        label: (item) => item.name,
        open: (item) =>
            _openSmartWorkUrl(Uri.parse(item.url), title: item.name),
      ),
    );
    bridge.registerAction(
      AiAppBusinessActions.applicationOpen(
        available: () =>
            available() &&
            !_settings.offlineMode &&
            _runtime.activeAccount?.authMode == AuthMode.mobile,
        readApplications: () =>
            _runtime.loadMobileApplications(allowStaleOnFailure: false),
        open: _openMobileApplication,
      ),
    );
    bridge.registerAction(
      AiSemanticAction(
        id: 'mobile_apps.fetch',
        title: '获取移动应用目录',
        description:
            '获取当前可用应用、真实 ID 与名称，再读取 source:apps；打开应用前先核对目录，不沿用不存在的入口。force=true重新获取。',
        featureId: 'mobile_apps',
        kind: AiActionKind.button,
        isAvailable: () =>
            available() &&
            !_settings.offlineMode &&
            _runtime.activeAccount?.authMode == AuthMode.mobile,
        arguments: [
          AiActionArgument(
            name: 'force',
            title: '重新获取',
            type: AiArgumentType.boolean,
          ),
        ],
        invoke: (args) async {
          final account = _runtime.activeAccount!.studentId;
          await _runtime.loadMobileApplications(
            force: args['force'] == true,
            allowStaleOnFailure: false,
          );
          _aiCheckRefreshAccount(account);
        },
      ),
    );
    void open(
      String id,
      String title,
      VoidCallback callback, {
      bool Function()? enabled,
      String? description,
    }) {
      bridge.registerAction(
        AiSemanticAction(
          id: id,
          title: title,
          description: description ?? '打开$title',
          kind: AiActionKind.openFeature,
          isAvailable: enabled ?? available,
          invoke: (_) {
            _dismissAiPage();
            callback();
            return WidgetsBinding.instance.endOfFrame;
          },
        ),
      );
    }

    for (final item in {
      SmartWorkPageView.profile: '学籍信息',
      SmartWorkPageView.family: '家庭信息',
      SmartWorkPageView.dormitory: '宿舍信息',
      SmartWorkPageView.changes: '学籍异动',
      SmartWorkPageView.sport: '体测成绩',
      SmartWorkPageView.scholarships: '我的奖学金',
      SmartWorkPageView.evaluation: '综测信息',
      SmartWorkPageView.enrollment: '入学登记表',
      SmartWorkPageView.notifications: '学工通知',
      SmartWorkPageView.serviceMenu: '学工服务',
      SmartWorkPageView.menu: '学工信息',
    }.entries) {
      open(
        AiAppBusinessActions.pageId('smart_work', item.key),
        item.value,
        () {
          _openWorkbenchDestination(WorkbenchDestination.smartWork);
          _setState(() => _smartWorkPage = item.key);
        },
        enabled: smart,
      );
    }
    for (final section in ArrangementSection.values) {
      final title = switch (section) {
        ArrangementSection.courses => '课程安排',
        ArrangementSection.exams => '考试安排',
        ArrangementSection.retakes => '补考安排',
        ArrangementSection.experiments => '实验安排',
      };
      open('schedule.${section.name}', title, () {
        _openAcademicPage(AcademicPage.arrangement);
        _setState(() => _arrangementSection = section);
      });
    }
    for (final item in {
      EnhancementsPageView.leave: '快速请假',
      EnhancementsPageView.electricity: '电费充值',
      EnhancementsPageView.campusNetwork: '校园网',
    }.entries) {
      open(
        'enhancements.${item.key.name.toLowerCase()}',
        item.value,
        () {
          _openWorkbenchDestination(WorkbenchDestination.enhancements);
          _setState(() => _enhancementPage = item.key);
        },
        enabled: () =>
            smart() &&
            (item.key != EnhancementsPageView.electricity ||
                _runtime.activeAccount!.authMode == AuthMode.mobile),
        description: switch (item.key) {
          EnhancementsPageView.leave =>
            '增强插件的快速请假预填页；填写使用 leave.prepare，打开已填写申请使用 leave.open；只打开原始请假申请使用 smart_work.leave。',
          EnhancementsPageView.electricity =>
            '增强插件的电费充值页，属于移动华交；读取缓存使用 electricity，更新电量和余额使用 electricity.refresh；填写金额、创建充值订单并调起支付应用使用 electricity.prepare。',
          _ =>
            '增强插件的校园网登录页，提供上网认证、宽带登录和网络检测；打开后读取 controls 获取真实选项和按钮，不读取或复述已保存密码。',
        },
      );
    }
    for (final action in AiAppBusinessActions.enhancementLinks(
      available: () => smart() && !_settings.offlineMode,
      openEvaluation: _openMutualEvaluation,
      openOnlineLearning: _openOnlineLearning,
    )) {
      bridge.registerAction(action);
    }
    bridge.registerAction(
      AiAppBusinessActions.preparedLeave(
        available: () => smart() && !_settings.offlineMode,
        readDraft: () => _aiLeaveDraft,
        open: _openSmartWorkLeave,
      ),
    );
    bridge.registerAction(
      AiAppBusinessActions.officialLeave(
        available: () => smart() && !_settings.offlineMode,
        open: () =>
            _openSmartWorkUrl(EcjtuEndpoints.smartWorkLeave, title: '请假申请'),
      ),
    );
    for (final order in [false, true]) {
      Map<String, Object?> electricityResult = const {};
      bridge.registerAction(
        AiSemanticAction(
          id: order ? 'electricity.order' : 'electricity.prepare',
          title: order ? '创建电费充值订单' : '填写电费充值',
          description: order
              ? '仅在明确要求创建订单时使用，需要用户在电费页面确认。调起应用不等于支付成功。'
              : '直接在电费页填写金额与支付方式，返回已填内容，不创建订单。',
          featureId: 'electricity',
          kind: AiActionKind.button,
          isAvailable: () =>
              available() &&
              !_settings.offlineMode &&
              _runtime.activeAccount?.authMode == AuthMode.mobile,
          arguments: [
            AiActionArgument(
              name: 'amount',
              title: '充值金额',
              required: true,
              description: '人民币元，例如1或1.00',
              maxLength: 7,
            ),
            AiActionArgument(
              name: 'paymentMethod',
              title: '支付方式',
              required: true,
              choices: ['wechat', 'alipay'],
            ),
            if (order)
            AiActionArgument(
              name: 'openApplication',
              title: '调起支付应用',
              type: AiArgumentType.boolean,
            ),
          ],
          invoke: (args) async {
            electricityResult = const {};
            final account = _runtime.activeAccount!.studentId;
            void check() {
              AiActionInvocation.checkActive();
              _aiCheckRefreshAccount(account);
            }

            check();
            _dismissAiPage();
            if (_selected != AppTab.workbench ||
                !_showEnhancements ||
                _showMobileMessages) {
              _openWorkbenchDestination(WorkbenchDestination.enhancements);
            }
            _setState(() => _enhancementPage = EnhancementsPageView.electricity);
            await WidgetsBinding.instance.endOfFrame;
            check();
            try {
              electricityResult = await _aiElectricity.prepare(
                accountId: account,
                amount: (args['amount'] as String).trim(),
                payCode: args['paymentMethod'] == 'wechat' ? '02' : '01',
                createOrder: order,
                openApplication: order && args['openApplication'] == true,
                check: check,
              );
            } on StateError catch (error) {
              throw AiToolException('electricity_not_ready', error.message);
            }
            check();
          },
          readResult: (_) => electricityResult,
        ),
      );
    }
    bridge.registerAction(
      AiSemanticAction(
        id: 'electricity.refresh',
        title: '重新读取电费',
        description:
            '读取已绑定或缓存宿舍的最新电量、余额和充值信息；结果可用 electricity 数据源读取，宿舍选项可在电费页通过 controls 选择',
        featureId: 'electricity',
        kind: AiActionKind.button,
        isAvailable: () =>
            available() &&
            !_settings.offlineMode &&
            _runtime.activeAccount?.authMode == AuthMode.mobile,
        invoke: (_) async {
          final account = _runtime.activeAccount!.studentId;
          final cached = await _runtime.readElectricityCached();
          final state = cached?['state'] as Map?;
          final location = state?['location'] as Map?;
          await _runtime.loadElectricity({
            if (location != null)
              for (final entry in location.entries)
                entry.key.toString(): entry.value.toString(),
          });
          _aiCheckRefreshAccount(account);
        },
      ),
    );
    open('notices.school_calendar', '校历', () {
      _openWorkbenchDestination(WorkbenchDestination.noticesAndCalendar);
      _setState(() => _noticesCalendarOpen = true);
    }, enabled: smart);
    for (final search in [false, true]) {
      bridge.registerAction(
        AiSemanticAction(
          id: search ? 'notices.search' : 'notices.fetch',
          title: search ? '搜索通知' : '获取通知',
          description: search
              ? '按关键词原生搜索服务端所有通知，不是筛选本机缓存。每次返回指定页，随后使用 source:notices query:同一关键词读取搜索结果；不需要先打开页面。'
              : '原生获取通知列表指定页；逐页浏览全量通知计入网络额度。查竞赛、比赛、讲座等具体主题应使用 notices.search 服务端检索。',
          featureId: 'notices',
          kind: AiActionKind.button,
          isAvailable: () => smart() && !_settings.offlineMode,
          arguments: [
            AiActionArgument(
              name: 'page',
              title: '页码',
              type: AiArgumentType.integer,
              minimum: 1,
              maximum: 1000,
            ),
            AiActionArgument(
              name: 'keyword',
              title: '搜索关键词',
              required: search,
              maxLength: 128,
            ),
            AiActionArgument(
              name: 'category',
              title: '通知分类 ID',
              description: '使用 notices 返回的分类 ID',
              maxLength: 128,
            ),
          ],
          invoke: (args) => AiNoticeRequestPolicy.run(
            args['keyword'] as String? ?? '',
            () async {
              if (search && (args['keyword'] as String).trim().isEmpty) {
                throw const AiToolException('invalid_arguments', '请填写搜索关键词');
              }
              await AiNativeNetwork.attribution?.reserveNative('notices');
              final account = _runtime.activeAccount!.studentId;
              final page = await _runtime.loadNotices(
                force: true,
                page: args['page'] as int? ?? 1,
                keyword: args['keyword'] as String? ?? '',
                category: args['category'] as String? ?? '',
              );
              _aiCheckRefreshAccount(account);
              _aiNoticeMemory.remember(
                account,
                page,
                keyword: args['keyword'] as String? ?? '',
                category: args['category'] as String? ?? '',
              );
            },
          ),
        ),
      );
    }
    for (final display in [false, true]) {
      bridge.registerAction(
        AiAppBusinessActions.query(
          id: display ? 'notices.open_detail' : 'notices.fetch_detail',
          title: display ? '打开通知详情' : '获取通知详情',
          description: display
              ? '打开 source:notices 列表中指定 id 的通知，显示正文与附件；工具读取正文使用 source:notice_detail 和 id'
              : '获取 source:notices 列表中指定 id 的通知正文；随后使用 source:notice_detail 和相同 id 读取缓存正文与附件名称',
          feature: 'notices',
          available: () => smart() && !_settings.offlineMode,
          arguments: [
            AiActionArgument(
              name: 'id',
              title: '通知 ID',
              required: true,
              maxLength: 256,
            ),
          ],
          invoke: (args) async {
            final account = _runtime.activeAccount!.studentId;
            final id = args['id'] as String;
            await _runtime.loadNoticeDetail(id);
            _aiCheckRefreshAccount(account);
            if (display) {
              _dismissAiPage();
              _aiAttribution!.bindPage(
                features: {..._aiPageFeatures, 'notices'},
              );
              _openWorkbenchDestination(
                WorkbenchDestination.noticesAndCalendar,
              );
              _setState(() {
                _pendingNoticeId = id;
                _pendingNoticeFromCalendar = false;
                _noticesCalendarOpen = false;
              });
              await WidgetsBinding.instance.endOfFrame;
            }
          },
        ),
      );
    }
    open('accounts.open', '账户管理', _openAccountManager);
    bridge.registerAction(
      AiSemanticAction(
        id: 'physics.fill',
        title: '填入物理实验数据',
        description:
            '一次填入全部数据并打开原生实验计算器显示计算结果。先用get_physics_schema读取单位及输入结构，data传完整或部分输入对象的JSON，不逐个填写输入框。',
        kind: AiActionKind.button,
        isAvailable: available,
        arguments: [
          AiActionArgument(
            name: 'experimentId',
            title: '实验编号',
            required: true,
            choices: PhysicsCatalog.calculators
                .where((c) => c.implemented)
                .map((c) => c.id)
                .toList(),
          ),
          AiActionArgument(
            name: 'data',
            title: '实验输入数据JSON',
            required: true,
            maxLength: 65536,
          ),
        ],
        invoke: (args) async {
          final account = _runtime.activeAccount!.studentId;
          final id = args['experimentId'] as String;
          Object? raw;
          try {
            raw = jsonDecode(args['data'] as String);
          } on FormatException {
            throw const AiToolException('invalid_arguments', '实验数据格式无法读取');
          }
          final inputs = AiPhysicsCalculations.normalizeInputs(id, raw);
          final output = AiPhysicsCalculations.calculate({
            'experimentId': id,
            'data': inputs,
          });
          final calculator = PhysicsCatalog.calculators.firstWhere(
            (c) => c.id == id,
          );
          final storageId = id == 'liquid-refractive-index'
              ? 'liquid_refractive_index'
              : id.replaceAll('-', '_');
          final key = PhysicsStorageScope.baseKeys.firstWhere(
            (k) => k == 'ecjtu.physics.$storageId',
          );
          await PhysicsStorageScope.writeRaw(
            key,
            jsonEncode({
              'experiment': calculator.title,
              'savedAt': DateTime.now().toIso8601String(),
              'inputs': inputs,
              'output': output['calculation'],
            }),
            account,
          );
          if (!mounted || account != _runtime.activeAccount?.studentId) {
            throw const AiToolException('account_changed', '当前账户已变更');
          }
          _aiPhysicsRevision++;
          _dismissAiPage();
          _openWorkbenchDestination(WorkbenchDestination.physics);
          _openPhysicsCalculatorImpl(calculator);
        },
      ),
    );
    open(
      'physics.open',
      '物理实验计算器',
      () => _openWorkbenchDestination(WorkbenchDestination.physics),
      enabled: available,
    );
    for (final calculator in PhysicsCatalog.calculators.where(
      (c) => c.implemented,
    )) {
      open('physics.${calculator.id}', calculator.title, () {
        _openWorkbenchDestination(WorkbenchDestination.physics);
        _openPhysicsCalculatorImpl(calculator);
      }, enabled: available);
    }
    bridge.registerAction(
      AiSemanticAction(
        id: 'scores.select_term',
        title: '查看某学期成绩',
        description: '选择已有成绩的学期并打开成绩页',
        kind: AiActionKind.openFeature,
        isAvailable: available,
        arguments: [
          AiActionArgument(
            name: 'term',
            title: '学期',
            required: true,
            maxLength: 128,
          ),
        ],
        invoke: (args) async {
          final term = args['term'] as String;
          if (!_displayScoreSnapshot.records.any((r) => r.term == term)) {
            throw const AiToolException('invalid_arguments', '此学期暂无成绩数据');
          }
          _dismissAiPage();
          final next = _settings.copyWith(selectedScoreTerm: term);
          await _settingsStorage.write(next, _runtime.activeAccount!.studentId);
          _setState(() {
            _accountSettings = next;
            _selected = AppTab.academic;
            _academicPage = AcademicPage.scores;
          });
          widget.onSettingsChanged(next);
        },
      ),
    );
    bridge.registerAction(
      AiSemanticAction(
        id: 'diary.save',
        title: '保存日记',
        description:
            '保存指定日期的标题或正文；先读取日记，将其 updatedAt 作为 expectedUpdatedAt；新日记填写空字符串',
        kind: AiActionKind.button,
        isAvailable: available,
        arguments: [
          AiActionArgument(
            name: 'date',
            title: '日期',
            required: true,
            maxLength: 10,
          ),
          AiActionArgument(
            name: 'expectedUpdatedAt',
            title: '当前修改时间',
            required: true,
            maxLength: 40,
          ),
          AiActionArgument(name: 'title', title: '标题', maxLength: 1000),
          AiActionArgument(name: 'body', title: '正文', maxLength: 2000000),
          AiActionArgument(
            name: 'markdown',
            title: 'Markdown',
            type: AiArgumentType.boolean,
          ),
          AiActionArgument(
            name: 'renderScale',
            title: '文字比例',
            type: AiArgumentType.number,
            minimum: .75,
            maximum: 2,
          ),
        ],
        invoke: (a) async {
          if (!a.keys.any(
            (key) => {'title', 'body', 'markdown', 'renderScale'}.contains(key),
          )) {
            throw const AiToolException('invalid_arguments', '请填写日记内容');
          }
          final date = _aiDate(a['date'], diary: true);
          final account = _runtime.activeAccount!.studentId;
          await _runtime.calendarNotes.diary.updateEntry(account, date, (
            entry,
          ) {
            final expected = a['expectedUpdatedAt'] as String;
            if (expected !=
                (entry == null
                    ? ''
                    : entry.updatedAt.toUtc().toIso8601String())) {
              throw const AiToolException('diary_changed', '日记已更新，请重新读取后保存');
            }
            return (entry ?? DiaryEntry.empty(date)).edit(
              title: a['title'] as String?,
              body: a['body'] as String?,
              markdown: a['markdown'] as bool?,
              renderScale: (a['renderScale'] as num?)?.toDouble(),
            );
          });
          if (mounted && _runtime.activeAccount?.studentId == account)
            await _loadCalendarNotes(account);
        },
      ),
    );
  }
}
