#!/usr/bin/env python3
"""Small Streamable HTTP MCP client using only Python's standard library."""

import argparse
import json
import math
import os
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path


PROTOCOLS = ("2025-11-25", "2025-06-18", "2025-03-26")
DEFAULT_URL = "http://127.0.0.1:41741/mcp"


class McpError(Exception):
    pass


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def validate_url(url):
    try:
        parsed = urllib.parse.urlsplit(url)
        valid = (
            parsed.scheme == "http"
            and parsed.hostname in ("127.0.0.1", "localhost", "::1")
            and parsed.port is not None
            and 1 <= parsed.port <= 65535
            and parsed.path == "/mcp"
            and not parsed.query
            and not parsed.fragment
            and parsed.username is None
            and parsed.password is None
        )
    except ValueError:
        valid = False
    if not valid:
        raise McpError("请使用 AI 连接页显示的本机 HTTP MCP 地址")
    return url


class McpClient:
    def __init__(self, url=DEFAULT_URL, timeout=40):
        self.url = validate_url(url)
        if not math.isfinite(timeout) or timeout <= 0:
            raise McpError("请求超时必须为有限正数")
        self.timeout = timeout
        self.sequence = 0
        self.protocol = None
        self.session = None
        self.opener = urllib.request.build_opener(
            urllib.request.ProxyHandler({}), _NoRedirect()
        )

    def _post(self, method, params=None, notification=False):
        payload = {"jsonrpc": "2.0", "method": method}
        if params is not None:
            payload["params"] = params
        if not notification:
            self.sequence += 1
            payload["id"] = self.sequence
        headers = {
            "Content-Type": "application/json",
            "Accept": "application/json, text/event-stream",
        }
        if self.protocol:
            headers["MCP-Protocol-Version"] = self.protocol
        if self.session:
            headers["Mcp-Session-Id"] = self.session
        request = urllib.request.Request(
            self.url, data=json.dumps(payload, ensure_ascii=False).encode("utf-8"),
            headers=headers, method="POST",
        )
        try:
            with self.opener.open(request, timeout=self.timeout) as response:
                if notification:
                    if response.status not in (200, 202, 204):
                        raise McpError("MCP 通知未被接受")
                    return None
                if response.status != 200:
                    raise McpError("MCP 请求未被接受")
                if method == "initialize":
                    self.session = response.headers.get("Mcp-Session-Id")
                content_type = response.headers.get_content_type()
                if content_type == "text/event-stream":
                    decoded = self._read_sse(response, payload["id"])
                elif content_type == "application/json":
                    body = response.read(8 * 1024 * 1024 + 1)
                    if len(body) > 8 * 1024 * 1024:
                        raise McpError("MCP 响应过大，请减小查询范围")
                    decoded = json.loads(body.decode("utf-8"))
                else:
                    raise McpError("MCP 响应格式不支持")
        except urllib.error.HTTPError as error:
            raise McpError(f"MCP 服务返回 HTTP {error.code}") from None
        except (urllib.error.URLError, TimeoutError, OSError):
            raise McpError("无法连接 AI 服务，请确认华助正在本机运行") from None
        except (ValueError, UnicodeError):
            raise McpError("MCP 服务返回了无效数据") from None
        if (not isinstance(decoded, dict) or decoded.get("jsonrpc") != "2.0"
                or decoded.get("id") != payload["id"]):
            raise McpError("MCP 响应与请求不匹配")
        if "error" in decoded:
            error = decoded["error"]
            code = error.get("code", "") if isinstance(error, dict) else ""
            raise McpError(f"MCP 协议错误 {code}")
        if "result" not in decoded:
            raise McpError("MCP 响应缺少 result")
        return decoded["result"]

    @staticmethod
    def _read_sse(response, request_id):
        lines = []
        size = 0
        for raw in response:
            size += len(raw)
            if size > 8 * 1024 * 1024:
                raise McpError("MCP 响应过大")
            line = raw.decode("utf-8").rstrip("\r\n")
            if line.startswith("data:"):
                lines.append(line[5:].lstrip(" "))
            elif not line and lines:
                event = json.loads("\n".join(lines))
                lines = []
                if isinstance(event, dict) and event.get("id") == request_id:
                    return event
        raise McpError("MCP 事件流中没有对应的响应")

    def initialize(self):
        result = self._post("initialize", {
            "protocolVersion": PROTOCOLS[0],
            "capabilities": {},
            "clientInfo": {"name": "huazhu-skill", "version": "1.0.0"},
        })
        if not isinstance(result, dict) or result.get("protocolVersion") not in PROTOCOLS:
            raise McpError("MCP 服务协商的协议版本不支持")
        self.protocol = result["protocolVersion"]
        self._post("notifications/initialized", notification=True)
        return result

    def list_tools(self):
        return self._post("tools/list", {})

    def call_tool(self, name, arguments=None):
        result = self._post("tools/call", {"name": name, "arguments": arguments or {}})
        if not isinstance(result, dict):
            raise McpError("MCP 工具结果格式不正确")
        data = result.get("structuredContent")
        if data is None:
            content = result.get("content", [])
            if not isinstance(content, list):
                raise McpError("MCP 工具内容格式不正确")
            for item in content:
                if isinstance(item, dict) and item.get("type") == "text":
                    try:
                        data = json.loads(item["text"])
                    except (ValueError, KeyError):
                        raise McpError("MCP 工具内容格式不正确") from None
                    break
        if result.get("isError"):
            if isinstance(data, dict):
                raise McpError(f"{data.get('code', 'tool_error')}: {data.get('message', '操作失败')}")
            raise McpError("MCP 工具执行失败")
        if data is None:
            raise McpError("MCP 工具没有返回数据")
        return data


def parser():
    result = argparse.ArgumentParser(description="连接 HuaZhu 的本机 AI 服务")
    result.add_argument("--url", default=os.environ.get("HUAZHU_MCP_URL", os.environ.get("ECJTU_MCP_URL", DEFAULT_URL)))
    result.add_argument("--timeout", type=float, default=40)
    commands = result.add_subparsers(dest="command", required=True)
    commands.add_parser("tools", help="列出 MCP 工具")
    commands.add_parser("status", help="查询当前状态")
    commands.add_parser("settings", help="查询可调整设置及选项")
    actions = commands.add_parser("actions", help="按需发现应用动作")
    actions.add_argument("--query")
    actions.add_argument("--category")
    actions.add_argument("--offset", type=int, default=0)
    actions.add_argument("--limit", type=int, default=20)
    scores = commands.add_parser("scores", help="查询当前账户成绩")
    scores.add_argument("--term")
    scores.add_argument("--year", type=int)
    scores.add_argument("--course")
    scores.add_argument("--offset", type=int, default=0)
    scores.add_argument("--limit", type=int, default=100)
    scores.add_argument("--details", action="store_true")
    data = commands.add_parser("data", help="读取应用已有数据")
    data.add_argument("source", choices=("calendar", "schedule", "curriculum", "smart_work", "messages", "diary"))
    data.add_argument("--date")
    data.add_argument("--term")
    data.add_argument("--limit", type=int, default=20)
    invoke = commands.add_parser("invoke", help="调用应用动作")
    invoke.add_argument("action_id")
    group = invoke.add_mutually_exclusive_group()
    group.add_argument("--arguments", default=None)
    group.add_argument("--arguments-file", type=Path)
    return result


def main(argv=None):
    args = parser().parse_args(argv)
    try:
        if args.command == "invoke":
            try:
                raw = (args.arguments_file.read_text(encoding="utf-8-sig")
                       if args.arguments_file else args.arguments or "{}")
                action_args = json.loads(raw)
            except (OSError, ValueError):
                raise McpError("动作参数必须是可读取的 JSON 对象") from None
            if not isinstance(action_args, dict):
                raise McpError("动作参数必须是 JSON 对象")
        if args.command == "scores" and (args.offset < 0 or not 1 <= args.limit <= 200):
            raise McpError("offset 必须非负，limit 必须为 1–200")
        if args.command == "actions" and (args.offset < 0 or not 1 <= args.limit <= 50):
            raise McpError("offset 必须非负，limit 必须为 1–50")
        if args.command == "data" and not 1 <= args.limit <= 100:
            raise McpError("limit 必须为 1–100")
        client = McpClient(args.url, args.timeout)
        client.initialize()
        if args.command == "tools":
            result = client.list_tools()
        elif args.command == "invoke":
            result = client.call_tool("huazhu_invoke_action", {
                "actionId": args.action_id, "arguments": action_args,
            })
        elif args.command == "scores":
            arguments = {"offset": args.offset, "limit": args.limit,
                         "includeDetails": args.details}
            if args.term is not None:
                arguments["term"] = args.term
            if args.year is not None:
                arguments["year"] = args.year
            if args.course is not None:
                arguments["course"] = args.course
            result = client.call_tool("huazhu_get_scores", arguments)
        elif args.command == "actions":
            arguments = {"offset": args.offset, "limit": args.limit}
            if args.query is not None:
                arguments["query"] = args.query
            if args.category is not None:
                arguments["category"] = args.category
            result = client.call_tool("huazhu_list_actions", arguments)
        elif args.command == "data":
            arguments = {"source": args.source, "limit": args.limit}
            if args.date is not None:
                arguments["date"] = args.date
            if args.term is not None:
                arguments["term"] = args.term
            result = client.call_tool("huazhu_get_data", arguments)
        else:
            result = client.call_tool({"status": "huazhu_get_status",
                                       "settings": "huazhu_get_settings"}[args.command])
        print(json.dumps(result, ensure_ascii=False, indent=2))
        return 0
    except McpError as error:
        print(str(error), file=sys.stderr)
        return 1


if __name__ == "__main__":
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
        sys.stderr.reconfigure(encoding="utf-8")
    sys.exit(main())
