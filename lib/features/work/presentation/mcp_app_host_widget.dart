import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../shared/widgets/oa_icons.dart';

/// Built-in interactive HTML/JS app definition for Work mode's Interactive Apps tab.
class BuiltInInteractiveApp {
  const BuiltInInteractiveApp({
    required this.id,
    required this.titleUk,
    required this.titleEn,
    required this.titleSk,
    required this.subtitleUk,
    required this.subtitleEn,
    required this.subtitleSk,
    required this.accentColor,
    required this.html,
  });

  final String id;
  final String titleUk;
  final String titleEn;
  final String titleSk;
  final String subtitleUk;
  final String subtitleEn;
  final String subtitleSk;
  final Color accentColor;
  final String html;

  String titleFor(String lang) => switch (lang) {
        'uk' => titleUk,
        'sk' => titleSk,
        _ => titleEn,
      };

  String subtitleFor(String lang) => switch (lang) {
        'uk' => subtitleUk,
        'sk' => subtitleSk,
        _ => subtitleEn,
      };
}

/// SEP-1865 (`io.modelcontextprotocol/ui`) Interactive App Host Widget.
///
/// Injects a JSON-RPC 2.0 `window.postMessage` bridge backed by the
/// `McpAppHost` JavaScriptChannel supporting:
/// - `ui/initialize`
/// - `ui/notifications/host-context-changed`
/// - `ui/notifications/tool-input`
/// - `ui/notifications/tool-result`
/// - `tools/call` (delegated via [onToolCall])
/// - `ui/message` (delegated via [onMessage])
/// - `ui/open-link` (opened safely via `url_launcher`)
class McpAppHostWidget extends StatefulWidget {
  const McpAppHostWidget({
    super.key,
    required this.title,
    required this.htmlContent,
    this.initialToolInput,
    this.initialToolResult,
    this.onToolCall,
    this.onMessage,
    this.onClose,
    this.height,
  });

  final String title;
  final String htmlContent;
  final Map<String, dynamic>? initialToolInput;
  final Map<String, dynamic>? initialToolResult;
  final Future<Map<String, dynamic>> Function(
    String name,
    Map<String, dynamic> arguments,
  )? onToolCall;
  final ValueChanged<String>? onMessage;
  final VoidCallback? onClose;
  final double? height;

  static Future<void> openFullscreen(
    BuildContext context, {
    required String title,
    required String htmlContent,
    Map<String, dynamic>? initialToolInput,
    Map<String, dynamic>? initialToolResult,
    Future<Map<String, dynamic>> Function(
      String name,
      Map<String, dynamic> arguments,
    )? onToolCall,
    ValueChanged<String>? onMessage,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (ctx) => Scaffold(
          body: McpAppHostWidget(
            title: title,
            htmlContent: htmlContent,
            initialToolInput: initialToolInput,
            initialToolResult: initialToolResult,
            onToolCall: onToolCall,
            onMessage: onMessage,
            onClose: () => Navigator.of(ctx).pop(),
          ),
        ),
      ),
    );
  }

  @override
  State<McpAppHostWidget> createState() => _McpAppHostWidgetState();
}

class _McpAppHostWidgetState extends State<McpAppHostWidget> {
  WebViewController? _controller;
  bool _supported = false;
  bool _isDark = false;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _supported = Platform.isAndroid || Platform.isIOS;
    if (_supported) {
      _controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..addJavaScriptChannel(
          'McpAppHost',
          onMessageReceived: (msg) => _handleBridgeMessage(msg.message),
        )
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageFinished: (_) {
              _pushHostContext();
              if (widget.initialToolInput != null) {
                _sendNotification(
                  'ui/notifications/tool-input',
                  widget.initialToolInput!,
                );
              }
              if (widget.initialToolResult != null) {
                _sendNotification(
                  'ui/notifications/tool-result',
                  widget.initialToolResult!,
                );
              }
            },
          ),
        );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (!_initialized || dark != _isDark) {
      _isDark = dark;
      _initialized = true;
      _loadHtml();
    }
  }

  @override
  void didUpdateWidget(covariant McpAppHostWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.htmlContent != widget.htmlContent) {
      _loadHtml();
    }
  }

  void _loadHtml() {
    final c = _controller;
    if (c == null) return;
    c.loadHtmlString(_injectBridgeScript(widget.htmlContent, isDark: _isDark));
  }

  String _injectBridgeScript(String rawHtml, {required bool isDark}) {
    final theme = isDark ? 'dark' : 'light';
    final bridge = '''
<script>
(function() {
  if (window.__oaMcpAppBridge) return;
  window.__oaMcpAppBridge = true;
  window.__oaHostTheme = "$theme";
  window.addEventListener("message", function(event) {
    try {
      var data = event.data;
      if (!data || typeof data !== "object" || data.jsonrpc !== "2.0") return;
      if (data.__fromOaHost) return;
      if (window.McpAppHost && window.McpAppHost.postMessage) {
        window.McpAppHost.postMessage(JSON.stringify(data));
      }
    } catch (e) {}
  });
  window.oaMcpSend = function(method, params, id) {
    var payload = { jsonrpc: "2.0", method: method, params: params || {} };
    if (id !== undefined && id !== null) payload.id = id;
    if (window.McpAppHost && window.McpAppHost.postMessage) {
      window.McpAppHost.postMessage(JSON.stringify(payload));
    }
  };
  document.documentElement.setAttribute("data-theme", "$theme");
})();
</script>
''';
    if (rawHtml.contains('<head>')) {
      return rawHtml.replaceFirst('<head>', '<head>\n$bridge');
    }
    if (rawHtml.toLowerCase().contains('<!doctype')) {
      return '$rawHtml\n$bridge';
    }
    return '''<!DOCTYPE html>
<html lang="en" data-theme="$theme">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width, initial-scale=1.0" />
$bridge
<style>
  body {
    margin: 0;
    font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
    background: ${isDark ? '#09090B' : '#FFFFFF'};
    color: ${isDark ? '#FAFAFA' : '#09090B'};
  }
</style>
</head>
<body>
$rawHtml
</body>
</html>''';
  }

  Future<void> _handleBridgeMessage(String raw) async {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      final method = (decoded['method'] ?? '').toString();
      final id = decoded['id'];
      final params = decoded['params'] is Map
          ? Map<String, dynamic>.from(decoded['params'] as Map)
          : <String, dynamic>{};

      switch (method) {
        case 'ui/initialize':
          _sendResult(id, <String, dynamic>{
            'protocolVersion': '2025-03-26',
            'hostInfo': <String, dynamic>{
              'name': 'OleksandrAi',
              'version': '4.0.7',
            },
            'hostContext': _hostContextMap(),
            'capabilities': <String, dynamic>{
              'tools': <String, dynamic>{'call': widget.onToolCall != null},
              'message': widget.onMessage != null,
              'openLink': true,
            },
          });
          break;
        case 'tools/call':
          final name = (params['name'] ?? '').toString();
          final args = params['arguments'] is Map
              ? Map<String, dynamic>.from(params['arguments'] as Map)
              : <String, dynamic>{};
          if (widget.onToolCall == null) {
            _sendError(id, -32601, 'Host tool calling is not available');
            return;
          }
          try {
            final res = await widget.onToolCall!(name, args);
            _sendResult(id, res);
          } catch (e) {
            _sendError(id, -32000, e.toString());
          }
          break;
        case 'ui/message':
          final text = _extractMessageText(params);
          if (text.isNotEmpty && widget.onMessage != null) {
            widget.onMessage!(text);
          }
          _sendResult(id, <String, dynamic>{'ok': true});
          break;
        case 'ui/open-link':
          final url = (params['url'] ?? '').toString().trim();
          final uri = Uri.tryParse(url);
          if (uri != null &&
              (uri.scheme == 'https' || uri.scheme == 'http')) {
            await launchUrl(uri, mode: LaunchMode.externalApplication);
            _sendResult(id, <String, dynamic>{'opened': true});
          } else {
            _sendError(id, -32602, 'Invalid URL');
          }
          break;
      }
    } catch (_) {}
  }

  String _extractMessageText(Map<String, dynamic> params) {
    final direct = params['text'] ?? params['message'];
    if (direct is String && direct.trim().isNotEmpty) {
      return direct.trim();
    }
    final content = params['content'];
    if (content is List) {
      final parts = <String>[];
      for (final item in content) {
        if (item is Map && item['text'] is String) {
          parts.add(item['text'] as String);
        }
      }
      return parts.join('\n').trim();
    }
    return '';
  }

  Map<String, dynamic> _hostContextMap() => <String, dynamic>{
        'theme': _isDark ? 'dark' : 'light',
        'platform': Platform.operatingSystem,
        'displayMode': widget.height == null ? 'fullscreen' : 'inline',
      };

  void _pushHostContext() {
    _sendNotification('ui/notifications/host-context-changed', _hostContextMap());
  }

  void _sendNotification(String method, Map<String, dynamic> params) {
    _postToWebView(<String, dynamic>{
      'jsonrpc': '2.0',
      '__fromOaHost': true,
      'method': method,
      'params': params,
    });
  }

  void _sendResult(dynamic id, Map<String, dynamic> result) {
    if (id == null) return;
    _postToWebView(<String, dynamic>{
      'jsonrpc': '2.0',
      '__fromOaHost': true,
      'id': id,
      'result': result,
    });
  }

  void _sendError(dynamic id, int code, String message) {
    if (id == null) return;
    _postToWebView(<String, dynamic>{
      'jsonrpc': '2.0',
      '__fromOaHost': true,
      'id': id,
      'error': <String, dynamic>{'code': code, 'message': message},
    });
  }

  void _postToWebView(Map<String, dynamic> payload) {
    final c = _controller;
    if (c == null) return;
    final encoded = jsonEncode(payload);
    c.runJavaScript('window.postMessage($encoded, "*");');
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF09090B) : Colors.white;
    final fg = isDark ? const Color(0xFFFAFAFA) : const Color(0xFF09090B);
    final border = isDark ? Colors.white12 : Colors.black12;

    final body = Column(
      children: [
        Container(
          color: bg,
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 8),
          child: Row(
            children: [
              OaIcons.icon(OaIcons.interactiveApps, size: 18, color: fg),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Reload',
                onPressed: _loadHtml,
                icon: OaIcons.icon(OaIcons.refresh, size: 17, color: fg),
              ),
              if (widget.onClose != null)
                IconButton(
                  tooltip: 'Close',
                  onPressed: widget.onClose,
                  icon: OaIcons.icon(OaIcons.close, size: 18, color: fg),
                ),
            ],
          ),
        ),
        Divider(height: 1, color: border),
        Expanded(
          child: _supported && _controller != null
              ? WebViewWidget(controller: _controller!)
              : Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: SelectableText(
                      widget.htmlContent,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );

    if (widget.height != null) {
      return Container(
        height: widget.height,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: border),
        ),
        clipBehavior: Clip.antiAlias,
        child: body,
      );
    }

    return ColoredBox(
      color: bg,
      child: SafeArea(child: body),
    );
  }
}

/// Five rich built-in interactive HTML/JS apps for Work mode.
final List<BuiltInInteractiveApp> builtInInteractiveApps = <BuiltInInteractiveApp>[
  const BuiltInInteractiveApp(
    id: 'dashboard_chart',
    titleUk: 'Дашборд та графіки',
    titleEn: 'Dashboard & Charts',
    titleSk: 'Prehľad a grafy',
    subtitleUk: 'Інтерактивна стовпчаста діаграма KPI',
    subtitleEn: 'Interactive KPI bar chart',
    subtitleSk: 'Interaktívny stĺpcový graf KPI',
    accentColor: Color(0xFF2563EB),
    html: _dashboardChartHtml,
  ),
  const BuiltInInteractiveApp(
    id: 'kanban_board',
    titleUk: 'Kanban дошка',
    titleEn: 'Kanban Board',
    titleSk: 'Kanban tabuľa',
    subtitleUk: 'Завдання, переміщення між статусами',
    subtitleEn: 'Tasks across To Do, Doing, Done',
    subtitleSk: 'Úlohy medzi stĺpcami',
    accentColor: Color(0xFF7C3AED),
    html: _kanbanHtml,
  ),
  const BuiltInInteractiveApp(
    id: 'smart_calculator',
    titleUk: 'Калькулятор / Конвертер',
    titleEn: 'Calculator & Converter',
    titleSk: 'Kalkulačka a prevodník',
    subtitleUk: 'Миттєві обчислення та одиниці виміру',
    subtitleEn: 'Quick math and unit conversions',
    subtitleSk: 'Rýchle výpočty a prevody',
    accentColor: Color(0xFF059669),
    html: _calculatorHtml,
  ),
  const BuiltInInteractiveApp(
    id: 'mind_map',
    titleUk: 'Мапа думок / Схема',
    titleEn: 'Mind-Map / Flowchart',
    titleSk: 'Myšlienková mapa',
    subtitleUk: 'Структурування ідей у вузлах',
    subtitleEn: 'Add and organize connected nodes',
    subtitleSk: 'Pridávajte a spájajte uzly',
    accentColor: Color(0xFFD97706),
    html: _mindMapHtml,
  ),
  const BuiltInInteractiveApp(
    id: 'flashcards_app',
    titleUk: 'Флеш-картки',
    titleEn: 'Flashcards',
    titleSk: 'Kartičky',
    subtitleUk: 'Інтерактивне повторення з перевертанням',
    subtitleEn: 'Tap cards to flip and practice',
    subtitleSk: 'Ťuknite pre otočenie kariet',
    accentColor: Color(0xFFDC2626),
    html: _flashcardsHtml,
  ),
];

const String _dashboardChartHtml = '''
<!DOCTYPE html><html><head><meta charset="utf-8"/><meta name="viewport" content="width=device-width,initial-scale=1"/>
<style>
  :root{--bg:#fff;--card:#f4f4f5;--fg:#09090b;--muted:#71717a;--accent:#2563eb;}
  [data-theme="dark"]{--bg:#09090b;--card:#18181b;--fg:#fafafa;--muted:#a1a1aa;--accent:#3b82f6;}
  body{margin:0;padding:16px;font-family:-apple-system,system-ui,sans-serif;background:var(--bg);color:var(--fg);}
  .grid{display:grid;grid-template-columns:1fr 1fr;gap:10px;margin-bottom:14px;}
  .kpi{background:var(--card);padding:14px;border-radius:16px;}
  .kpi small{color:var(--muted);font-size:12px;}.kpi b{display:block;font-size:22px;margin-top:4px;}
  .chart{background:var(--card);padding:16px;border-radius:16px;}
  .bars{display:flex;align-items:flex-end;gap:10px;height:150px;margin-top:12px;}
  .bar-wrap{flex:1;display:flex;flex-direction:column;align-items:center;height:100%;justify-content:flex-end;}
  .bar{width:100%;background:var(--accent);border-radius:10px 10px 4px 4px;transition:height .3s;}
  .lbl{font-size:11px;color:var(--muted);margin-top:6px;}
  button{margin-top:14px;width:100%;padding:12px;border:none;border-radius:999px;background:var(--fg);color:var(--bg);font-weight:700;font-size:14px;}
</style></head><body>
<div class="grid">
  <div class="kpi"><small>Revenue</small><b id="rev">\$24.8K</b></div>
  <div class="kpi"><small>Growth</small><b id="gr">+18.4%</b></div>
</div>
<div class="chart"><b>Weekly Activity</b><div class="bars" id="bars"></div></div>
<button onclick="randomize()">Refresh Metrics</button>
<button style="background:var(--accent);color:#fff" onclick="send()">Send Summary to Work Chat</button>
<script>
let data=[42,68,55,91,74,83,60];
const days=['Mon','Tue','Wed','Thu','Fri','Sat','Sun'];
function render(){const b=document.getElementById('bars');b.innerHTML='';const max=Math.max(...data,10);data.forEach((v,i)=>{const w=document.createElement('div');w.className='bar-wrap';w.innerHTML='<div class="bar" style="height:'+Math.round(v/max*100)+'%"></div><div class="lbl">'+days[i]+'</div>';b.appendChild(w);});}
function randomize(){data=data.map(()=>Math.floor(Math.random()*80)+20);document.getElementById('rev').textContent='\$'+(18+Math.random()*14).toFixed(1)+'K';document.getElementById('gr').textContent='+'+(8+Math.random()*22).toFixed(1)+'%';render();}
function send(){if(window.oaMcpSend)window.oaMcpSend('ui/message',{text:'Analyze this weekly dashboard data: '+days.map((d,i)=>d+'='+data[i]).join(', ')},1);}
render();
</script></body></html>''';

const String _kanbanHtml = '''
<!DOCTYPE html><html><head><meta charset="utf-8"/><meta name="viewport" content="width=device-width,initial-scale=1"/>
<style>
  :root{--bg:#fff;--card:#f4f4f5;--item:#fff;--fg:#09090b;--muted:#71717a;--accent:#7c3aed;}
  [data-theme="dark"]{--bg:#09090b;--card:#18181b;--item:#27272a;--fg:#fafafa;--muted:#a1a1aa;--accent:#a78bfa;}
  body{margin:0;padding:14px;font-family:-apple-system,system-ui,sans-serif;background:var(--bg);color:var(--fg);}
  .row{display:flex;gap:8px;margin-bottom:12px;}
  input{flex:1;padding:10px 14px;border-radius:999px;border:none;background:var(--card);color:var(--fg);font-size:15px;}
  button{padding:10px 14px;border:none;border-radius:999px;background:var(--accent);color:#fff;font-weight:700;}
  .col{background:var(--card);border-radius:16px;padding:12px;margin-bottom:10px;}
  .col h4{margin:0 0 8px;font-size:13px;color:var(--muted);}
  .task{background:var(--item);padding:10px 12px;border-radius:12px;margin-bottom:6px;display:flex;justify-content:space-between;align-items:center;font-size:14px;}
  .mv{background:transparent;color:var(--accent);padding:4px 8px;font-size:12px;}
</style></head><body>
<div class="row"><input id="inp" placeholder="New task..."/><button onclick="add()">+</button></div>
<div id="board"></div>
<script>
const cols=['To Do','In Progress','Done'];
const tasks=[{t:'Design API spec',c:0},{t:'Build mobile UI',c:1},{t:'Run tests',c:2}];
function render(){const b=document.getElementById('board');b.innerHTML='';cols.forEach((name,ci)=>{const d=document.createElement('div');d.className='col';d.innerHTML='<h4>'+name+'</h4>';tasks.forEach((tk,ti)=>{if(tk.c!==ci)return;const el=document.createElement('div');el.className='task';el.innerHTML='<span>'+tk.t+'</span><button class="mv" onclick="move('+ti+')">→</button>';d.appendChild(el);});b.appendChild(d);});}
function add(){const v=document.getElementById('inp').value.trim();if(!v)return;tasks.push({t:v,c:0});document.getElementById('inp').value='';render();}
function move(i){tasks[i].c=(tasks[i].c+1)%3;render();}
render();
</script></body></html>''';

const String _calculatorHtml = '''
<!DOCTYPE html><html><head><meta charset="utf-8"/><meta name="viewport" content="width=device-width,initial-scale=1"/>
<style>
  :root{--bg:#fff;--card:#f4f4f5;--fg:#09090b;--muted:#71717a;--accent:#059669;}
  [data-theme="dark"]{--bg:#09090b;--card:#18181b;--fg:#fafafa;--muted:#a1a1aa;--accent:#10b981;}
  body{margin:0;padding:16px;font-family:-apple-system,system-ui,sans-serif;background:var(--bg);color:var(--fg);}
  .disp{background:var(--card);border-radius:18px;padding:18px;text-align:right;font-size:28px;font-weight:700;margin-bottom:12px;word-break:break-all;}
  .grid{display:grid;grid-template-columns:repeat(4,1fr);gap:8px;}
  button{padding:16px 0;border:none;border-radius:14px;background:var(--card);color:var(--fg);font-size:18px;font-weight:600;}
  .op{color:var(--accent);}.eq{background:var(--accent);color:#fff;grid-column:span 2;}
  .conv{margin-top:16px;background:var(--card);padding:14px;border-radius:16px;}
  input{width:100%;box-sizing:border-box;padding:10px;border-radius:12px;border:none;background:var(--bg);color:var(--fg);font-size:16px;margin-top:6px;}
</style></head><body>
<div class="disp" id="d">0</div>
<div class="grid">
  <button onclick="k('C')">C</button><button onclick="k('(')">(</button><button onclick="k(')')">)</button><button class="op" onclick="k('/')">÷</button>
  <button onclick="k('7')">7</button><button onclick="k('8')">8</button><button onclick="k('9')">9</button><button class="op" onclick="k('*')">×</button>
  <button onclick="k('4')">4</button><button onclick="k('5')">5</button><button onclick="k('6')">6</button><button class="op" onclick="k('-')">−</button>
  <button onclick="k('1')">1</button><button onclick="k('2')">2</button><button onclick="k('3')">3</button><button class="op" onclick="k('+')">+</button>
  <button onclick="k('0')">0</button><button onclick="k('.')">.</button><button class="eq" onclick="eq()">=</button>
</div>
<div class="conv"><b>KM ↔ Miles</b><input type="number" id="km" placeholder="Enter km" oninput="cv()"/><div id="mi" style="margin-top:8px;color:var(--muted)">0.00 miles</div></div>
<script>
let expr='';const d=document.getElementById('d');
function k(v){if(v==='C')expr='';else expr+=v;d.textContent=expr||'0';}
function eq(){try{expr=String(Function('"use strict";return ('+expr+')')());d.textContent=expr;}catch{d.textContent='Err';expr='';}}
function cv(){const v=parseFloat(document.getElementById('km').value)||0;document.getElementById('mi').textContent=(v*0.621371).toFixed(2)+' miles';}
</script></body></html>''';

const String _mindMapHtml = '''
<!DOCTYPE html><html><head><meta charset="utf-8"/><meta name="viewport" content="width=device-width,initial-scale=1"/>
<style>
  :root{--bg:#fff;--card:#f4f4f5;--fg:#09090b;--accent:#d97706;}
  [data-theme="dark"]{--bg:#09090b;--card:#18181b;--fg:#fafafa;--accent:#f59e0b;}
  body{margin:0;padding:16px;font-family:-apple-system,system-ui,sans-serif;background:var(--bg);color:var(--fg);}
  .row{display:flex;gap:8px;margin-bottom:14px;}
  input{flex:1;padding:10px 14px;border-radius:999px;border:none;background:var(--card);color:var(--fg);font-size:15px;}
  button{padding:10px 14px;border:none;border-radius:999px;background:var(--accent);color:#fff;font-weight:700;}
  .root{background:var(--accent);color:#fff;padding:12px 18px;border-radius:999px;display:inline-block;font-weight:700;margin-bottom:12px;}
  .nodes{display:flex;flex-wrap:wrap;gap:8px;padding-left:16px;border-left:2px solid var(--accent);}
  .node{background:var(--card);padding:10px 14px;border-radius:14px;font-size:14px;}
</style></head><body>
<div class="row"><input id="inp" placeholder="Add idea node..."/><button onclick="add()">Add</button></div>
<div class="root">Core Idea</div>
<div class="nodes" id="nodes"></div>
<button style="margin-top:16px;width:100%;background:var(--fg);color:var(--bg)" onclick="send()">Send Mind-Map to Work Chat</button>
<script>
const list=['Research','Architecture','UI Polish','Release'];
function render(){const n=document.getElementById('nodes');n.innerHTML='';list.forEach(x=>{const el=document.createElement('div');el.className='node';el.textContent=x;n.appendChild(el);});}
function add(){const v=document.getElementById('inp').value.trim();if(!v)return;list.push(v);document.getElementById('inp').value='';render();}
function send(){if(window.oaMcpSend)window.oaMcpSend('ui/message',{text:'Expand this mind-map: Core Idea -> '+list.join(', ')},1);}
render();
</script></body></html>''';

const String _flashcardsHtml = '''
<!DOCTYPE html><html><head><meta charset="utf-8"/><meta name="viewport" content="width=device-width,initial-scale=1"/>
<style>
  :root{--bg:#fff;--card:#f4f4f5;--fg:#09090b;--accent:#dc2626;}
  [data-theme="dark"]{--bg:#09090b;--card:#18181b;--fg:#fafafa;--accent:#f87171;}
  body{margin:0;padding:18px;font-family:-apple-system,system-ui,sans-serif;background:var(--bg);color:var(--fg);text-align:center;}
  .card{background:var(--card);border-radius:24px;padding:44px 20px;font-size:20px;font-weight:700;min-height:140px;display:flex;align-items:center;justify-content:center;cursor:pointer;user-select:none;}
  .row{display:flex;gap:10px;margin-top:14px;justify-content:center;}
  button{padding:12px 22px;border:none;border-radius:999px;background:var(--fg);color:var(--bg);font-weight:700;font-size:14px;}
  .cnt{margin-top:10px;font-size:12px;opacity:.7;}
</style></head><body>
<div class="card" id="c" onclick="flip()"></div>
<div class="cnt" id="cnt"></div>
<div class="row"><button onclick="nav(-1)">←</button><button onclick="flip()">Flip</button><button onclick="nav(1)">→</button></div>
<script>
const cards=[['MCP Apps','SEP-1865 interactive HTML/JS UI over JSON-RPC 2.0'],['PKCE S256','OAuth 2.1 SHA-256 code challenge for secure auth'],['SSE Streaming','Incremental server-sent events for real-time AI replies']];
let i=0,back=false;
function render(){document.getElementById('c').textContent=back?cards[i][1]:cards[i][0];document.getElementById('cnt').textContent=(i+1)+' / '+cards.length+(back?' (Answer)':' (Tap to flip)');}
function flip(){back=!back;render();}
function nav(d){i=(i+d+cards.length)%cards.length;back=false;render();}
render();
</script></body></html>''';
