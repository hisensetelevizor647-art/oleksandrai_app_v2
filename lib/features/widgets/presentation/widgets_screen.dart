import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/providers/app_bootstrap_provider.dart';

class WidgetsScreen extends ConsumerStatefulWidget {
  const WidgetsScreen({super.key});

  @override
  ConsumerState<WidgetsScreen> createState() => _WidgetsScreenState();
}

class _WidgetsScreenState extends ConsumerState<WidgetsScreen> {
  static const _widgetsChannel = MethodChannel('ai.oleksandrai.app/widgets');

  final cityController = TextEditingController(text: 'Kyiv');
  final reminderController = TextEditingController();
  final workoutGoalController = TextEditingController();

  bool weatherLoading = false;
  bool newsLoading = false;
  bool healthLoading = false;

  bool healthAvailable = false;
  bool healthConnected = false;
  int stepsToday = 0;
  double sleepHours = 0;
  int dailyStepsGoal = 8000;

  Map<String, dynamic>? weather;
  List<Map<String, dynamic>> news = const [];
  List<String> reminders = const [];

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
    final rawGoal = await storage.getString('oa_widget_steps_goal_v1');
    if (rawReminders != null && rawReminders.isNotEmpty) {
      final decoded = jsonDecode(rawReminders);
      if (decoded is List) {
        reminders = decoded.map((item) => item.toString()).toList();
      }
    }
    dailyStepsGoal = int.tryParse(rawGoal ?? '') ?? dailyStepsGoal;
    workoutGoalController.text = '$dailyStepsGoal';
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _saveLocalCards() async {
    final storage = ref.read(appStorageProvider);
    await storage.setString('oa_widget_reminders_v1', jsonEncode(reminders));
    await storage.setString('oa_widget_steps_goal_v1', '$dailyStepsGoal');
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
        : '$temperature°C · $wind km/h';
    final remindersText = reminders.isEmpty
        ? 'No reminders'
        : '${reminders.length} reminders';
    final healthText = !healthAvailable
        ? 'Health Connect unavailable'
        : (!healthConnected
              ? 'Tap to connect'
              : 'Steps $stepsToday · Sleep ${sleepHours.toStringAsFixed(1)}h');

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
    final city = cityController.text.trim();
    if (city.isEmpty) {
      return;
    }

    setState(() => weatherLoading = true);
    try {
      final settings = ref.read(apiSettingsProvider).value;
      final nominatim =
          settings?.endpoints['nominatimSearch'] ??
          'https://nominatim.openstreetmap.org/search';
      final meteo =
          settings?.endpoints['openMeteo'] ??
          'https://api.open-meteo.com/v1/forecast';
      final client = ref.read(retryingHttpClientProvider);

      final geoRes = await client.get(
        nominatim,
        headers: {'User-Agent': 'oleksandrai-app'},
        queryParameters: {'format': 'json', 'limit': '1', 'q': city},
      );

      if ((geoRes.statusCode ?? 500) < 200 ||
          (geoRes.statusCode ?? 500) >= 300) {
        throw Exception('Geo request failed (${geoRes.statusCode})');
      }

      final geoData = _decodeToList(geoRes.data);
      if (geoData.isEmpty) {
        throw Exception('City not found');
      }

      final first = geoData.first;
      final lat = (first['lat'] ?? '').toString();
      final lon = (first['lon'] ?? '').toString();

      final weatherRes = await client.get(
        meteo,
        queryParameters: {
          'latitude': lat,
          'longitude': lon,
          'current_weather': 'true',
        },
      );

      if ((weatherRes.statusCode ?? 500) < 200 ||
          (weatherRes.statusCode ?? 500) >= 300) {
        throw Exception('Weather request failed (${weatherRes.statusCode})');
      }

      final decoded = _decodeToMap(weatherRes.data);
      setState(
        () => weather = decoded['current_weather'] as Map<String, dynamic>?,
      );
      await _syncHomeWidgets();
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

  @override
  Widget build(BuildContext context) {
    final progress = dailyStepsGoal <= 0
        ? 0.0
        : (stepsToday / dailyStepsGoal).clamp(0, 1).toDouble();

    return RefreshIndicator(
      onRefresh: () async {
        await _loadWeather();
        await _loadNews();
        if (healthConnected) {
          await _refreshHealth();
        }
      },
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Weather Widget'),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: cityController,
                          decoration: const InputDecoration(hintText: 'City'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton(
                        onPressed: weatherLoading ? null : _loadWeather,
                        child: weatherLoading
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Update'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (weather != null)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Temperature: ${weather!['temperature']} C'),
                        Text('Wind: ${weather!['windspeed']} km/h'),
                      ],
                    )
                  else
                    const Text('No weather data yet.'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text('News Widget'),
                      const Spacer(),
                      IconButton(
                        onPressed: newsLoading ? null : _loadNews,
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                    ],
                  ),
                  if (newsLoading)
                    const Padding(
                      padding: EdgeInsets.all(8),
                      child: LinearProgressIndicator(),
                    ),
                  ...news.map(
                    (item) => ListTile(
                      dense: true,
                      title: Text((item['title'] ?? '').toString()),
                      subtitle: Text((item['pubDate'] ?? '').toString()),
                    ),
                  ),
                  if (!newsLoading && news.isEmpty)
                    const Text('No news feed available.'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Reminders Widget'),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: reminderController,
                          decoration: const InputDecoration(
                            hintText: 'Add reminder...',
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
                        icon: const Icon(Icons.add_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (reminders.isEmpty)
                    const Text('No reminders yet.')
                  else
                    ...reminders.map(
                      (item) => ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.checklist_rounded),
                        title: Text(item),
                        trailing: IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () async {
                            setState(() {
                              reminders = [...reminders]..remove(item);
                            });
                            await _saveLocalCards();
                          },
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Workout / Health Widget'),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        healthAvailable
                            ? Icons.favorite_rounded
                            : Icons.health_and_safety_outlined,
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
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.link_rounded),
                        label: const Text('Connect'),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed:
                            healthLoading ||
                                !healthConnected ||
                                !healthAvailable
                            ? null
                            : _refreshHealth,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Refresh'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('Steps today: $stepsToday'),
                  Text('Sleep (last 24h): ${sleepHours.toStringAsFixed(1)} h'),
                  const SizedBox(height: 10),
                  TextField(
                    controller: workoutGoalController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      hintText: 'Daily steps goal',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: () async {
                            final parsed =
                                int.tryParse(
                                  workoutGoalController.text.trim(),
                                ) ??
                                dailyStepsGoal;
                            setState(
                              () => dailyStepsGoal = math.max(0, parsed),
                            );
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
              ),
            ),
          ),
        ],
      ),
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
}
