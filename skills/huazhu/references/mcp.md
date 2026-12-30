# MCP 接口

## 命令行

同一个 `HuaZhu-MCP.exe` 不带子命令时作为 stdio MCP 连接器；带子命令时执行一次调用并退出，无需额外运行环境。PowerShell 示例：

```powershell
& 'C:/HuaZhu/HuaZhu-MCP.exe' status
& 'C:/HuaZhu/HuaZhu-MCP.exe' actions --args-json '{"category":"academic","limit":10}'
& 'C:/HuaZhu/HuaZhu-MCP.exe' data calendar --args-json '{"date":"2026-10-08"}'
& 'C:/HuaZhu/HuaZhu-MCP.exe' action calendar.date --args-json '{"date":"2026-10-08"}'
& 'C:/HuaZhu/HuaZhu-MCP.exe' call huazhu_analyze_scores --args-json '{"limit":6}'
```

`tools` 获取工具参数定义，`actions` 获取具体动作定义。CLI stdout 输出一份结构化 JSON，不重复打印同内容文本块；退出码 0 为完成，1 为连接/协议错误，2 为业务拒绝，64 为命令参数错误。权限确认由外部 Agent 在调用前处理。浏览器操作直接使用标签 ID，无需前台焦点。不要在网络超时后自动重试动作。

stdio 长连接复用本机 HTTP 连接；应用内置 AI 直接调用相同业务函数，不启动 CLI 子进程。

## 外部连接

电脑版启动时自动提供本机 MCP 服务。手机和电脑的内置聊天直接调用应用业务函数。

优先使用随 skill 附带的 Windows 单文件连接器 `bin/HuaZhu-MCP.exe`。在客户端配置中填写其绝对路径即可；可从电脑版 AI 连接页「复制配置」，首次选择已下载的 exe，或将 exe 放在应用 exe 旁边。运行时无需 Python、Dart、ADB、配对信息或学校认证配置：

```json
{"mcpServers":{"huazhu":{"command":"C:\\HuaZhu\\HuaZhu-MCP.exe"}}}
```

连接器使用标准逐行 JSON stdio，转发 initialize、通知和工具调用，stdout 只输出 JSON-RPC 回应。通知不产生回应；连接失败不自动重试。连接器只允许 loopback URL，禁用代理和重定向，默认超时 40 秒，限制请求 256 KiB、回应 4 MiB。调试其他本机端口时可添加 `args: ["--url", "http://127.0.0.1:41732/mcp"]`。

服务同时兼容本机 Streamable HTTP，端点 `/mcp`。普通 MCP 客户端选择 HTTP/Streamable HTTP 类型，URL 使用 AI 连接页显示的地址。示例配置（字段名称以客户端为准）：

```json
{"mcpServers":{"huazhu":{"type":"http","url":"http://127.0.0.1:41731/mcp"}}}
```

HTTP POST 的 Content-Type 为 `application/json`，Accept 为 `application/json, text/event-stream`。先 `initialize`，再发送无 id 的 `notifications/initialized`。支持协议 `2025-03-26`、`2025-06-18`、`2025-11-25`，之后携带协商出的 `MCP-Protocol-Version`。服务直接返回 JSON，无会话 ID；通知返回 HTTP 202。GET/DELETE 返回 405。

| 工具 | 参数 | 返回 |
| --- | --- | --- |
| list_skills / read_skill | 按 query 查找，再传 skillId | 技能目录、操作说明 |
| huazhu_get_app_images | noticeId 或 imageIds | 通知或当前页面图片 |
| huazhu_analyze_scores | 按工具定义筛选 | 成绩统计和比较 |
| huazhu_playwright_browser | action、目标 tabId 和操作所需参数 | 标签、页面内容、控件和截图 |
| huazhu_physics_catalog / huazhu_get_physics_schema / huazhu_calculate_physics | 查目录后传 experimentId，计算时附 data | 实验、字段和计算结果 |
| `huazhu_get_status` | `{}` | 账户和成绩可用状态、更新时间、演示状态、执行中状态 |
| `huazhu_get_scores` | 可选 `year`、`term`、`course`、`offset`、`limit`、`includeDetails` | 课程成绩、GPA 汇总、`total` 和 `nextOffset` |
| `huazhu_list_actions` | 可选 `query`、`category`、`offset`、`limit` | 分页 `actions`、`categories`、`total`、`nextOffset` |
| `huazhu_get_settings` | `{}` | `available`、父级提供的设置值与选项/schema |
| `huazhu_get_data` | `source`；可选 `date`、`term`、`limit` | 应用已有数据或日记文件 |
| `huazhu_invoke_action` | `actionId`，可选 `arguments` 对象 | 成功为 `status: completed`；执行失败为 `isError: true` |

`limit` 默认 100，范围 1–200；`offset` 从 0 开始。`course` 按课程名或代码部分匹配；`term` 为空或 `all` 返回全部学期。汇总覆盖所有匹配记录，分页仅作用于记录列表。`pageGpa` 是学校成绩页面的整体 GPA，筛选后的 GPA 为 `summary.gpa`。

`year` 为整数，匹配真实 `term` 中出现的独立四位年份，和 `term`/`course` 取交集；例如学年 `2025-2026-1` 同时含 2025 和 2026。不推算学期所属公历月份，没有匹配时返回空记录。

动作发现默认 20 项，最多 50 项。按返回的 nextOffset 继续。数据源及各自支持的参数以 tools/list 为准。部分查询会按需访问学校服务，检查返回的缓存、同步和分页信息。

执行结果同时包含 `structuredContent` 和内容相同的文本 JSON。业务错误代码包括 `no_active_account`、`scores_not_ready`、`invalid_arguments`、`unknown_action`、`action_unavailable`、`action_busy`、`operation_timeout`、`operation_failed`。发生账户切换时再次读取数据。

使用当前客户端允许的功能，按实际返回的权限和额度状态处理。拒绝或取消后停止相关操作。

以下 Python 脚本仅用于已经具备 Python 3.10+ 的开发/测试环境，不是用户前置步骤。`--url`、`--timeout` 放在子命令之前：

```sh
python scripts/huazhu_mcp.py --url http://127.0.0.1:41731/mcp --timeout 40 tools
python scripts/huazhu_mcp.py scores --course 数学 --offset 0 --limit 50
python scripts/huazhu_mcp.py invoke calendar.date --arguments-file action.json
```

脚本仅连接 loopback 地址，禁用代理及重定向，不自动重试动作。它在每次调用时完成 initialize 和 initialized 通知，不需要学校认证配置。

外部连接不提供手机版 ADB 转发或局域网配对路径。手机用户在应用内置聊天中使用相同的业务能力。
