part of 'app_shell.dart';

extension _AppShellAiData on _AppShellState {
  Future<List<AiChatAttachment>> _readNoticeImages(
    Map<String, Object?> args,
  ) async {
    final account = _runtime.activeAccount;
    if (account == null || !_hasApplicationAccess || _settings.offlineMode)
      throw const AiToolException('image_unavailable', '当前无法读取通知图片');
    final detail = await _runtime.loadNoticeDetail(args['noticeId'] as String);
    _aiCheckRefreshAccount(account.studentId);
    final sources = AiCachedNoticesReader.imageSources(detail);
    final ids =
        (args['imageIds'] as List?)?.cast<String>() ??
        [for (var i = 1; i <= sources.length && i <= 6; i++) 'img-$i'];
    final images = <AiChatAttachment>[];
    final reader = AiAttachmentReader(desktop: false);
    final token = AiChatCancellation();
    var size = 0;
    for (final id in ids.toSet()) {
      final number = int.tryParse(id.replaceFirst(RegExp(r'^img-'), '')) ?? 0;
      if (number < 1 || number > sources.length)
        throw const AiToolException('image_unavailable', '请使用通知正文返回的图片编号');
      final raw = sources[number - 1];
      final uri = Uri.tryParse(raw);
      if (uri == null) continue;
      final url = uri.hasScheme ? uri : detail.contentBaseUrl?.resolveUri(uri);
      if (url == null) continue;
      _aiCheckRefreshAccount(account.studentId);
      final bytes = raw.startsWith('data:image/')
          ? UriData.parse(raw).contentAsBytes()
          : await _runtime.loadNoticeAsset(url, source: detail.source);
      _aiCheckRefreshAccount(account.studentId);
      size += bytes.length;
      if (size > AiAttachmentReader.maxTotalBytes)
        throw const AiToolException('image_size', '请分批读取通知图片');
      if (bytes.isEmpty) continue;
      final ext = switch (bytes.first) {
        137 => 'png',
        255 => 'jpg',
        71 => 'gif',
        _ => 'webp',
      };
      final image = await reader.read(
        AiAttachmentInput(name: '通知图片$number.$ext', bytes: bytes),
        token,
      );
      if (image.summary.kind == AiAttachmentKind.image) images.add(image);
    }
    if (images.isEmpty)
      throw const AiToolException('image_unavailable', '未能读取通知图片');
    return images;
  }

  Future<void> _prepareAiAcademicData(
    String source,
    Map<String, Object?> args,
  ) async {
    if (!mounted ||
        !_hasApplicationAccess ||
        _runtime.activeAccount == null ||
        _settings.offlineMode ||
        _demoMode)
      return;
    switch (source) {
      case 'calendar':
        final date = args['date'] == null
            ? _calendarDate
            : _aiDate(args['date'], diary: false);
        final id = _runtime.activeAccount!.studentId;
        final key = _calendarCacheKey(id, date);
        final value = await _loadCalendarForDate(date);
        if (value != null && mounted && _runtime.activeAccount?.studentId == id &&
            key == _calendarCacheKey(id, date) &&
            !identical(_calendarResults[key], value)) {
          // The bridge performs its local read immediately after network preparation.
          final delivery = (key, value);
          _aiCalendarDeliveries.add(delivery);
          Timer.run(() => _aiCalendarDeliveries.remove(delivery));
        }
      case 'schedule' || 'schedule_range' || 'exams' || 'retakes':
        final feature = const {'exams','retakes'}.contains(source) ? source : 'schedule';
        if (!_featureCacheFresh(feature)) {
          await _requestArrangementData(
            requestedFeature: feature,
            retryFailures: true,
          );
        }
      case 'curriculum':
        if (!_featureCacheFresh('curriculum')) {
          await _requestCurriculum(showMessage: false);
        }
    }
  }

  Future<void> _revealAiWorkspace() async {
    if (!mounted || !_hasApplicationAccess) throw const AiToolException('no_active_account', '请先选择账户');
    final owner = _runtime.activeAccount?.studentId;
    if (!_desktopShell && _aiPaneActive &&
        !EcjtuMobileWorkspace.splits(context, MediaQuery.sizeOf(context).width)) {
      await _launchMobileChat();
      if (!mounted) throw const AiToolException('controls_stale', '页面已关闭');
      await WidgetsBinding.instance.endOfFrame;
      await _mobilePaneLayoutKey.currentState?.waitUntilSettled();
      if (!mounted || _runtime.activeAccount?.studentId != owner) {
        throw const AiToolException('account_changed', '当前账户已变更');
      }
    }
  }

  Future<Map<String, Object?>> _readAiData(
    String source,
    Map<String, Object?> args,
  ) async {
    final account = _runtime.activeAccount;
    if (account == null || !_hasApplicationAccess) {
      throw const AiToolException('no_active_account', '请先选择账户');
    }
    if (source == 'controls' || source == 'page') {
      await _revealAiWorkspace();
    }
    final limit = args['limit'] as int? ?? 30;
    final term = args['term'] as String?;
    final result = <String, Object?>{
      'source': source,
      'cached': true,
      'demoMode': _demoMode,
    };
    switch (source) {
      case 'contacts':
        result.addAll(_aiMessaging!.readContacts(args));
      case 'chat':
        result.addAll(_aiMessaging!.readChat(args));
      case 'academic_tools':
        result.addAll(_aiAcademicTools!.read(args));
        if(result['available']!=true){
          result['state']='not_loaded';
          result['hint']='此处读取已查询的结果。先按用途查找 academic 动作，获取目录或运行查询后再读取对应 section。';
          result['next']={'tool':'list_actions','arguments':{'category':'academic'}};
        }
      case 'classrooms':
        result.addAll(_aiClassrooms!.read(args));
      case 'browser':
        if (!RemoteFeatures.browser) throw const AiToolException('unavailable', '网页操作暂不可用');
        await _refreshCefPlaywrightTabs();
        if (!RemoteFeatures.browser) throw const AiToolException('unavailable', '网页操作暂不可用');
        result['cached']=false;
        result.addAll(_aiBrowserControls!.status());
      case 'controls':
        final inventory = _aiControls!.listControls();
        final controls = (inventory['controls'] as List)
            .cast<Map<String, Object?>>();
        final query = (args['query'] as String? ?? '').trim().toLowerCase();
        final filtered = controls
            .where(
              (c) =>
                  query.isEmpty ||
                  '${c['label']} ${c['childrenTexts']}'.toLowerCase().contains(
                    query,
                  ),
            )
            .toList();
        result.addAll({
          'available': inventory['available'],
          'revision': inventory['revision'],
          'actionId': inventory['actionId'],
          'total': filtered.length,
          'controls': filtered.take(limit).toList(),
        });
      case 'schedule_range':
        final from = args['fromDate'] == null
            ? DateUtils.dateOnly(DateTime.now())
            : _aiDate(args['fromDate'], diary: true);
        final to = args['toDate'] == null
            ? from.add(const Duration(days: 7))
            : _aiDate(args['toDate'], diary: true);
        final count = to.difference(from).inDays;
        if (count < 0 || count > 366) {
          throw const AiToolException('invalid_arguments', '请选择一年以内的日期范围');
        }
        final scope = _calendarScope(account.studentId);
        final revision = CalendarResultCache.revision(account.studentId);
        final cached = <String, CalendarReadResult>{};
        final loadingDates = <String>{};
        final maxAge = Duration(minutes: _settings.calendarCacheMinutes);
        final now = DateTime.now();
        final freshness = CalendarResultCache.freshnessRevision(account.studentId);
        final missing = <String>[];
        for (var day = 0; day <= count; day++) {
          final date = DateTime(from.year, from.month, from.day + day);
          if (!CalendarCacheWindow.contains(date, days: _settings.calendarCacheDays)) continue;
          final key = diaryDateKey(date);
          final cacheKey = _calendarCacheKey(account.studentId, date);
          if (_calendarRequestTokens.containsKey(cacheKey)) loadingDates.add(key);
          final hit = _calendarPreview?.$1 == cacheKey
              ? _calendarPreview!.$2
              : _calendarResults[cacheKey];
          if (hit != null) {
            final stamp = _calendarFetchedAt[cacheKey];
            final reusable = stamp != null && stamp.revision == freshness &&
                !stamp.at.isAfter(now) && now.difference(stamp.at) < maxAge;
            cached[key] = hit.isSuccess && hit.code == null && !reusable && !_demoMode
                ? hit.copyWith(code: 'CACHED_EXPIRED')
                : hit;
          } else {
            missing.add(key);
          }
        }
        if (missing.isNotEmpty) {
          cached.addAll(await CalendarResultCache(
            days: _settings.calendarCacheDays,
            persistent: _settings.calendarCachePersistent,
          ).readMany(scope, missing, maxAge: maxAge));
          if (!mounted || _runtime.activeAccount?.studentId != account.studentId ||
              revision != CalendarResultCache.revision(account.studentId) ||
              freshness != CalendarResultCache.freshnessRevision(account.studentId) ||
              scope != _calendarScope(account.studentId)) {
            throw const AiToolException('account_changed', '当前账户已变更');
          }
        }
        result.addAll(
          AiAppAcademicData.scheduleRange(
            records: _displayArrangementSnapshot.schedules,
            args: args,
            today: DateTime.now(),
            anchorDate: _calendarDate,
            context: _displayCalendarContext,
            calendarCache: cached,
            offline: _settings.offlineMode,
            loadingDates: loadingDates,
            updatedAt: _scheduleSyncAt,
          ),
        );
      case 'exams' || 'retakes':
        final type = source == 'retakes'
            ? ExamArrangementType.retake
            : ExamArrangementType.regular;
        final records = _displayArrangementSnapshot.exams
            .where((exam) => exam.type == type)
            .toList();
        result.addAll(
          AiAppAcademicData.exams(
            records: records,
            args: args,
            updatedAt: source == 'retakes'
                ? _restoredFeatureTime('retakes')
                : _examSyncAt,
            today: DateTime.now(),
          ),
        );
        final incomplete = _examRequestErrors.containsKey(source) ||
            _examRequestsPending.contains(source);
        final complete = !incomplete && (_demoMode || _academicFeaturesLoaded.contains(source));
        result['syncComplete'] = complete;
        if (source == 'exams') result['examSource'] = _examSources.wechat ? '微信端' : '教务端';
        if (result['total'] == 0) {
          result['available'] = complete;
          final title = source == 'retakes' ? '补考安排' : '考试安排';
          result['status'] = complete ? 'empty' : _examRequestsPending.contains(source)
              ? 'loading' : _examRequestErrors.containsKey(source) ? 'failed' : 'not_loaded';
          result['message'] = complete ? '所选范围内暂无$title' :
              _examRequestErrors[source] ?? '$title尚未读取完成';
        }
      case 'experiments':
        result.addAll(
          AiAppAcademicData.experiments(
            catalog: _experimentCatalog,
            args: args,
            updatedAt: _experimentSyncAt,
            teachingWeek: _todayTeachingWeek,
          ),
        );
      case 'calendar':
        final date = args['date'] == null
            ? _calendarDate
            : _aiDate(args['date'], diary: false);
        final key = _calendarCacheKey(account.studentId, date);
        final index = _aiCalendarDeliveries.indexWhere((entry) => entry.$1 == key);
        final once = index < 0 ? null : _aiCalendarDeliveries.removeAt(index).$2;
        final inside = CalendarCacheWindow.contains(date, days: _settings.calendarCacheDays);
        final memory = _calendarPreview?.$1 == key
            ? _calendarPreview!.$2
            : !inside
            ? null
            : _demoMode && DateUtils.isSameDay(date, _calendarDate)
            ? _displayCalendarResult
            : _calendarResults[key];
        final cached = once ?? memory ?? (!inside ? null : await CalendarResultCache(
          days: _settings.calendarCacheDays,
          persistent: _settings.calendarCachePersistent,
        ).read(_calendarScope(account.studentId), diaryDateKey(date)));
        if (!mounted || _runtime.activeAccount?.studentId != account.studentId ||
            key != _calendarCacheKey(account.studentId, date)) {
          throw const AiToolException('account_changed', '当前账户已变更');
        }
        result['cached'] = cached?.isSuccess == true &&
            (once == null || cached?.code == 'CACHED_OFFLINE');
        result.addAll(
          AiAppAcademicData.calendarDay(
            date: diaryDateKey(date),
            result: cached,
            loading: _calendarRequestTokens.containsKey(key),
            offline: _settings.offlineMode,
            context: CalendarContextResolver.resolve(
              result: cached ?? CalendarReadResult(date: diaryDateKey(date)),
              arrangement: _displayArrangementSnapshot,
              date: date,
              manualFallback: _settings.manualCalendarFallback,
              manualSemester: _settings.manualSemester,
              manualWeek: _settings.manualWeek,
              manualWeekDay: _settings.manualWeekDay,
              academicAnchor: _calendarAcademicState.anchorFor(
                CalendarContextResolver.academicTermForDate(date),
              ),
            ),
            contextSource: _settings.manualCalendarFallback
                ? 'user_calendar_settings'
                : 'calendar_academic_context',
            limit: limit,
          ),
        );
      case 'schedule':
        final s = _displayArrangementSnapshot;
        final filtered = s.copyWith(
          schedules: s.schedules
              .where((r) => term == null || term == r.term)
              .take(limit)
              .toList(),
          exams: s.exams
              .where((r) => term == null || term == r.term)
              .take(limit)
              .toList(),
          registrations: s.registrations
              .where((r) => term == null || term == r.term)
              .take(limit)
              .toList(),
        );
        result['data'] = AcademicSnapshotStorage().encodeBundle(
          AcademicSnapshotBundle(arrangement: filtered),
        )['arrangement'];
      case 'curriculum':
        result.addAll(
          AiCachedCurriculumData.read(
            snapshot: _displayCurriculumSnapshot,
            args: args,
            updatedAt: _curriculumSyncAt,
          ),
        );
      case 'smart_work':
        result.addAll(
          AiCachedBusinessData.smartWork(
            await _runtime.readSmartWorkCached(),
            args,
          ),
        );
        if (!BusinessAccess.info) {
          final services = result['services'];
          result.remove('sections');
          result['total'] = (services as List?)?.length ?? 0;
          result['available'] = services != null;
          result.remove('hint');
        }
        if (!BusinessAccess.services) result.remove('services');
        result['discoverActions'] = {
          'tool': 'huazhu_list_actions',
          'arguments': {
            'category': 'smart_work',
            if (args['query'] != null) 'query': args['query'],
          },
        };
      case 'electricity':
        result.addAll(
          AiCachedBusinessData.electricitySnapshot(
            snapshot: await _runtime.readElectricityCached(),
            payment: await _runtime.readElectricityPending(),
            customAmounts: await _runtime.readElectricityCustomAmounts(),
            limit: limit,
          ),
        );
        result['discoverActions'] = {
          'tool': 'huazhu_list_actions',
          'arguments': {'category': 'electricity'},
        };
      case 'leave_draft':
        result.addAll(AiCachedBusinessData.leaveDraft(_aiLeaveDraft));
        result['state']=_aiLeaveDraft==null?'no_draft':'draft';
        result['discoverActions'] = {
          'tool': 'huazhu_get_data',
          'arguments': {'source': 'capabilities', 'query': '请假'},
        };
      case 'notices':
        final origin = account.authMode == AuthMode.mobile
            ? NoticeSource.mobile
            : NoticeSource.portal;
        final keyword = (args['query'] as String? ?? '').trim();
        final page = args['page'] as int? ?? 1;
        NoticePage? live;
        if (!_settings.offlineMode) {
          try {
            live = await AiNoticeRequestPolicy.run(keyword, () async {
              await AiNativeNetwork.attribution?.reserveNative('notices');
              return _runtime.loadNotices(
                force: true,
                page: page,
                keyword: keyword,
              );
            });
            _aiCheckRefreshAccount(account.studentId);
            _aiNoticeMemory.remember(
              account.studentId,
              live!,
              keyword: keyword,
            );
          } on AiToolException {
            rethrow;
          } catch (_) {
            _aiCheckRefreshAccount(account.studentId);
            result['refreshFailed'] = true;
          }
        }
        final memory =
            live ??
            _aiNoticeMemory.page(account.studentId, origin, keyword, page) ??
            (page == 1 ? _noticePreview : null);
        result.addAll(
          await AiCachedNoticesReader.notices(
            studentId: account.studentId,
            source: live?.source ?? origin,
            args: args,
            serverSearch:
                keyword.isNotEmpty &&
                (live != null ||
                    _aiNoticeMemory.page(
                          account.studentId,
                          origin,
                          keyword,
                          page,
                        ) !=
                        null),
            pageOnly: live != null || page > 1,
            memory: memory,
          ),
        );
        result['cached'] = live == null || live.cached;
        result['stale'] = live == null || live.stale;
        if (live == null) result['coverage'] = '仅有本地记录，无法确认服务端完整结果';
      case 'notice_detail':
        final id = args['id'] as String;
        NoticeDetail? detail;
        if (!_settings.offlineMode) {
          try {
            detail = await _runtime.loadNoticeDetail(id);
          } on AiToolException {
            rethrow;
          } catch (_) {
            result['refreshFailed'] = true;
          }
          _aiCheckRefreshAccount(account.studentId);
        }
        if (detail != null) {
          result.addAll({
            'available': true,
            'id': id,
            'data': AiCachedNoticesReader.formatDetail(detail),
          });
        } else {
          result.addAll(
            await AiCachedNoticesReader.detail(
              studentId: account.studentId,
              authMode: account.authMode.name,
              id: id,
              lifetime: _runtime.noticesCalendar.contentCacheLifetime,
              persistent: _runtime.noticesCalendar.contentCachePersistent,
              peek: _runtime.noticesCalendar.peekNoticeDetail,
            ),
          );
        }
      case 'school_calendar':
        if (args['year'] case final String year) {
          result.addAll(
            await _aiSchoolCalendar!.read(
              year,
              offset: args['offset'] as int? ?? 0,
              limit: limit.clamp(1, 24),
            ),
          );
        } else {
          result.addAll(await AiCachedNoticesReader.schoolCalendar(args));
        }
        result['discoverActions'] = {
          'tool': 'huazhu_list_actions',
          'arguments': {'category': 'school_calendar'},
        };
        if (args['year'] case final String year) {
          result['downloads'] = [
            {'kind': 'school_calendar', 'id': year, 'name': '$year 校历'},
          ];
        }
      case 'apps':
        final apps =
            _runtime.freshMobileApplications ??
            await _runtime.mobileApplications.readCached(
              studentId: account.studentId,
            );
        final query = (args['query'] as String? ?? '').trim().toLowerCase();
        final filtered =
            apps
                ?.where(
                  (a) =>
                      query.isEmpty ||
                      '${a.name} ${a.category}'.toLowerCase().contains(query),
                )
                .toList() ??
            [];
        result.addAll({
          'available': apps != null,
          'total': filtered.length,
          'records': [
            for (final app in filtered.take(limit))
              {'id': app.id, 'title': app.name, 'category': app.category},
          ],
        });
      case 'page':
        if (RemoteFeatures.browser) await _refreshCefPlaywrightTabs();
        result['cached']=false;
        final page = _aiControls!.readPage();
        result.addAll({
          if (RemoteFeatures.browser) 'browser': _aiBrowserControls!.status(),
          'accountManagerOpen': _showAccountManager,
          'available': true,
          'visibleTexts': page['texts'],
          'images': page['images'],
          'root': _selected.name,
          'academicPage': _selected == AppTab.academic
              ? _academicPage.name
              : null,
          'smartWorkPage': _showSmartWork ? _smartWorkPage.name : null,
          'enhancementPage': _showEnhancements ? _enhancementPage.name : null,
          'schoolCalendarOpen': _showNoticesCalendar && _noticesCalendarOpen,
        });
      case 'messages':
        result.addAll(_aiMessaging!.readMessages(args));
        final loaded=_mobileMessages.updatedAt!=null || _mobileMessages.messages.isNotEmpty;
        if(!_aiMessaging!.available) break;
        if(loaded){
          result.remove('hint');
          result['available']=true;
          result['state']=_mobileMessages.messages.isEmpty?'empty':'ready';
        }
        result['updatedAt'] = _mobileMessages.updatedAt?.toIso8601String();
        result['records'] = [
          for (final m in _mobileMessages.messages.take(limit))
            {
              'id': m.id,
              'title': m.title,
              'preview': m.preview,
              'sender': m.sender,
              'time': m.signatureTime,
              'read': m.read,
            },
        ];
      case 'diary':
        final entries = await _runtime.calendarNotes.diary.readAll(
          account.studentId,
        );
        if (args['date'] != null) {
          final date = diaryDateKey(_aiDate(args['date'], diary: true));
          result['entry'] = entries[date]?.toJson();
        } else {
          final values = entries.values.toList()
            ..sort((a, b) => b.date.compareTo(a.date));
          result['entries'] = [
            for (final e in values.take(limit))
              {
                'date': e.date,
                'title': e.displayTitle,
                'updatedAt': e.updatedAt.toIso8601String(),
              },
          ];
        }
      default:
        throw const AiToolException('unknown_source', '未找到此数据');
    }
    if (!mounted || _runtime.activeAccount?.studentId != account.studentId) {
      throw const AiToolException('account_changed', '当前账户已变更');
    }
    return result;
  }

  void _registerAiSettings(AiBridge bridge) {
    final sections = SettingsSection.values.where(
      (s) => _desktopShell || s != SettingsSection.aiConnection,
    );
    bridge.registerAction(
      AiSemanticAction(
        id: 'settings.open',
        title: '打开设置页面',
        description: '打开指定分类的设置',
        kind: AiActionKind.openFeature,
        isAvailable: () => mounted && _hasApplicationAccess,
        arguments: [
          AiActionArgument(
            name: 'section',
            title: '设置分类',
            choices: sections.map((s) => s.name).toList(),
          ),
        ],
        invoke: (args) {
          if (args['section'] == SettingsSection.aiConnection.name && !RemoteFeatures.connection) {
            throw const AiToolException('unavailable', '连接服务暂不可用');
          }
          _showSettingsSection(
            sections.where((s) => s.name == args['section']).firstOrNull,
          );
        },
      ),
    );
    for (final d in AiAppSettings.definitions) {
      bridge.registerAction(
        AiSemanticAction(
          id: 'settings.${d.key.toLowerCase()}',
          title: d.title,
          description: d.description,
          kind: AiActionKind.button,
          arguments: [d.argument],
          isAvailable: () => mounted && _hasApplicationAccess,
          invoke: (args) async {
            _aiAttribution?.bindPage(
              features: switch (d.key) {
                'showNoticePreview' => const [
                  'notices',
                  'mobile_session',
                  'authentication',
                ],
                'messagesEnabled' || 'autoConnectMessages' => const [
                  'messages',
                  'mobile_session',
                  'authentication',
                ],
                'offlineMode' => const [
                  'calendar',
                  'notices',
                  'messages',
                  'mobile_session',
                  'authentication',
                ],
                _ => const <String>[],
              },
            );
            final account = _runtime.activeAccount?.studentId;
            final next = AiAppSettings.update(_settings, d.key, args['value']);
            await _settingsStorage.write(next, account);
            if (!mounted || _runtime.activeAccount?.studentId != account) {
              throw const AiToolException('account_changed', '当前账户已变更');
            }
            _setState(() => _accountSettings = next);
            widget.onSettingsChanged(next);
          },
        ),
      );
    }
  }

  void _registerAiLeave(AiBridge bridge) {
    bridge.registerAction(
      AiSemanticAction(
        id: 'leave.prepare',
        title: '填写快速请假',
        description:
            '一次传入快速请假字段。用户要求填写并打开时设 openOfficial=true，直接准备预填申请并在浏览器打开，不先导航本体表单；只编辑草稿时显示快速请假表单。',
        kind: AiActionKind.button,
        isAvailable: () =>
            mounted &&
            _hasApplicationAccess &&
            _runtime.activeAccount?.authMode != AuthMode.jwxt,
        arguments: [
          for (final item in {
            'startDate': '开始日期',
            'startTime': '开始时间',
            'endDate': '结束日期',
            'endTime': '结束时间',
            'reason': '请假事由',
            'destination': '目的地',
            'emergencyContact': '紧急联系人',
            'contact': '联系方式',
            'leaveCampusDate': '离校日期',
            'returnSchoolDate': '返校日期',
          }.entries)
            AiActionArgument(
              name: item.key,
              title: item.value,
              maxLength: item.key == 'reason' ? 2000 : 256,
            ),
          AiActionArgument(
            name: 'leaveType',
            title: '请假类型',
            choices: const ['事假', '病假', '丧假', '其他'],
          ),
          AiActionArgument(
            name: 'approval',
            title: '请假审批',
            choices: const ['请假：一天以内', '请假：一至两天', '请假：两天以上至十四天', '请假：十五天以上'],
          ),
          AiActionArgument(
            name: 'campusStatus',
            title: '是否离校',
            choices: const ['在校', '离校不离昌', '离校离昌'],
          ),
          AiActionArgument(
            name: 'openOfficial',
            title: '打开申请',
            type: AiArgumentType.boolean,
          ),
        ],
        invoke: (a) async {
          final draft = (_aiLeaveDraft ?? QuickLeaveDraft.initial()).copyWith(
            startDate: a['startDate'] as String?,
            startTime: a['startTime'] as String?,
            endDate: a['endDate'] as String?,
            endTime: a['endTime'] as String?,
            reason: a['reason'] as String?,
            destination: a['destination'] as String?,
            emergencyContact: a['emergencyContact'] as String?,
            contact: a['contact'] as String?,
            leaveCampusDate: a['leaveCampusDate'] as String?,
            returnSchoolDate: a['returnSchoolDate'] as String?,
            leaveType: a['leaveType'] as String?,
            approval: a['approval'] as String?,
            campusStatus: a['campusStatus'] as String?,
          );
          if (a['openOfficial'] == true) {
            final error = validateQuickLeaveDraft(draft);
            if (error != null) {
              throw AiToolException('invalid_arguments', error);
            }
          }
          _setState(() {
            _aiLeaveDraft = draft;
            _aiLeaveRevision++;
          });
          if (a['openOfficial'] == true) {
            await _aiAttribution?.reserveNative('smart_work');
            await _openSmartWorkLeave(draft);
          } else {
            _dismissAiPage();
            _openWorkbenchDestination(WorkbenchDestination.enhancements);
            _setState(() => _enhancementPage = EnhancementsPageView.leave);
          }
        },
      ),
    );
  }
}
