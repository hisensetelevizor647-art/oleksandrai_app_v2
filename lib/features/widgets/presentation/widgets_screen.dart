import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/providers/app_bootstrap_provider.dart';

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
  static const _widgetIds = <String>['quick_actions', 'weather', 'reminders', 'health', 'news'];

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
  double sleepHours = 0;
  int dailyStepsGoal = 8000;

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

  BoxDecoration _sectionDecoration(dynamic startColor, dynamic endColor) {
    return BoxDecoration(
      gradient: LinearGradient(
        colors: [startColor, endColor],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      border: Border.all(color: Colors.white.withValues(alpha: 0.65)),
      borderRadius: BorderRadius.circular(18),
    );
  }

  @override
  Widget build(BuildContext context) {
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
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
          children: [
            _WidgetsHero(
              progress: progress,
              remindersDone: completedReminders.length,
              remindersTotal: reminders.length,
            ),
            const SizedBox(height: 14),
            for (final id in widgetOrder) ...[
              _buildWidgetSection(id, progress),
              const SizedBox(height: 14),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildWidgetSection(String id, double progress) {
    final index = widgetOrder.indexOf(id);
    final canMoveUp = index > 0;
    final canMoveDown = index >= 0 && index < widgetOrder.length - 1;

    switch (id) {
      case 'quick_actions':
        return _MovableWidgetCard(
          icon: CupertinoIcons.sparkles,
          title: 'ШІ Віджети швидкого доступу',
          subtitle: 'Голосовий режим, панель промпта, голосове введення',
          decoration: _sectionDecoration(
            Colors.indigo.shade100,
            Colors.blue.shade50,
          ),
          canMoveUp: canMoveUp,
          canMoveDown: canMoveDown,
          onMoveUp: () => _moveWidgetCard(id, -1),
          onMoveDown: () => _moveWidgetCard(id, 1),
          child: _buildQuickActionsCard(),
        );
      case 'weather':
        return _MovableWidgetCard(
          icon: CupertinoIcons.cloud_sun_fill,
          title: 'Weather',
          subtitle: manualWeatherRegion
              ? 'Manual region'
              : 'Device geolocation',
          decoration: _sectionDecoration(
            Colors.lightBlue.shade100,
            Colors.lightBlue.shade50,
          ),
          canMoveUp: canMoveUp,
          canMoveDown: canMoveDown,
          onMoveUp: () => _moveWidgetCard(id, -1),
          onMoveDown: () => _moveWidgetCard(id, 1),
          child: _buildWeatherCard(),
        );
      case 'reminders':
        return _MovableWidgetCard(
          icon: CupertinoIcons.checkmark_circle_fill,
          title: 'Reminders',
          subtitle: reminders.isEmpty
              ? 'Nothing planned'
              : '${completedReminders.length}/${reminders.length} done',
          decoration: _sectionDecoration(
            Colors.amber.shade100,
            Colors.orange.shade50,
          ),
          canMoveUp: canMoveUp,
          canMoveDown: canMoveDown,
          onMoveUp: () => _moveWidgetCard(id, -1),
          onMoveDown: () => _moveWidgetCard(id, 1),
          child: _buildRemindersCard(),
        );
      case 'health':
        return _MovableWidgetCard(
          icon: CupertinoIcons.heart_fill,
          title: 'Health',
          subtitle: healthConnected ? 'Live Health Connect' : 'Connect steps',
          decoration: _sectionDecoration(
            Colors.green.shade100,
            Colors.green.shade50,
          ),
          canMoveUp: canMoveUp,
          canMoveDown: canMoveDown,
          onMoveUp: () => _moveWidgetCard(id, -1),
          onMoveDown: () => _moveWidgetCard(id, 1),
          child: _buildHealthCard(progress),
        );
      case 'news':
      default:
        return _MovableWidgetCard(
          icon: CupertinoIcons.news,
          title: 'News',
          subtitle: newsLoading ? 'Refreshing' : '${news.length} stories',
          decoration: _sectionDecoration(
            Colors.purple.shade100,
            Colors.purple.shade50,
          ),
          canMoveUp: canMoveUp,
          canMoveDown: canMoveDown,
          onMoveUp: () => _moveWidgetCard(id, -1),
          onMoveDown: () => _moveWidgetCard(id, 1),
          child: _buildNewsCard(),
        );
    }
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

  Widget _buildWeatherCard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          value: manualWeatherRegion,
          onChanged: weatherLoading ? null : _setManualWeatherRegion,
          title: const Text('Enter region manually'),
          subtitle: Text(
            manualWeatherRegion
                ? 'Using the city field below.'
                : 'Using phone geolocation when permission is available.',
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
                  hintText: 'City',
                  prefixIcon: const Icon(CupertinoIcons.location_solid),
                  suffixText: manualWeatherRegion ? null : 'fallback',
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
              label: Text(manualWeatherRegion ? 'Update' : 'Locate'),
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
                label: 'Temp',
                value: '${weather!['temperature']} C',
              ),
              _MetricPill(
                icon: CupertinoIcons.wind,
                label: 'Wind',
                value: '${weather!['windspeed']} km/h',
              ),
              _MetricPill(
                icon: CupertinoIcons.location,
                label: 'Place',
                value: weatherLocationLabel,
              ),
            ],
          )
        else
          const Text('No weather data yet.'),
      ],
    );
  }

  Widget _buildNewsCard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(child: Text('Latest local feed')),
            IconButton.filledTonal(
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
        if (!newsLoading && news.isEmpty) const Text('No news feed available.'),
      ],
    );
  }

  Widget _buildRemindersCard() {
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
              child: Text(
                total > 0 && completed == total
                    ? 'All done. The ring is closed.'
                    : 'Close the ring by checking off reminders.',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: reminderController,
                decoration: const InputDecoration(
                  hintText: 'Add reminder...',
                  prefixIcon: Icon(CupertinoIcons.bell),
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
          const Text('No reminders yet.')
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

  Widget _buildHealthCard(double progress) {
    final calories = (stepsToday * 0.045).round();
    final distanceKm = stepsToday * 0.00078;
    final activeMinutes = math.max(0, (stepsToday / 95).round());
    final sleepScore = sleepHours <= 0
        ? 0
        : ((sleepHours / 8.0).clamp(0, 1) * 100).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              healthAvailable
                  ? CupertinoIcons.heart_circle
                  : CupertinoIcons.exclamationmark_shield,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                !healthAvailable
                    ? 'Health Connect is unavailable on this device.'
                    : (healthConnected
                          ? 'Health Connect linked.'
                          : 'Health Connect available, tap Connect.'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            FilledButton.icon(
              onPressed: healthLoading ? null : _connectHealth,
              icon: healthLoading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(CupertinoIcons.link),
              label: const Text('Connect'),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: healthLoading || !healthConnected || !healthAvailable
                  ? null
                  : _refreshHealth,
              icon: const Icon(CupertinoIcons.arrow_clockwise),
              label: const Text('Refresh'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _MetricPill(
              icon: CupertinoIcons.flame,
              label: 'Calories',
              value: '$calories kcal',
            ),
            _MetricPill(
              icon: CupertinoIcons.bolt,
              label: 'Steps',
              value: '$stepsToday',
            ),
            _MetricPill(
              icon: CupertinoIcons.map,
              label: 'Distance',
              value: '${distanceKm.toStringAsFixed(1)} km',
            ),
            _MetricPill(
              icon: CupertinoIcons.timer,
              label: 'Active',
              value: '$activeMinutes min',
            ),
            _MetricPill(
              icon: CupertinoIcons.moon,
              label: 'Sleep',
              value: '${sleepHours.toStringAsFixed(1)} h',
            ),
            _MetricPill(
              icon: CupertinoIcons.star,
              label: 'Sleep score',
              value: '$sleepScore%',
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: workoutGoalController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            hintText: 'Daily steps goal',
            prefixIcon: Icon(CupertinoIcons.flag),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                onPressed: () async {
                  final parsed =
                      int.tryParse(workoutGoalController.text.trim()) ??
                      dailyStepsGoal;
                  setState(() => dailyStepsGoal = math.max(0, parsed));
                  await _saveLocalCards();
                },
                child: const Text('Save goal'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        LinearProgressIndicator(value: progress),
        const SizedBox(height: 6),
        Text(
          dailyStepsGoal <= 0
              ? 'Goal is not set.'
              : '${(progress * 100).toStringAsFixed(0)}% of goal',
        ),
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
  final Widget child;

  @override
  Widget build(BuildContext context) {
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
                  Icon(icon, size: 28, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          subtitle,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Move up',
                    onPressed: canMoveUp ? onMoveUp : null,
                    icon: const Icon(CupertinoIcons.chevron_up),
                  ),
                  const SizedBox(width: 4),
                  IconButton.filledTonal(
                    tooltip: 'Move down',
                    onPressed: canMoveDown ? onMoveDown : null,
                    icon: const Icon(CupertinoIcons.chevron_down),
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
