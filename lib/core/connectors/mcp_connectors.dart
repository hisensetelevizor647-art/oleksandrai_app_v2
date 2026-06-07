import 'dart:convert';

import 'package:flutter/cupertino.dart';

enum McpConnectorCategory {
  engineeringCloud,
  designMedia,
  workCollaboration,
  businessOps,
  peopleRisk,
}

extension McpConnectorCategoryX on McpConnectorCategory {
  String get label {
    switch (this) {
      case McpConnectorCategory.engineeringCloud:
        return 'Engineering & Cloud';
      case McpConnectorCategory.designMedia:
        return 'Design & Media';
      case McpConnectorCategory.workCollaboration:
        return 'Work & Collaboration';
      case McpConnectorCategory.businessOps:
        return 'Business & Operations';
      case McpConnectorCategory.peopleRisk:
        return 'People & Risk';
    }
  }

  IconData get icon {
    switch (this) {
      case McpConnectorCategory.engineeringCloud:
        return CupertinoIcons.cloud;
      case McpConnectorCategory.designMedia:
        return CupertinoIcons.paintbrush;
      case McpConnectorCategory.workCollaboration:
        return CupertinoIcons.person_2;
      case McpConnectorCategory.businessOps:
        return CupertinoIcons.briefcase;
      case McpConnectorCategory.peopleRisk:
        return CupertinoIcons.shield;
    }
  }
}

class McpConnectorDefinition {
  const McpConnectorDefinition({
    required this.id,
    required this.name,
    required this.endpoint,
    required this.authorizationUrl,
    required this.description,
    required this.category,
    required this.icon,
    this.brandAsset,
  });

  final String id;
  final String name;
  final String endpoint;
  final String authorizationUrl;
  final String description;
  final McpConnectorCategory category;
  final IconData icon;
  final String? brandAsset;
}

const String mcpOAuthRedirectBase = 'oleksandrai://oauth/callback';

String connectorRedirectUri(String connectorId) {
  return '$mcpOAuthRedirectBase?connector=$connectorId';
}

String resolveConnectorAuthorizationUrl(McpConnectorDefinition connector) {
  final source = connector.authorizationUrl.trim();
  if (source.contains('{redirect_uri}')) {
    return source.replaceAll(
      '{redirect_uri}',
      _encodeQueryValue(connectorRedirectUri(connector.id)),
    );
  }
  return source;
}

String _encodeQueryValue(String value) {
  final safe = RegExp(r'[A-Za-z0-9._~-]');
  final bytes = utf8.encode(value);
  final buffer = StringBuffer();
  for (final byte in bytes) {
    final char = String.fromCharCode(byte);
    if (safe.hasMatch(char)) {
      buffer.write(char);
    } else {
      buffer.write('%${byte.toRadixString(16).toUpperCase().padLeft(2, '0')}');
    }
  }
  return buffer.toString();
}

const mcpConnectorDefinitions = <McpConnectorDefinition>[
  McpConnectorDefinition(
    id: 'base44',
    name: 'Base44 MCP',
    endpoint: 'https://app.base44.com/mcp',
    authorizationUrl: 'https://app.base44.com/mcp',
    description: 'Manage Base44 projects and backend assets.',
    category: McpConnectorCategory.engineeringCloud,
    icon: CupertinoIcons.app,
  ),
  McpConnectorDefinition(
    id: 'cloudflare',
    name: 'Cloudflare MCP',
    endpoint: 'https://bindings.mcp.cloudflare.com/mcp',
    authorizationUrl: 'https://dash.cloudflare.com/profile/api-tokens',
    description: 'Cloudflare bindings, edge automation, and infrastructure.',
    category: McpConnectorCategory.engineeringCloud,
    icon: CupertinoIcons.cloud,
    brandAsset: 'assets/connectors/cloudflare.svg',
  ),
  McpConnectorDefinition(
    id: 'datadog',
    name: 'Datadog MCP',
    endpoint: 'https://mcp.datadoghq.com/api/unstable/mcp-server/mcp',
    authorizationUrl:
        'https://app.datadoghq.com/organization-settings/api-keys',
    description: 'Observability workflows, metrics, logs, and monitors.',
    category: McpConnectorCategory.engineeringCloud,
    icon: CupertinoIcons.waveform_path_ecg,
    brandAsset: 'assets/connectors/datadog.svg',
  ),
  McpConnectorDefinition(
    id: 'github_copilot',
    name: 'GitHub Copilot MCP',
    endpoint: 'https://api.githubcopilot.com/mcp',
    authorizationUrl: 'https://github.com/settings/personal-access-tokens',
    description: 'Repository-aware coding tools through MCP.',
    category: McpConnectorCategory.engineeringCloud,
    icon: CupertinoIcons.chevron_left_slash_chevron_right,
    brandAsset: 'assets/connectors/github_copilot.svg',
  ),
  McpConnectorDefinition(
    id: 'supabase',
    name: 'Supabase MCP',
    endpoint: 'https://mcp.supabase.com/mcp',
    authorizationUrl: 'https://supabase.com/docs/guides/getting-started/mcp',
    description: 'Database, auth, storage, and edge project tools.',
    category: McpConnectorCategory.engineeringCloud,
    icon: CupertinoIcons.square_stack_3d_up,
    brandAsset: 'assets/connectors/supabase.svg',
  ),
  McpConnectorDefinition(
    id: 'vercel',
    name: 'Vercel MCP',
    endpoint: 'https://mcp.vercel.com',
    authorizationUrl: 'https://vercel.com/docs/ai/model-context-protocol',
    description: 'Deployments, projects, and runtime operations.',
    category: McpConnectorCategory.engineeringCloud,
    icon: CupertinoIcons.paperplane,
    brandAsset: 'assets/connectors/vercel.svg',
  ),
  McpConnectorDefinition(
    id: 'adobe_creativity',
    name: 'Adobe Creativity MCP',
    endpoint: 'https://adobe-creativity.adobe.io/mcp',
    authorizationUrl: 'https://developer.adobe.com/console',
    description: 'Creative workflows, assets, and design actions.',
    category: McpConnectorCategory.designMedia,
    icon: CupertinoIcons.sparkles,
    brandAsset: 'assets/connectors/adobe_creativity.svg',
  ),
  McpConnectorDefinition(
    id: 'autodesk',
    name: 'Autodesk MCP',
    endpoint: 'https://developer.api.autodesk.com/knowledge/public/v1/mcp',
    authorizationUrl: 'https://aps.autodesk.com',
    description: 'Design and engineering data from Autodesk services.',
    category: McpConnectorCategory.designMedia,
    icon: CupertinoIcons.cube_box,
    brandAsset: 'assets/connectors/autodesk.svg',
  ),
  McpConnectorDefinition(
    id: 'canva',
    name: 'Canva MCP',
    endpoint: 'https://mcp.canva.com/mcp',
    authorizationUrl: 'https://www.canva.dev/docs/mcp/',
    description: 'Design creation, editing, brand, and media tooling.',
    category: McpConnectorCategory.designMedia,
    icon: CupertinoIcons.paintbrush,
    brandAsset: 'assets/connectors/canva.svg',
  ),
  McpConnectorDefinition(
    id: 'figma',
    name: 'Figma MCP',
    endpoint: 'https://mcp.figma.com/mcp',
    authorizationUrl: 'https://www.figma.com/mcp-catalog/',
    description: 'Design context, components, and implementation aids.',
    category: McpConnectorCategory.designMedia,
    icon: CupertinoIcons.rectangle_3_offgrid,
    brandAsset: 'assets/connectors/figma.svg',
  ),
  McpConnectorDefinition(
    id: 'gamma',
    name: 'Gamma MCP',
    endpoint: 'https://mcp.gamma.app/mcp',
    authorizationUrl: 'https://gamma.app',
    description: 'Presentation and visual document generation workflows.',
    category: McpConnectorCategory.designMedia,
    icon: CupertinoIcons.play_rectangle,
  ),
  McpConnectorDefinition(
    id: 'sketchup',
    name: 'SketchUp MCP',
    endpoint: 'https://api.sketchup.com/mcp/v1/sketchup/mcp',
    authorizationUrl: 'https://developer.sketchup.com',
    description: '3D modeling and geometry context via SketchUp.',
    category: McpConnectorCategory.designMedia,
    icon: CupertinoIcons.cube,
    brandAsset: 'assets/connectors/sketchup.svg',
  ),
  McpConnectorDefinition(
    id: 'splice',
    name: 'Splice MCP',
    endpoint: 'https://mcp.splice.com/mcp',
    authorizationUrl: 'https://mcp.splice.com/mcp',
    description: 'Audio and media-oriented model context workflows.',
    category: McpConnectorCategory.designMedia,
    icon: CupertinoIcons.music_note_2,
  ),
  McpConnectorDefinition(
    id: 'atlassian',
    name: 'Atlassian MCP',
    endpoint: 'https://mcp.atlassian.com/v1/mcp',
    authorizationUrl:
        'https://support.atlassian.com/atlassian-rovo-mcp-server/docs/getting-started-with-the-atlassian-remote-mcp-server/',
    description: 'Jira, Confluence, and Compass collaboration actions.',
    category: McpConnectorCategory.workCollaboration,
    icon: CupertinoIcons.checkmark_square,
    brandAsset: 'assets/connectors/atlassian.svg',
  ),
  McpConnectorDefinition(
    id: 'linear',
    name: 'Linear MCP',
    endpoint: 'https://mcp.linear.app/mcp',
    authorizationUrl: 'https://linear.app/settings/api',
    description: 'Issue tracking and project planning integration.',
    category: McpConnectorCategory.workCollaboration,
    icon: CupertinoIcons.chart_bar,
    brandAsset: 'assets/connectors/linear.svg',
  ),
  McpConnectorDefinition(
    id: 'notion',
    name: 'Notion MCP',
    endpoint: 'https://mcp.notion.com/mcp',
    authorizationUrl: 'https://www.notion.so/my-integrations',
    description: 'Documents, databases, and workspace knowledge access.',
    category: McpConnectorCategory.workCollaboration,
    icon: CupertinoIcons.doc_text,
    brandAsset: 'assets/connectors/notion.svg',
  ),
  McpConnectorDefinition(
    id: 'slack',
    name: 'Slack MCP',
    endpoint: 'https://mcp.slack.com/mcp',
    authorizationUrl: 'https://api.slack.com/apps',
    description: 'Channels, messages, and team communication context.',
    category: McpConnectorCategory.workCollaboration,
    icon: CupertinoIcons.chat_bubble_2,
    brandAsset: 'assets/connectors/slack.svg',
  ),
  McpConnectorDefinition(
    id: 'zoom',
    name: 'Zoom MCP',
    endpoint: 'https://mcp.zoom.us/mcp/zoom/streamable',
    authorizationUrl: 'https://marketplace.zoom.us/develop/create',
    description: 'Meetings, recordings, and communication operations.',
    category: McpConnectorCategory.workCollaboration,
    icon: CupertinoIcons.video_camera,
    brandAsset: 'assets/connectors/zoom.svg',
  ),
  McpConnectorDefinition(
    id: 'expedia',
    name: 'Expedia MCP',
    endpoint: 'https://www.expedia.com/mcp',
    authorizationUrl: 'https://www.expediagroup.com',
    description: 'Travel inventory and booking data access.',
    category: McpConnectorCategory.businessOps,
    icon: CupertinoIcons.airplane,
    brandAsset: 'assets/connectors/expedia.svg',
  ),
  McpConnectorDefinition(
    id: 'shopify',
    name: 'Shopify MCP',
    endpoint: 'https://setup.shopify.com/mcp',
    authorizationUrl: 'https://partners.shopify.com',
    description: 'Store management, catalog, and ecommerce automation.',
    category: McpConnectorCategory.businessOps,
    icon: CupertinoIcons.bag,
    brandAsset: 'assets/connectors/shopify.svg',
  ),
  McpConnectorDefinition(
    id: 'dnb_risk',
    name: 'DnB Risk Analytics MCP',
    endpoint: 'https://agents.riskanalytics.dnb.com/mcp',
    authorizationUrl: 'https://agents.riskanalytics.dnb.com',
    description: 'Business risk and compliance intelligence workflows.',
    category: McpConnectorCategory.peopleRisk,
    icon: CupertinoIcons.shield,
  ),
  McpConnectorDefinition(
    id: 'ziprecruiter',
    name: 'ZipRecruiter MCP',
    endpoint: 'https://api.ziprecruiter.com/mcp',
    authorizationUrl: 'https://www.ziprecruiter.com/publishers',
    description: 'Hiring workflows and recruiting data context.',
    category: McpConnectorCategory.peopleRisk,
    icon: CupertinoIcons.person_crop_rectangle,
  ),
];

Map<McpConnectorCategory, List<McpConnectorDefinition>>
groupMcpConnectorsByCategory() {
  final grouped = <McpConnectorCategory, List<McpConnectorDefinition>>{
    for (final category in McpConnectorCategory.values)
      category: <McpConnectorDefinition>[],
  };

  for (final connector in mcpConnectorDefinitions) {
    grouped[connector.category]!.add(connector);
  }

  grouped.removeWhere((_, list) => list.isEmpty);
  return grouped;
}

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
