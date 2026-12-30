import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/localization/app_strings.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/widgets/oa_icons.dart';

class WidgetsScreen extends ConsumerStatefulWidget {
  const WidgetsScreen({super.key});

  @override
  ConsumerState<WidgetsScreen> createState() => _WidgetsScreenState();
}

class _WeatherCoordinates {
  const _WeatherCoordinates({
    required this.latitude,
    required this.longitude,
    required this.label,
  });

  final double latitude;
  final double longitude;
  final String label;
}

class _WidgetsScreenState extends ConsumerState<WidgetsScreen> {
  static const _widgetsChannel = MethodChannel('ai.oleksandrai.app/widgets');
  static const _widgetIds = <String>[
    'weather',
    'calendar',
    'motivation',
    'reminders',
    'health',
    'news',
  ];

  final cityController = TextEditingController(text: 'Kyiv');
  final reminderController = TextEditingController();
  final workoutGoalController = TextEditingController();

  bool weatherLoading = false;
  bool newsLoading = false;
  bool healthLoading = false;
  bool manualWeatherRegion = false;

  bool healthAvailable = false;
  bool healthConnected = false;
  int stepsToday = 0;
  int waterGlasses = 0;
  double sleepHours = 0;
  int dailyStepsGoal = 8000;
  int motivationIndex = 0;
  DateTime selectedDate = DateTime.now();
  Set<String> enabledWidgets = <String>{..._widgetIds};

  String weatherLocationLabel = 'Device location';
  Map<String, dynamic>? weather;
  List<Map<String, dynamic>> news = const [];
  List<String> reminders = const [];
  Set<String> completedReminders = <String>{};
  List<String> widgetOrder = <String>[..._widgetIds];

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void dispose() {
    cityController.dispose();
    reminderController.dispose();
    workoutGoalController.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    await _loadLocalCards();
    await _initHealthConnect();
    await _loadWeather();
    await _loadNews();
    await _syncHomeWidgets();
  }

  Future<void> _loadLocalCards() async {
    final storage = ref.read(appStorageProvider);
    final rawReminders = await storage.getString('oa_widget_reminders_v1');
    final rawCompleted = await storage.getString(
      'oa_widget_completed_reminders_v1',
    );
    final rawGoal = await storage.getString('oa_widget_steps_goal_v1');
    final rawManual = await storage.getString('oa_widget_weather_manual_v1');
    final rawCity = await storage.getString('oa_widget_weather_city_v1');
    final rawOrder = await storage.getString('oa_widget_order_v1');
    final rawEnabled = await storage.getString('oa_enabled_widgets_v1');
    final rawWater = await storage.getString('oa_widget_water_v1');
    waterGlasses = int.tryParse(rawWater ?? '') ?? 0;
    if (rawEnabled != null && rawEnabled.isNotEmpty) {
      final decoded = jsonDecode(rawEnabled);
      if (decoded is List) {
        enabledWidgets = decoded
            .map((e) => e.toString())
            .where(_widgetIds.contains)
            .toSet();
      }
    }

    if (rawReminders != null && rawReminders.isNotEmpty) {
      final decoded = jsonDecode(rawReminders);
      if (decoded is List) {
        reminders = decoded.map((item) => item.toString()).toList();
      }
    }
    if (rawCompleted != null && rawCompleted.isNotEmpty) {
      final decoded = jsonDecode(rawCompleted);
      if (decoded is List) {
        completedReminders = decoded.map((item) => item.toString()).toSet();
      }
    }
    completedReminders = completedReminders.intersection(reminders.toSet());
    dailyStepsGoal = int.tryParse(rawGoal ?? '') ?? dailyStepsGoal;
    workoutGoalController.text = '$dailyStepsGoal';
    manualWeatherRegion = rawManual == 'true';
    if (rawCity != null && rawCity.trim().isNotEmpty) {
      cityController.text = rawCity.trim();
    }
    if (rawOrder != null && rawOrder.isNotEmpty) {
      final decoded = jsonDecode(rawOrder);
      if (decoded is List) {
        final saved = decoded
            .map((item) => item.toString())
            .where(_widgetIds.contains)
            .toList();
        widgetOrder = <String>[
          ...saved,
          ..._widgetIds.where((id) => !saved.contains(id)),
        ];
      }
    }

    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _saveLocalCards() async {
    final storage = ref.read(appStorageProvider);
    await storage.setString('oa_widget_reminders_v1', jsonEncode(reminders));
    await storage.setString(
      'oa_widget_completed_reminders_v1',
      jsonEncode(completedReminders.toList()),
    );
    await storage.setString('oa_widget_steps_goal_v1', '$dailyStepsGoal');
    await storage.setString(
      'oa_widget_weather_manual_v1',
      manualWeatherRegion ? 'true' : 'false',
    );
    await storage.setString(
      'oa_widget_weather_city_v1',
      cityController.text.trim(),
    );
    await storage.setString('oa_widget_order_v1', jsonEncode(widgetOrder));
    await storage.setString(
      'oa_enabled_widgets_v1',
      jsonEncode(enabledWidgets.toList()),
    );
    await storage.setString('oa_widget_water_v1', '$waterGlasses');
    await _syncHomeWidgets();
  }

  Future<void> _initHealthConnect() async {
    final repo = ref.read(healthConnectRepositoryProvider);
    healthAvailable = await repo.checkAvailability();
    if (!healthAvailable) {
      healthConnected = false;
      if (mounted) {
        setState(() {});
      }
      return;
    }
    final granted = await repo.requestPermissions();
    healthConnected = granted;
    if (granted) {
      await _readHealthMetrics(showErrors: false);
    }
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _connectHealth() async {
    if (healthLoading) {
      return;
    }
    setState(() => healthLoading = true);
    try {
      final repo = ref.read(healthConnectRepositoryProvider);
      final available = await repo.checkAvailability();
      if (!available) {
        healthAvailable = false;
        healthConnected = false;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Health Connect is not available.')),
          );
        }
        return;
      }

      healthAvailable = true;
      final granted = await repo.requestPermissions();
      healthConnected = granted;
      if (!granted) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Health permissions were not granted.'),
            ),
          );
        }
        return;
      }
      await _readHealthMetrics(showErrors: true);
    } finally {
      if (mounted) {
        setState(() => healthLoading = false);
      }
      await _syncHomeWidgets();
    }
  }

  Future<void> _readHealthMetrics({required bool showErrors}) async {
    final repo = ref.read(healthConnectRepositoryProvider);
    try {
      final steps = await repo.readSteps();
      final sleep = await repo.readSleep();
      stepsToday = steps ?? 0;
      sleepHours = sleep ?? 0;
      if (mounted) {
        setState(() {});
      }
    } catch (error) {
      if (showErrors && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Health read error: $error')));
      }
    }
  }

  Future<void> _refreshHealth() async {
    if (!healthConnected || healthLoading) {
      return;
    }
    setState(() => healthLoading = true);
    await _readHealthMetrics(showErrors: true);
    if (mounted) {
      setState(() => healthLoading = false);
    }
    await _syncHomeWidgets();
  }

  Future<void> _syncHomeWidgets() async {
    final temperature = weather?['temperature'];
    final wind = weather?['windspeed'];
    final weatherText = weather == null
        ? 'No weather data'
        : '$weatherLocationLabel - $temperature C - $wind km/h';
    final completedCount = completedReminders.length;
    final remindersText = reminders.isEmpty
        ? 'No reminders'
        : '$completedCount/${reminders.length} done';
    final healthText = !healthAvailable
        ? 'Health Connect unavailable'
        : (!healthConnected
              ? 'Tap to connect'
              : 'Steps $stepsToday - Sleep ${sleepHours.toStringAsFixed(1)}h');

    try {
      await _widgetsChannel.invokeMethod<void>('updateWidgetPayload', {
        'chat': 'Tap to open chat',
        'weather': weatherText,
        'reminders': remindersText,
        'health': healthText,
      });
    } catch (_) {
      // Ignore widget sync errors on unsupported platforms.
    }
  }

  Future<void> _loadWeather() async {
    if (weatherLoading) {
      return;
    }
    setState(() => weatherLoading = true);
    try {
      final settings = ref.read(apiSettingsProvider).value;
      final meteo =
          settings?.endpoints['openMeteo'] ??
          'https://api.open-meteo.com/v1/forecast';
      final client = ref.read(retryingHttpClientProvider);
      final coordinates = await _resolveWeatherCoordinates();

      final weatherRes = await client.get(
        meteo,
        queryParameters: {
          'latitude': coordinates.latitude,
          'longitude': coordinates.longitude,
          'current_weather': 'true',
        },
      );

      if ((weatherRes.statusCode ?? 500) < 200 ||
          (weatherRes.statusCode ?? 500) >= 300) {
        throw Exception('Weather request failed (${weatherRes.statusCode})');
      }

      final decoded = _decodeToMap(weatherRes.data);
      final currentWeather = decoded['current_weather'];
      if (currentWeather is! Map) {
        throw Exception('Weather response is empty');
      }
      setState(() {
        weather = Map<String, dynamic>.from(currentWeather);
        weatherLocationLabel = coordinates.label;
      });
      await _saveLocalCards();
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Weather error: $error')));
    } finally {
      if (mounted) {
        setState(() => weatherLoading = false);
      }
    }
  }

  Future<_WeatherCoordinates> _resolveWeatherCoordinates() async {
    if (manualWeatherRegion) {
      final city = cityController.text.trim();
      if (city.isEmpty) {
        throw Exception('Enter a city or turn off manual region.');
      }
      return _geocodeCity(city);
    }

    try {
      return await _readDeviceCoordinates();
    } catch (error) {
      final fallbackCity = cityController.text.trim();
      if (fallbackCity.isEmpty) {
        rethrow;
      }
      final fallback = await _geocodeCity(fallbackCity);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Device location unavailable, using $fallbackCity instead.',
            ),
          ),
        );
      }
      return fallback;
    }
  }

  Future<_WeatherCoordinates> _readDeviceCoordinates() async {
    final result = await _widgetsChannel.invokeMapMethod<String, dynamic>(
      'getDeviceLocation',
    );
    if (result == null) {
      throw Exception('Device location is unavailable.');
    }
    final latitude = _asDouble(result['latitude']);
    final longitude = _asDouble(result['longitude']);
    if (latitude == null || longitude == null) {
      throw Exception('Device location is invalid.');
    }
    final label = (result['label'] ?? '').toString().trim();
    return _WeatherCoordinates(
      latitude: latitude,
      longitude: longitude,
      label: label.isEmpty ? 'Device location' : label,
    );
  }

  Future<_WeatherCoordinates> _geocodeCity(String city) async {
    final settings = ref.read(apiSettingsProvider).value;
    final nominatim =
        settings?.endpoints['nominatimSearch'] ??
        'https://nominatim.openstreetmap.org/search';
    final client = ref.read(retryingHttpClientProvider);

    final geoRes = await client.get(
      nominatim,
      headers: {'User-Agent': 'oleksandrai-app'},
      queryParameters: {'format': 'json', 'limit': '1', 'q': city},
    );

    if ((geoRes.statusCode ?? 500) < 200 || (geoRes.statusCode ?? 500) >= 300) {
      throw Exception('Geo request failed (${geoRes.statusCode})');
    }

    final geoData = _decodeToList(geoRes.data);
    if (geoData.isEmpty) {
      throw Exception('City not found');
    }

    final first = geoData.first;
    final latitude = double.tryParse((first['lat'] ?? '').toString());
    final longitude = double.tryParse((first['lon'] ?? '').toString());
    if (latitude == null || longitude == null) {
      throw Exception('City coordinates are invalid');
    }

    final displayName = (first['display_name'] ?? city).toString();
    final shortName = displayName.split(',').first.trim();
    return _WeatherCoordinates(
      latitude: latitude,
      longitude: longitude,
      label: shortName.isEmpty ? city : shortName,
    );
  }

  Future<void> _loadNews() async {
    setState(() => newsLoading = true);
    try {
      final settings = ref.read(apiSettingsProvider).value;
      final rssEndpoint =
          settings?.endpoints['rss2json'] ??
          'https://api.rss2json.com/v1/api.json';
      final client = ref.read(retryingHttpClientProvider);

      final res = await client.get(
        rssEndpoint,
        queryParameters: {
          'rss_url': 'https://news.google.com/rss?hl=uk&gl=UA&ceid=UA:uk',
        },
      );

      if ((res.statusCode ?? 500) < 200 || (res.statusCode ?? 500) >= 300) {
        throw Exception('News request failed (${res.statusCode})');
      }

      final decoded = _decodeToMap(res.data);
      final items = decoded['items'];
      if (items is List) {
        setState(() {
          news = items.whereType<Map<String, dynamic>>().take(10).toList();
        });
      }
    } catch (_) {
      setState(() {
        news = const [];
      });
    } finally {
      if (mounted) {
        setState(() => newsLoading = false);
      }
    }
  }

  Future<void> _setManualWeatherRegion(bool value) async {
    setState(() => manualWeatherRegion = value);
    await _saveLocalCards();
    await _loadWeather();
  }

  Future<void> _moveWidgetCard(String id, int delta) async {
    final from = widgetOrder.indexOf(id);
    if (from < 0) {
      return;
    }
    final to = (from + delta).clamp(0, widgetOrder.length - 1).toInt();
    if (from == to) {
      return;
    }
    setState(() {
      final next = [...widgetOrder];
      final moved = next.removeAt(from);
      next.insert(to, moved);
      widgetOrder = next;
    });
    await _saveLocalCards();
  }

  BoxDecoration _sectionDecoration(
    BuildContext context,
    Color lightStart,
    Color lightEnd,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return BoxDecoration(
      gradient: isDark
          ? LinearGradient(
              colors: [
                scheme.surfaceContainerHigh.withValues(alpha: 0.92),
                scheme.surfaceContainerLow.withValues(alpha: 0.92),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            )
          : LinearGradient(
              colors: [lightStart.withValues(alpha: 0.72), lightEnd.withValues(alpha: 0.72)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
      border: Border.all(
        color: isDark
            ? scheme.outlineVariant.withValues(alpha: 0.45)
            : Colors.white.withValues(alpha: 0.75),
      ),
      borderRadius: BorderRadius.circular(22),
    );
  }

  String _widgetLabel(String id, String lang) {
    final t = (String key) => AppStrings.of(key, lang);
    return switch (id) {
      'weather' => t('w_weather'),
      'calendar' => t('w_calendar'),
      'motivation' => t('w_motivation'),
      'reminders' => t('w_reminders'),
      'health' => t('w_health'),
      'news' => t('w_news'),
      _ => id,
    };
  }

  Future<void> _openManageWidgetsDialog(String lang) async {
    final t = (String key) => AppStrings.of(key, lang);
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          title: Text(t('w_manage')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: _widgetIds.map((id) {
              final active = enabledWidgets.contains(id);
              return SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(_widgetLabel(id, lang)),
                value: active,
                onChanged: (v) async {
                  setDialogState(() {});
                  setState(() {
                    if (v) {
                      enabledWidgets.add(id);
                    } else {
                      enabledWidgets.remove(id);
                    }
                  });
                  await _saveLocalCards();
                },
              );
            }).toList(growable: false),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: Text(t('common_close')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openDetailDialog(String title, String body, String lang) {
    return showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(AppStrings.of('common_close', lang)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);
    final t = (String key) => AppStrings.of(key, lang);
    final progress = dailyStepsGoal <= 0
        ? 0.0
        : (stepsToday / dailyStepsGoal).clamp(0, 1).toDouble();

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (velocity > 420) {
          context.go('/chat');
        }
      },
      child: RefreshIndicator(
        onRefresh: () async {
          await _loadWeather();
          await _loadNews();
          if (healthConnected) {
            await _refreshHealth();
          }
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    t('w_title'),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(shape: const StadiumBorder()),
                  onPressed: () => _openManageWidgetsDialog(lang),
                  icon: OaIcons.icon(OaIcons.settings, size: 16, color: Theme.of(context).colorScheme.onSecondaryContainer),
                  label: Text(t('w_manage')),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _WidgetsHero(
              progress: progress,
              remindersDone: completedReminders.length,
              remindersTotal: reminders.length,
            ),
            const SizedBox(height: 14),
            for (final id in widgetOrder.where(enabledWidgets.contains)) ...[
              _buildWidgetSection(id, progress, lang),
              const SizedBox(height: 14),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildWidgetSection(String id, double progress, String lang) {
    final t = (String key) => AppStrings.of(key, lang);
    final index = widgetOrder.indexOf(id);
    final canMoveUp = index > 0;
    final canMoveDown = index >= 0 && index < widgetOrder.length - 1;

    switch (id) {
      case 'weather':
        return _MovableWidgetCard(
          icon: CupertinoIcons.cloud_sun_fill,
          title: t('w_weather'),
          subtitle: manualWeatherRegion ? t('w_weather_manual') : t('w_weather_geo'),
          decoration: _sectionDecoration(
            context,
            Colors.lightBlue.shade100,
            Colors.lightBlue.shade50,
          ),
          canMoveUp: canMoveUp,
          canMoveDown: canMoveDown,
          onMoveUp: () => _moveWidgetCard(id, -1),
          onMoveDown: () => _moveWidgetCard(id, 1),
          onDetails: () => _openDetailDialog(
            t('w_weather'),
            weather == null
                ? weatherLocationLabel
                : '${weatherLocationLabel}: ${weather!['temperature']} °C, ${weather!['windspeed']} km/h',
            lang,
          ),
          child: _buildWeatherCard(lang),
        );
      case 'calendar':
        return _MovableWidgetCard(
          icon: CupertinoIcons.calendar,
          title: t('w_calendar'),
          subtitle: '${selectedDate.day}.${selectedDate.month}.${selectedDate.year}',
          decoration: _sectionDecoration(
            context,
            Colors.indigo.shade100,
            Colors.blue.shade50,
          ),
          canMoveUp: canMoveUp,
          canMoveDown: canMoveDown,
          onMoveUp: () => _moveWidgetCard(id, -1),
          onMoveDown: () => _moveWidgetCard(id, 1),
          onDetails: () => _openDetailDialog(
            t('w_calendar'),
            '${selectedDate.day}.${selectedDate.month}.${selectedDate.year}',
            lang,
          ),
          child: _buildCalendarCard(lang),
        );
      case 'motivation':
        return _MovableWidgetCard(
          icon: CupertinoIcons.sparkles,
          title: t('w_motivation'),
          subtitle: t('w_motivation_next'),
          decoration: _sectionDecoration(
            context,
            Colors.pink.shade100,
            Colors.purple.shade50,
          ),
          canMoveUp: canMoveUp,
          canMoveDown: canMoveDown,
          onMoveUp: () => _moveWidgetCard(id, -1),
          onMoveDown: () => _moveWidgetCard(id, 1),
          onDetails: () => _openDetailDialog(
            t('w_motivation'),
            _motivationQuotes(lang)[motivationIndex % _motivationQuotes(lang).length],
            lang,
          ),
          child: _buildMotivationCard(lang),
        );
      case 'reminders':
        return _MovableWidgetCard(
          icon: CupertinoIcons.checkmark_circle_fill,
          title: t('w_reminders'),
          subtitle: reminders.isEmpty
              ? t('w_reminders_empty')
              : '${completedReminders.length}/${reminders.length}',
          decoration: _sectionDecoration(
            context,
            Colors.amber.shade100,
            Colors.orange.shade50,
          ),
          canMoveUp: canMoveUp,
          canMoveDown: canMoveDown,
          onMoveUp: () => _moveWidgetCard(id, -1),
          onMoveDown: () => _moveWidgetCard(id, 1),
          onDetails: () => _openDetailDialog(
            t('w_reminders'),
            reminders.isEmpty ? t('w_reminders_empty') : reminders.join('\n• '),
            lang,
          ),
          child: _buildRemindersCard(lang),
        );
      case 'health':
        return _MovableWidgetCard(
          icon: CupertinoIcons.heart_fill,
          title: t('w_health'),
          subtitle: '$stepsToday / $dailyStepsGoal',
          decoration: _sectionDecoration(
            context,
            Colors.green.shade100,
            Colors.green.shade50,
          ),
          canMoveUp: canMoveUp,
          canMoveDown: canMoveDown,
          onMoveUp: () => _moveWidgetCard(id, -1),
          onMoveDown: () => _moveWidgetCard(id, 1),
          onDetails: () => _openDetailDialog(
            t('w_health'),
            '${t('w_steps')}: $stepsToday\n${t('w_water')}: $waterGlasses',
            lang,
          ),
          child: _buildHealthCard(progress, lang),
        );
      case 'news':
      default:
        return _MovableWidgetCard(
          icon: CupertinoIcons.news,
          title: t('w_news'),
          subtitle: newsLoading ? '...' : '${news.length}',
          decoration: _sectionDecoration(
            context,
            Colors.purple.shade100,
            Colors.purple.shade50,
          ),
          canMoveUp: canMoveUp,
          canMoveDown: canMoveDown,
          onMoveUp: () => _moveWidgetCard(id, -1),
          onMoveDown: () => _moveWidgetCard(id, 1),
          onDetails: () => _openDetailDialog(
            t('w_news'),
            news.isEmpty
                ? t('w_news_empty')
                : news.take(5).map((e) => '• ${e['title']}').join('\n'),
            lang,
          ),
          child: _buildNewsCard(lang),
        );
    }
  }

  List<String> _motivationQuotes(String lang) => switch (lang) {
        'uk' => const [
          'Малі кроки щодня ведуть до великих результатів.',
          'Фокус важливіший за швидкість — роби головне першим.',
          'Складна задача стає простою, коли розбити її на частини.',
        ],
        'sk' => const [
          'Malé kroky každý deň vedú k veľkým výsledkom.',
          'Sústredenie je dôležitejšie než rýchlosť.',
          'Zložitá úloha sa zjednoduší, keď ju rozdelíš na časti.',
        ],
        _ => const [
          'Small consistent steps lead to remarkable results.',
          'Focus beats speed — finish what matters first.',
          'Every complex problem becomes manageable when broken down.',
        ],
      };

  Widget _buildMotivationCard(String lang) {
    final quotes = _motivationQuotes(lang);
    final quote = quotes[motivationIndex % quotes.length];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '“$quote”',
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            fontStyle: FontStyle.italic,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerRight,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
            onPressed: () => setState(() => motivationIndex++),
            icon: const Icon(Icons.refresh_rounded, size: 17),
            label: Text(AppStrings.of('w_motivation_next', lang)),
          ),
        ),
      ],
    );
  }

  Widget _buildCalendarCard(String lang) {
    final now = DateTime.now();
    final months = switch (lang) {
      'uk' => const [
        'Січень', 'Лютий', 'Березень', 'Квітень', 'Травень', 'Червень',
        'Липень', 'Серпень', 'Вересень', 'Жовтень', 'Листопад', 'Грудень',
      ],
      'sk' => const [
        'Január', 'Február', 'Marec', 'Apríl', 'Máj', 'Jún',
        'Júl', 'August', 'September', 'Október', 'November', 'December',
      ],
      _ => const [
        'January', 'February', 'March', 'April', 'May', 'June',
        'July', 'August', 'September', 'October', 'November', 'December',
      ],
    };
    final weekdays = switch (lang) {
      'uk' => const ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Нд'],
      'sk' => const ['Po', 'Ut', 'St', 'Št', 'Pi', 'So', 'Ne'],
      _ => const ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'],
    };
    final first = DateTime(now.year, now.month, 1);
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final leading = first.weekday - 1;
    final cells = leading + daysInMonth;
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${months[now.month - 1]} ${now.year}',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
        const SizedBox(height: 8),
        Row(
          children: weekdays
              .map(
                (w) => Expanded(
                  child: Center(
                    child: Text(
                      w,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              )
              .toList(growable: false),
        ),
        const SizedBox(height: 4),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 2,
            crossAxisSpacing: 2,
            childAspectRatio: 1.25,
          ),
          itemCount: cells,
          itemBuilder: (context, idx) {
            if (idx < leading) return const SizedBox.shrink();
            final day = idx - leading + 1;
            final isToday = day == now.day;
            final isSelected =
                selectedDate.day == day && selectedDate.month == now.month;
            return InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(
                () => selectedDate = DateTime(now.year, now.month, day),
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: isToday
                      ? scheme.primary
                      : (isSelected
                          ? scheme.primaryContainer
                          : Colors.transparent),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: Text(
                    '$day',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                      color: isToday ? scheme.onPrimary : scheme.onSurface,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildQuickActionsCard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Швидкі дії на головному екрані:',
          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _QuickActionTile(
                icon: CupertinoIcons.waveform_circle_fill,
                color: Colors.blue.shade600,
                label: 'Голосовий\nрежим',
                onTap: () => context.go('/voice'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _QuickActionTile(
                icon: CupertinoIcons.textbox,
                color: Colors.indigo.shade600,
                label: 'Панель\nпромпта',
                onTap: () => context.go('/chat'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _QuickActionTile(
                icon: CupertinoIcons.mic_fill,
                color: Colors.teal.shade600,
                label: 'Голосовий\nввід',
                onTap: () => context.go('/voice'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildWeatherCard(String lang) {
    final t = (String key) => AppStrings.of(key, lang);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          value: manualWeatherRegion,
          onChanged: weatherLoading ? null : _setManualWeatherRegion,
          title: Text(t('w_weather_manual')),
          subtitle: Text(
            manualWeatherRegion ? t('w_weather_search') : t('w_weather_geo'),
          ),
          secondary: const Icon(CupertinoIcons.location),
        ),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: cityController,
                enabled: manualWeatherRegion,
                decoration: InputDecoration(
                  hintText: t('w_weather_search'),
                  prefixIcon: const Icon(CupertinoIcons.location_solid),
                ),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton.icon(
              onPressed: weatherLoading ? null : _loadWeather,
              icon: weatherLoading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(CupertinoIcons.arrow_clockwise),
              label: Text(t('w_news_refresh')),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (weather != null)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _MetricPill(
                icon: CupertinoIcons.thermometer,
                label: t('w_weather'),
                value: '${weather!['temperature']} °C',
              ),
              _MetricPill(
                icon: CupertinoIcons.wind,
                label: 'Wind',
                value: '${weather!['windspeed']} km/h',
              ),
              _MetricPill(
                icon: CupertinoIcons.location,
                label: t('w_weather_manual'),
                value: weatherLocationLabel,
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildNewsCard(String lang) {
    final t = (String key) => AppStrings.of(key, lang);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(t('w_news'))),
            IconButton.filledTonal(
              tooltip: t('w_news_refresh'),
              onPressed: newsLoading ? null : _loadNews,
              icon: const Icon(CupertinoIcons.arrow_clockwise),
            ),
          ],
        ),
        if (newsLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: LinearProgressIndicator(),
          ),
        ...news
            .take(4)
            .map(
              (item) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(CupertinoIcons.news),
                title: Text((item['title'] ?? '').toString()),
                subtitle: Text((item['pubDate'] ?? '').toString()),
              ),
            ),
        if (!newsLoading && news.isEmpty) Text(t('w_news_empty')),
      ],
    );
  }

  Widget _buildRemindersCard(String lang) {
    final t = (String key) => AppStrings.of(key, lang);
    final total = reminders.length;
    final completed = completedReminders.length;
    final progress = total == 0
        ? 0.0
        : (completed / total).clamp(0, 1).toDouble();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 74,
              height: 74,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CircularProgressIndicator(
                    value: progress,
                    strokeWidth: 7,
                    backgroundColor: Colors.white.withValues(alpha: 0.55),
                  ),
                  Text(
                    total == 0 ? '0' : '$completed/$total',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(t('w_reminders')),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: reminderController,
                decoration: InputDecoration(
                  hintText: t('w_reminders_add_hint'),
                  prefixIcon: const Icon(CupertinoIcons.bell),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: () async {
                final value = reminderController.text.trim();
                if (value.isEmpty) {
                  return;
                }
                setState(() {
                  reminders = [value, ...reminders].take(20).toList();
                  reminderController.clear();
                });
                await _saveLocalCards();
              },
              icon: const Icon(CupertinoIcons.plus),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (reminders.isEmpty)
          Text(t('w_reminders_empty'))
        else
          ...reminders.map((item) {
            final done = completedReminders.contains(item);
            return ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: IconButton(
                icon: Icon(
                  done
                      ? CupertinoIcons.checkmark_circle_fill
                      : CupertinoIcons.circle,
                ),
                onPressed: () async {
                  setState(() {
                    final next = completedReminders.toSet();
                    done ? next.remove(item) : next.add(item);
                    completedReminders = next;
                  });
                  await _saveLocalCards();
                },
              ),
              title: Text(
                item,
                style: done
                    ? Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      )
                    : null,
              ),
              trailing: IconButton(
                icon: const Icon(CupertinoIcons.xmark),
                onPressed: () async {
                  setState(() {
                    reminders = [...reminders]..remove(item);
                    completedReminders = completedReminders.toSet()
                      ..remove(item);
                  });
                  await _saveLocalCards();
                },
              ),
            );
          }),
      ],
    );
  }

  Widget _buildHealthCard(double progress, String lang) {
    final t = (String key) => AppStrings.of(key, lang);
    final calories = (stepsToday * 0.045).round();
    final activeMinutes = math.max(0, (stepsToday / 95).round());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _MetricPill(
              icon: CupertinoIcons.flame,
              label: t('w_calories'),
              value: '$calories kcal',
            ),
            _MetricPill(
              icon: CupertinoIcons.bolt,
              label: t('w_steps'),
              value: '$stepsToday',
            ),
            _MetricPill(
              icon: CupertinoIcons.drop_fill,
              label: t('w_water'),
              value: '$waterGlasses',
            ),
            _MetricPill(
              icon: CupertinoIcons.timer,
              label: t('w_activity'),
              value: '$activeMinutes min',
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            FilledButton.tonalIcon(
              onPressed: () async {
                setState(() => waterGlasses = math.max(0, waterGlasses + 1));
                await _saveLocalCards();
              },
              icon: const Icon(CupertinoIcons.drop, size: 16),
              label: Text('+1 ${t('w_water')}'),
            ),
            const SizedBox(width: 8),
            if (healthAvailable)
              OutlinedButton.icon(
                onPressed: healthLoading ? null : _refreshHealth,
                icon: const Icon(CupertinoIcons.arrow_clockwise, size: 16),
                label: Text(t('w_news_refresh')),
              ),
          ],
        ),
        const SizedBox(height: 10),
        LinearProgressIndicator(value: progress),
      ],
    );
  }

  static List<Map<String, dynamic>> _decodeToList(dynamic data) {
    if (data is List) {
      return data.whereType<Map<String, dynamic>>().toList();
    }

    if (data is String && data.isNotEmpty) {
      final decoded = jsonDecode(data);
      if (decoded is List) {
        return decoded.whereType<Map<String, dynamic>>().toList();
      }
    }

    return const [];
  }

  static Map<String, dynamic> _decodeToMap(dynamic data) {
    if (data is Map<String, dynamic>) {
      return data;
    }

    if (data is String && data.isNotEmpty) {
      final decoded = jsonDecode(data);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
    }

    return const {};
  }

  static double? _asDouble(dynamic value) {
    if (value is num) {
      return value.toDouble();
    }
    return double.tryParse(value?.toString() ?? '');
  }
}

class _WidgetsHero extends StatelessWidget {
  const _WidgetsHero({
    required this.progress,
    required this.remindersDone,
    required this.remindersTotal,
  });

  final double progress;
  final int remindersDone;
  final int remindersTotal;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          colors: [
            Colors.green.shade100,
            Colors.lightBlue.shade100,
            Colors.orange.shade50,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  CupertinoIcons.square_grid_2x2,
                  size: 28,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                const Text('Widgets', style: TextStyle(fontSize: 28)),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Weather, reminders, health, and news are arranged your way.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _MetricPill(
                  icon: CupertinoIcons.bolt,
                  label: 'Steps goal',
                  value: '${(progress * 100).toStringAsFixed(0)}%',
                ),
                _MetricPill(
                  icon: CupertinoIcons.checkmark_circle,
                  label: 'Reminders',
                  value: remindersTotal == 0
                      ? '0'
                      : '$remindersDone/$remindersTotal',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MovableWidgetCard extends StatelessWidget {
  const _MovableWidgetCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.decoration,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.onMoveUp,
    required this.onMoveDown,
    this.onDetails,
    required this.child,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final BoxDecoration decoration;
  final bool canMoveUp;
  final bool canMoveDown;
  final void Function() onMoveUp;
  final void Function() onMoveDown;
  final VoidCallback? onDetails;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      color: Colors.transparent,
      child: DecoratedBox(
        decoration: decoration,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 36,
                    height: 36,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(icon, size: 20, color: scheme.primary),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (onDetails != null)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: onDetails,
                      icon: const Icon(CupertinoIcons.info_circle, size: 19),
                    ),
                  IconButton.filledTonal(
                    visualDensity: VisualDensity.compact,
                    onPressed: canMoveUp ? onMoveUp : null,
                    icon: const Icon(CupertinoIcons.chevron_up, size: 16),
                  ),
                  const SizedBox(width: 4),
                  IconButton.filledTonal(
                    visualDensity: VisualDensity.compact,
                    onPressed: canMoveDown ? onMoveDown : null,
                    icon: const Icon(CupertinoIcons.chevron_down, size: 16),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  const _MetricPill({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.8)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17),
            const SizedBox(width: 7),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.labelSmall),
                Text(value, style: Theme.of(context).textTheme.labelLarge),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.8),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 22, color: color),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                  color: Colors.black87,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
