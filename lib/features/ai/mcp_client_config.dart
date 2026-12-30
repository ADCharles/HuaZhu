import 'dart:convert';

const mcpServerName = 'huazhu';
const defaultMcpPort = 41741;
const defaultMcpUrl = 'http://127.0.0.1:$defaultMcpPort/mcp';

String mcpClientConfiguration(String executable, Uri? endpoint) =>
    const JsonEncoder.withIndent('  ').convert({
      'mcpServers': {
        mcpServerName: {
          'command': executable,
          if (endpoint != null && endpoint.toString() != defaultMcpUrl)
            'args': ['--url', endpoint.toString()],
        },
      },
    });
