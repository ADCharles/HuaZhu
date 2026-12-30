enum AuthenticationLegalBlockType { paragraph, list, table }

class AuthenticationLegalBlock {
  const AuthenticationLegalBlock.paragraph(this.text)
    : type = AuthenticationLegalBlockType.paragraph,
      items = const <String>[],
      columns = const <String>[],
      rows = const <List<String>>[];

  const AuthenticationLegalBlock.list(this.items)
    : type = AuthenticationLegalBlockType.list,
      text = '',
      columns = const <String>[],
      rows = const <List<String>>[];

  const AuthenticationLegalBlock.table({
    required this.columns,
    required this.rows,
  }) : type = AuthenticationLegalBlockType.table,
       text = '',
       items = const <String>[];

  final AuthenticationLegalBlockType type;
  final String text;
  final List<String> items;
  final List<String> columns;
  final List<List<String>> rows;
}

class AuthenticationLegalSection {
  const AuthenticationLegalSection({required this.title, required this.blocks});

  final String title;
  final List<AuthenticationLegalBlock> blocks;
}

class AuthenticationLegalDocument {
  const AuthenticationLegalDocument({
    required this.title,
    required this.subtitle,
    required this.lead,
    required this.sections,
  });

  final String title;
  final String subtitle;
  final String lead;
  final List<AuthenticationLegalSection> sections;
}

const authenticationLegalDocuments = <String, AuthenticationLegalDocument>{
  'terms': AuthenticationLegalDocument(
    title: '用户协议',
    subtitle: '生效日期：2026年8月13日 · v.3.0.1\n更新日期：2026年12月13日 · v.4.2.0',
    lead: '请在使用华助前仔细阅读本协议。安装、打开或继续使用本应用，即表示你已阅读并同意本协议；如不同意，请停止使用并卸载本应用。',
    sections: <AuthenticationLegalSection>[
      AuthenticationLegalSection(
        title: '1. 协议主体与适用范围',
        blocks: <AuthenticationLegalBlock>[
          AuthenticationLegalBlock.paragraph(
            '华助（HuaZhu，以下简称“本应用”）由阿东Charles开发和维护。本协议适用于你对本应用及其本地功能的安装、登录、使用、更新和反馈。',
          ),
          AuthenticationLegalBlock.paragraph(
            '本应用为第三方信息展示与辅助分析软件，由开发者独立运营，不属于学校官方软件。本应用提及学校名称，仅为说明服务来源和适用范围。开发者未使用学校名称、校徽或其他指向学校的文字、图像标识在网络平台开设账号、发布信息或开展经营活动。',
          ),
          AuthenticationLegalBlock.paragraph(
            '本应用仅对学校系统前端已提供的信息优化展示，并在本地对部分数据进行分析。访问权限均来源于学校系统授予使用者本人学生账号的权限。使用本应用即表示你已知悉其第三方性质及上述权限范围。',
          ),
          AuthenticationLegalBlock.paragraph(
            '本应用是面向华东交通大学校园服务的本地应用，并非华东交通大学、智慧交大、智慧学工、教务系统或任何校内应用的官方客户端、代理人或授权代表。学校官方系统及相关校内应用由各自运营方独立提供和管理。',
          ),
          AuthenticationLegalBlock.paragraph(
            '你使用本应用访问学校官方服务时，还应同时遵守相应学校系统、校内应用及浏览器平台的用户协议、隐私政策、管理规定和适用法律。本协议不替代、不修改任何官方规则。',
          ),
        ],
      ),
      AuthenticationLegalSection(
        title: '2. 服务内容与使用方式',
        blocks: <AuthenticationLegalBlock>[
          AuthenticationLegalBlock.paragraph(
            '本应用在你的设备本机提供校园数据展示、学习安排整理、官方页面跳转、登录会话维护、通知与校历查看及其他辅助功能。具体可用功能以当前版本实际提供的界面和学校官方系统可返回的数据为准。',
          ),
          AuthenticationLegalBlock.paragraph(
            '本应用仅在你主动操作、已开启的自动获取选项或维持已登录会话所必需的范围内，直接请求华东交通大学及相应校内服务的官方页面或接口。开发者不运营数据中转、代理、分析、广告、统计或推送服务器。',
          ),
          AuthenticationLegalBlock.paragraph(
            '学校可能随时调整页面、接口、字段、验证码、登录策略、访问频率或权限规则。本应用可以基于实际情况更新、调整、暂停或下线部分功能，但不承诺所有功能在任何时间、任何账号或任何网络环境下持续可用。',
          ),
        ],
      ),
      AuthenticationLegalSection(
        title: '3. 账号、凭据与设备安全',
        blocks: <AuthenticationLegalBlock>[
          AuthenticationLegalBlock.paragraph(
            '你应当使用本人合法持有、或已获得充分授权的学校账号。学号、密码、验证码、会话票据和其他身份验证信息均属于敏感凭据。',
          ),
          AuthenticationLegalBlock.paragraph(
            '当你选择保存登录信息时，本应用会将凭据以加密形式保存在本机，用于你已开启的自动登录、会话恢复和账号切换功能。凭据不会上传至开发者服务器。你可以在“设置 → 账号管理”删除账户，或使用“退出所有账号”清除全部账户、相关凭据、缓存和会话。',
          ),
          AuthenticationLegalBlock.paragraph(
            '你应负责保护设备、系统登录状态。因设备遗失、系统被入侵、浏览器同步配置、密码泄露、共享设备使用导致的风险，应由你依照适用法律和实际情况自行处理。',
          ),
        ],
      ),
      AuthenticationLegalSection(
        title: '4. 官方服务与数据来源',
        blocks: <AuthenticationLegalBlock>[
          AuthenticationLegalBlock.paragraph(
            '本应用调用的登录、数据读取和页面跳转链路均以学校官方网页、官方移动端实际使用的服务或用户主动打开的校内应用为来源，仅用于实现校园信息的本地展示和操作便利，不用于滥用、攻击、绕过权限、破坏服务或规避学校安全控制。',
          ),
          AuthenticationLegalBlock.paragraph(
            '本应用展示的成绩、课程、通知、学工信息、消息、校历及其他内容均来自你有权访问的官方服务或本机已保存数据。显示内容可能受缓存、网络、会话状态、学校服务器延迟、账号权限和字段变化影响；学校官方页面、官方应用及正式业务记录始终是最终依据。',
          ),
          AuthenticationLegalBlock.paragraph(
            '本应用不保证展示内容百分之百完整、准确或及时。例如，学校官方业务记录中已有的处分、奖助、学籍、成绩或其他事项，可能因对应官方系统尚未录入智慧学工、接口未返回、账号权限范围不同、数据同步延迟、页面字段变化或本地缓存尚未更新，而暂未在本应用中显示；这不表示该官方业务记录不存在或发生变化。涉及任何重要事项，请以学校官方系统、正式通知和业务记录为准。',
          ),
          AuthenticationLegalBlock.paragraph(
            '本应用不会向学校承诺、代替或影响任何教务、学工、宿舍、资助、奖惩、请假、缴费、门禁或其他业务决定。涉及学籍、成绩、缴费、申报、请假、选课等重要事项时，请以学校官方系统中的提交结果和通知为准。',
          ),
        ],
      ),
      AuthenticationLegalSection(
        title: '5. 使用规范',
        blocks: <AuthenticationLegalBlock>[
          AuthenticationLegalBlock.paragraph(
            '你同意仅将本应用用于合法、正当的个人学习和校园服务用途，并遵守学校的账号管理、网络使用、信息安全和业务办理规则。',
          ),
          AuthenticationLegalBlock.list(<String>[
            '使用非本人账号前，应取得账号持有人的明确授权，并仅在授权范围内使用。',
            '不得利用本应用实施批量抓取、异常高频请求、扫描探测、绕过验证码或权限校验、伪造身份、干扰学校服务、传播恶意代码或其他可能影响系统安全与稳定的行为。',
            '不得将本应用及其读取到的内容用于违法违规、侵害他人隐私、商业售卖、引流推广、歧视、骚扰、诽谤或其他不当用途。',
            '不得删除、规避或破坏本应用中的安全限制、版权标识、开源许可声明或学校官方服务的访问限制。',
            '不得将学校官方数据、他人个人信息、账号凭据公开传播，除非已取得相应主体的合法授权。',
          ]),
        ],
      ),
      AuthenticationLegalSection(
        title: '6. 用户本地内容与第三方页面',
        blocks: <AuthenticationLegalBlock>[
          AuthenticationLegalBlock.paragraph(
            '你在本应用中填写的每日留言、学习规划、请假模板、计算数据和设置等内容默认仅保存在本机。你应确保该等内容不违反法律法规、学校规定或第三方权利；相关内容的合法性、准确性和后果由你自行负责。',
          ),
          AuthenticationLegalBlock.paragraph(
            '部分功能会在你的主动操作下打开学校官方页面或其他校内应用运营方的页面，例如企业邮箱、后勤服务、联合认证页面等。该等页面由对应运营方独立提供，其账号、Cookie、输入内容、隐私处理和服务规则以该页面公示的协议和政策为准。',
          ),
        ],
      ),
      AuthenticationLegalSection(
        title: '7. 知识产权与开源组件',
        blocks: <AuthenticationLegalBlock>[
          AuthenticationLegalBlock.paragraph(
            '本应用的软件界面、代码、文案、图标组合和其他受保护内容的权利归相应权利人所有。学校名称、校徽、系统名称、课程资料、通知内容及其他官方素材的权利归学校或原权利人所有；本应用不因展示或跳转而取得其权利。',
          ),
          AuthenticationLegalBlock.paragraph(
            '本应用使用的第三方开源组件及其许可证信息，以“设置 → 关于 → 开源软件声明”为准。你应遵守相应开源许可证和适用法律，不得据此主张超出许可证范围的权利。',
          ),
        ],
      ),
      AuthenticationLegalSection(
        title: '8. 服务变更、中断与风险提示',
        blocks: <AuthenticationLegalBlock>[
          AuthenticationLegalBlock.paragraph(
            '因学校系统维护、服务器异常、网络波动、验证码或风控、账号被顶下线、浏览器升级、第三方服务调整、不可抗力或其他非开发者可控制原因，部分功能可能出现延迟、失败、数据不完整、会话失效或暂时不可用。',
          ),
          AuthenticationLegalBlock.paragraph(
            '在适用法律允许的范围内，本应用按“现状”和“可用状态”提供。开发者会尽力修复已确认的问题，但不对学校官方服务的连续性、准确性、兼容性、及时性或特定结果作出保证。请在重要操作前后自行核验官方结果并妥善保存必要资料。',
          ),
        ],
      ),
      AuthenticationLegalSection(
        title: '9. 反馈、投诉与下架请求',
        blocks: <AuthenticationLegalBlock>[
          AuthenticationLegalBlock.paragraph(
            '如你发现功能错误、隐私问题、权利争议或安全风险，可通过 contact@dev.DongCharles.com 联系作者。为便于核查，请提供必要的脱敏说明、复现步骤或权利证明。',
          ),
          AuthenticationLegalBlock.paragraph(
            '学校服务运营者、接口权利人、著作权人、商标权人或其他相关权利主体如认为本应用的功能、文案、链接或接入方式需要修正、限制、停止或下架，可通过上述渠道提出说明。开发者将在核验后依法并结合实际情况处理。',
          ),
        ],
      ),
      AuthenticationLegalSection(
        title: '10. 协议更新、法律适用与争议处理',
        blocks: <AuthenticationLegalBlock>[
          AuthenticationLegalBlock.paragraph(
            '本协议可能因功能、法律、学校服务规则或安全要求变化而更新。更新后的文本将在本应用中展示，并自公布或标明的生效日期起适用；若你在更新后继续使用本应用，视为接受更新后的文本。',
          ),
          AuthenticationLegalBlock.paragraph(
            '本协议的订立、效力、解释、履行及争议解决适用中华人民共和国现行有效法律。发生争议时，双方应先友好协商。',
          ),
          AuthenticationLegalBlock.paragraph(
            '如本协议的任何条款被认定为无效或不可执行，不影响其余条款的效力。未行使或迟延行使本协议项下权利，不构成对该权利的放弃。',
          ),
        ],
      ),
    ],
  ),
  'privacy': AuthenticationLegalDocument(
    title: '隐私政策',
    subtitle: '生效日期：2026年8月13日 · v.3.0.1\n更新日期：2026年12月13日 · v.4.2.0',
    lead: '本政策说明华助在本机如何处理校园数据、为何需要浏览器权限，以及你如何管理本机数据。',
    sections: <AuthenticationLegalSection>[
      AuthenticationLegalSection(
        title: '1. 我们的处理原则',
        blocks: <AuthenticationLegalBlock>[
          AuthenticationLegalBlock.paragraph(
            '本应用不单独向开发者收集个人信息，也不建立开发者账号、云端资料库、行为画像、广告标识、崩溃报告或分析统计服务。你向学校官方系统提交的信息，以及学校官方系统返回的信息，均由相应官方系统按照其自身的用户协议和隐私政策处理。',
          ),
          AuthenticationLegalBlock.paragraph(
            '为了在本应用中完成你选择的功能，本应用会在本机读取、转换、展示、缓存或删除必要数据。这属于本地处理，并不等同于向开发者收集或上传信息。涉及网络请求时，数据在你的设备与华东交通大学官方系统或你主动打开的相应校园服务页面之间直接传输，不经过开发者服务器。',
          ),
          AuthenticationLegalBlock.paragraph(
            '本应用只处理实现功能所需的最小范围信息。未启用或未使用的功能不会因为本应用而额外请求对应业务数据。本应用在适用范围内遵循《中华人民共和国个人信息保护法》《中华人民共和国网络安全法》《中华人民共和国数据安全法》《中华人民共和国民法典》及其他现行有效法律法规的相关要求；学校官方系统对其自行收集信息的处理规则，以其公示文本为准。',
          ),
        ],
      ),
      AuthenticationLegalSection(
        title: '2. 本机处理的信息、用途与来源',
        blocks: <AuthenticationLegalBlock>[
          AuthenticationLegalBlock.table(
            columns: <String>['信息类别', '来源', '本机处理目的'],
            rows: <List<String>>[
              <String>[
                '账号与认证信息',
                '你在登录界面输入，或由学校官方认证页面返回',
                '向学校官方认证系统直接提交登录请求、建立或恢复本人会话；选择保存时以加密形式保存在本机。',
              ],
              <String>[
                '会话 Cookie、令牌和票据',
                '学校官方系统返回',
                '维持登录状态、账号隔离、自动恢复会话和安全退出；不会发送给开发者。',
              ],
              <String>[
                '教务与学工业务数据',
                '你有权访问的学校官方系统',
                '在本机展示成绩、课表、考试、通知、校历、学籍、学工信息和其他已启用功能的数据，并支持离线查看。',
              ],
              <String>[
                '消息与通知内容',
                '学校官方消息或通知服务',
                '在本机展示通知、图片、附件和消息预览；仅在对应功能被打开或刷新时读取。',
              ],
              <String>[
                '本地设置与用户输入',
                '你在本应用中主动填写或选择',
                '保存界面偏好、日历来源、每日留言、学习规划、请假模板、计算数据和其他本地功能状态。',
              ],
            ],
          ),
          AuthenticationLegalBlock.paragraph(
            '不同账号、登录系统和已授权的学校服务可见的数据范围不同。本应用不保证会处理上述所有类别，也不会因某类数据可被学校系统返回而自动公开、共享或上传该数据。',
          ),
        ],
      ),
      AuthenticationLegalSection(
        title: '3. 本地存储、加密与保存期限',
        blocks: <AuthenticationLegalBlock>[
          AuthenticationLegalBlock.paragraph(
            '本应用使用本机存储保存必要的设置、缓存、会话状态和账户信息。保存位置位于你的设备本地，不会同步到开发者服务器。',
          ),
          AuthenticationLegalBlock.paragraph(
            '当你选择保存账号密码时，本应用使用本机生成和保存的加密密钥对凭据进行加密存放。登录令牌、会话状态和部分缓存按其用途保留在本机。任何本地安全措施都不能替代你对设备和系统账户的保护。',
          ),
          AuthenticationLegalBlock.paragraph(
            '本机数据通常保留至你清除缓存、删除账户、退出所有账号、卸载本应用或自行删除导出文件为止。删除本应用内的数据不会自动删除你已下载到本机其他位置的文件。',
          ),
        ],
      ),
      AuthenticationLegalSection(
        title: '4. Cookie 与本地数据',
        blocks: <AuthenticationLegalBlock>[
          AuthenticationLegalBlock.paragraph(
            '本应用使用学校官方域名下的 Cookie、会话票据和同类技术，仅用于维持官方登录状态、验证当前账号、避免账号串用以及在你退出账号时清理相关会话。不会将这些 Cookie 或票据上传至开发者服务器。',
          ),
          AuthenticationLegalBlock.table(
            columns: <String>['数据类型', '用途', '处理边界'],
            rows: <List<String>>[
              <String>['本地存储', '保存本地设置、缓存、加密凭据和账号状态', '仅保存在本机，不作为开发者云端数据存储。'],
              <String>[
                '登录会话',
                '建立、读取、校验和清理学校官方服务会话',
                '仅处理本应用已声明的学校或相关校园服务域名中的必要会话。',
              ],
              <String>[
                '退出清理',
                '在退出账号或切换账号时清理相关学校站点数据',
                '仅针对相应学校服务来源执行，避免旧账号残留。',
              ],
              <String>[
                '页面兼容辅助',
                '在已声明的官方页面中完成兼容、预填或会话辅助操作',
                '不读取或改动任意无关网站，不用于广告、跟踪或远程控制。',
              ],
              <String>['本地内容解析', '在本机解析学校页面或文件的结构化内容', '只用于本地解析，不打开数据上传通道。'],
              <String>[
                '网站访问权限',
                '连接华东交通大学官方系统及你主动打开的校内服务页面',
                '请求直接发往对应服务，不经过开发者服务器。',
              ],
            ],
          ),
          AuthenticationLegalBlock.paragraph(
            '你可以卸载本应用，或在设置中清除本地账户、缓存和会话。关闭或删除必要数据可能导致对应功能无法正常使用。',
          ),
        ],
      ),
      AuthenticationLegalSection(
        title: '5. 共享、转让、公开披露与第三方服务',
        blocks: <AuthenticationLegalBlock>[
          AuthenticationLegalBlock.paragraph(
            '本应用不会向开发者、广告商、数据经纪商、统计服务商或其他非官方中转服务器出售、出租、交换、共享、转让或公开披露你的个人信息。不存在开发者侧的个人信息数据库可供查询或导出。',
          ),
          AuthenticationLegalBlock.paragraph(
            '你主动使用学校官方服务时，本应用会按该服务的正常工作方式直接与其官方域名通信。你主动打开的联合认证、企业邮箱或其他校内应用页面可能由对应服务运营方独立处理信息；请在进入后查看该页面公示的用户协议和隐私政策。',
          ),
          AuthenticationLegalBlock.paragraph(
            '除非法律法规、司法机关、行政机关的强制性要求另有规定，或你自行主动向他人提供信息，本应用不会以开发者名义向任何主体披露你的个人信息。',
          ),
        ],
      ),
      AuthenticationLegalSection(
        title: '6. 安全措施与风险提示',
        blocks: <AuthenticationLegalBlock>[
          AuthenticationLegalBlock.paragraph(
            '本应用采用本地最小化处理、凭据加密、账号隔离、会话校验和退出清理等措施，尽量降低账号串用和信息泄露风险。学校官方服务的传输与存储安全由相应服务运营方负责。',
          ),
          AuthenticationLegalBlock.paragraph(
            '互联网环境和终端设备均存在固有风险。请使用受信任的设备，及时更新系统，不在公共设备保存密码。',
          ),
          AuthenticationLegalBlock.paragraph(
            '如发现疑似账号异常、凭据泄露或未授权访问，请立即在学校官方系统修改密码、退出相关会话，并根据需要清除本应用账户与本地数据。',
          ),
        ],
      ),
      AuthenticationLegalSection(
        title: '7. 你的权利与管理方式',
        blocks: <AuthenticationLegalBlock>[
          AuthenticationLegalBlock.list(<String>[
            '你可以在“设置 → 账号管理”查看、切换或删除本应用保存的账户。',
            '你可以在“设置 → 数据管理”清除当前账户缓存，或在“退出所有账号”中清除全部账户、凭据、缓存和会话。',
            '你可以导出成绩，并自行保管或删除已导出的文件。',
            '你可以卸载本应用，或清除其本地存储数据。',
            '对于学校官方系统保存的个人信息、更正、删除、投诉或账号问题，请向华东交通大学相应官方服务运营方行使权利。',
          ]),
        ],
      ),
      AuthenticationLegalSection(
        title: '8. 政策更新与联系我们',
        blocks: <AuthenticationLegalBlock>[
          AuthenticationLegalBlock.paragraph(
            '本政策可能随功能、浏览器权限、法律法规或学校服务变化而更新。更新后的文本会在“设置 → 关于”中展示，并自公布或标明的生效日期起适用。',
          ),
          AuthenticationLegalBlock.paragraph(
            '如对本政策、本机数据处理、权限使用、投诉或下架事宜有疑问，可联系 contact@dev.DongCharles.com。联系时请说明问题并仅提供必要的脱敏信息。',
          ),
        ],
      ),
    ],
  ),
};

AuthenticationLegalDocument get appInformationList {
  final privacy = authenticationLegalDocuments['privacy']!;
  final table = privacy.sections.expand((section) => section.blocks)
      .firstWhere((block) => block.type == AuthenticationLegalBlockType.table);
  return AuthenticationLegalDocument(
    title: '个人信息收集清单',
    subtitle: privacy.subtitle,
    lead: '各项信息的处理范围取决于你使用的功能和授予的权限。',
    sections: [
      AuthenticationLegalSection(title: '信息来源及用途', blocks: [table]),
    ],
  );
}
