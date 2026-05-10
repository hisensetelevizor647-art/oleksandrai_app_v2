class McpConnectorDefinition {
  const McpConnectorDefinition({
    required this.id,
    required this.name,
    required this.endpoint,
    required this.encodedEndpoint,
    required this.authorizationUrl,
    required this.description,
  });

  final String id;
  final String name;
  final String endpoint;
  final String encodedEndpoint;
  final String authorizationUrl;
  final String description;
}

const mcpConnectorDefinitions = <McpConnectorDefinition>[
  McpConnectorDefinition(
    id: 'github_copilot',
    name: 'GitHub Copilot MCP',
    endpoint: 'https://api.githubcopilot.com/mcp',
    encodedEndpoint: 'https%3A%2F%2Fapi.githubcopilot.com%2Fmcp',
    authorizationUrl: 'https://github.com/settings/personal-access-tokens',
    description: 'MCP endpoint for Copilot integration.',
  ),
  McpConnectorDefinition(
    id: 'notion',
    name: 'Notion MCP',
    endpoint: 'https://mcp.notion.com/mcp',
    encodedEndpoint: 'https%3A%2F%2Fmcp.notion.com%2Fmcp',
    authorizationUrl: 'https://www.notion.so/my-integrations',
    description: 'MCP endpoint for Notion workflows.',
  ),
  McpConnectorDefinition(
    id: 'linear',
    name: 'Linear MCP',
    endpoint: 'https://mcp.linear.app/mcp',
    encodedEndpoint: 'https%3A%2F%2Fmcp.linear.app%2Fmcp',
    authorizationUrl: 'https://linear.app/settings/api',
    description: 'MCP endpoint for Linear issues and projects.',
  ),
];

McpConnectorDefinition? findMcpConnectorById(String? id) {
  if (id == null || id.trim().isEmpty) {
    return null;
  }
  for (final connector in mcpConnectorDefinitions) {
    if (connector.id == id.trim()) {
      return connector;
    }
  }
  return null;
}
