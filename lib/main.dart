import 'package:material_ui/material_ui.dart';

import 'weather_service.dart';

const String _envOpenWeatherApiKey = String.fromEnvironment(
  'OPENWEATHER_API_KEY',
);
const String _defaultOpenWeatherApiKey = '436ca99137428aad9494c5eb34a2e01c';

void main() {
  runApp(const WeatherApp());
}

class WeatherApp extends StatelessWidget {
  const WeatherApp({super.key, this.weatherService});

  final WeatherService? weatherService;

  @override
  Widget build(BuildContext context) {
    final resolvedApiKey = _envOpenWeatherApiKey.trim().isNotEmpty
        ? _envOpenWeatherApiKey
        : _defaultOpenWeatherApiKey;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Weather',
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0B1026),
      ),
      home: WeatherHome(
        weatherService:
            weatherService ?? OpenWeatherService(apiKey: resolvedApiKey),
      ),
    );
  }
}

class WeatherHome extends StatefulWidget {
  const WeatherHome({super.key, required this.weatherService});

  final WeatherService weatherService;

  @override
  State<WeatherHome> createState() => _WeatherHomeState();
}

class _WeatherHomeState extends State<WeatherHome> {
  final TextEditingController _searchController = TextEditingController();
  WeatherData? _weather;
  String _city = 'San Francisco';
  String _lastRequestedCity = 'San Francisco';
  String? _error;
  bool _isLoading = true;
  bool _isCelsius = true;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _fetchWeather(_city);
  }

  int _displayTemp(double celsius) =>
      (_isCelsius ? celsius : celsius * 9 / 5 + 32).round();

  String get _unit => _isCelsius ? 'C' : 'F';

  Future<void> _fetchWeather(String city) async {
    final requestId = ++_requestId;
    _lastRequestedCity = city;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final weather = await widget.weatherService.fetchByCity(city);
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _weather = weather;
        _city = [
          weather.city,
          if (weather.country.isNotEmpty) weather.country,
        ].join(', ');
        _isLoading = false;
      });
    } on WeatherException catch (error) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _error = error.message;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _error = 'Something went wrong while loading weather data.';
        _isLoading = false;
      });
    }
  }

  void _searchCity() {
    final city = _searchController.text.trim();
    if (city.isEmpty) return;
    _searchController.clear();
    FocusScope.of(context).unfocus();
    _fetchWeather(city);
  }

  @override
  void dispose() {
    _searchController.dispose();
    widget.weatherService.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF111A3D), Color(0xFF080D20), Color(0xFF17113A)],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 900;
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1180),
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      isWide ? 32 : 18,
                      18,
                      isWide ? 32 : 18,
                      32,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _TopBar(
                          controller: _searchController,
                          isCelsius: _isCelsius,
                          onSearch: _searchCity,
                          onUnitChanged: (value) =>
                              setState(() => _isCelsius = value),
                        ),
                        const SizedBox(height: 26),
                        if (_error case final error?)
                          _ErrorCard(
                            message: error,
                            onRetry: () => _fetchWeather(_lastRequestedCity),
                          ),
                        if (_weather case final weather?)
                          _WeatherContent(
                            weather: weather,
                            city: _city,
                            unit: _unit,
                            isWide: isWide,
                            isLoading: _isLoading,
                            displayTemp: _displayTemp,
                          )
                        else if (_isLoading)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 90),
                            child: Center(child: CircularProgressIndicator()),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _WeatherContent extends StatelessWidget {
  const _WeatherContent({
    required this.weather,
    required this.city,
    required this.unit,
    required this.isWide,
    required this.isLoading,
    required this.displayTemp,
  });

  final WeatherData weather;
  final String city;
  final String unit;
  final bool isWide;
  final bool isLoading;
  final int Function(double) displayTemp;

  @override
  Widget build(BuildContext context) {
    final current = _CurrentWeather(
      weather: weather,
      city: city,
      unit: unit,
      displayTemp: displayTemp,
    );
    final forecast = _ForecastCard(
      forecast: weather.daily,
      unit: unit,
      displayTemp: displayTemp,
    );

    return Column(
      children: [
        if (isLoading) const LinearProgressIndicator(minHeight: 2),
        const SizedBox(height: 12),
        if (isWide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 6, child: current),
              const SizedBox(width: 24),
              Expanded(flex: 5, child: forecast),
            ],
          )
        else
          Column(children: [current, const SizedBox(height: 20), forecast]),
        const SizedBox(height: 24),
        _HourlyCard(
          hourly: weather.hourly,
          unit: unit,
          displayTemp: displayTemp,
        ),
        const SizedBox(height: 24),
        _WeatherDetails(weather: weather),
      ],
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0x33FF6464),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x66FF8080)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: Color(0xFFFFA0A0)),
          const SizedBox(width: 12),
          Expanded(child: Text(message)),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

IconData _weatherIcon(int conditionId) {
  if (conditionId >= 200 && conditionId < 300) {
    return Icons.thunderstorm_rounded;
  }
  if (conditionId >= 300 && conditionId < 600) return Icons.grain_rounded;
  if (conditionId >= 600 && conditionId < 700) return Icons.ac_unit_rounded;
  if (conditionId >= 700 && conditionId < 800) return Icons.foggy;
  if (conditionId == 800) return Icons.wb_sunny_rounded;
  return Icons.cloud_rounded;
}

Color _weatherIconColor(int conditionId) {
  if (conditionId == 800) return const Color(0xFFFFD96A);
  if (conditionId >= 200 && conditionId < 700) {
    return const Color(0xFF78AFFF);
  }
  return const Color(0xFFBEC7F5);
}

String _weekday(DateTime date) {
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return days[date.weekday - 1];
}

String _hourLabel(DateTime date) {
  final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
  final suffix = date.hour < 12 ? 'AM' : 'PM';
  return '$hour $suffix';
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.controller,
    required this.isCelsius,
    required this.onSearch,
    required this.onUnitChanged,
  });

  final TextEditingController controller;
  final bool isCelsius;
  final VoidCallback onSearch;
  final ValueChanged<bool> onUnitChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final search = SizedBox(
          height: 48,
          child: TextField(
            controller: controller,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => onSearch(),
            decoration: InputDecoration(
              hintText: 'Search city...',
              hintStyle: const TextStyle(color: Color(0x99FFFFFF)),
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: Color(0xCCFFFFFF),
              ),
              suffixIcon: IconButton(
                onPressed: onSearch,
                tooltip: 'Search',
                icon: const Icon(
                  Icons.arrow_forward_rounded,
                  color: Color(0xCCFFFFFF),
                ),
              ),
              filled: true,
              fillColor: const Color(0x1AFFFFFF),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        );
        final unitToggle = Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: const Color(0x1AFFFFFF),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _UnitButton(
                label: '°C',
                selected: isCelsius,
                onTap: () => onUnitChanged(true),
              ),
              _UnitButton(
                label: '°F',
                selected: !isCelsius,
                onTap: () => onUnitChanged(false),
              ),
            ],
          ),
        );
        return constraints.maxWidth < 520
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [search, const SizedBox(height: 12), unitToggle],
              )
            : Row(
                children: [
                  Expanded(child: search),
                  const SizedBox(width: 12),
                  unitToggle,
                ],
              );
      },
    );
  }
}

class _UnitButton extends StatelessWidget {
  const _UnitButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 42,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF6C63FF) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
    );
  }
}

class _CurrentWeather extends StatelessWidget {
  const _CurrentWeather({
    required this.weather,
    required this.city,
    required this.unit,
    required this.displayTemp,
  });

  final WeatherData weather;
  final String city;
  final String unit;
  final int Function(double) displayTemp;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 270),
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF705CF6), Color(0xFF4A42C9)],
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 28,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.location_on_rounded, size: 20),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        city,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${displayTemp(weather.temperatureC)}°$unit',
                    style: const TextStyle(
                      fontSize: 74,
                      height: 0.95,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -4,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  weather.condition,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Feels like ${displayTemp(weather.feelsLikeC)}°$unit',
                  style: const TextStyle(color: Color(0xCCFFFFFF)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                _weatherIcon(weather.conditionId),
                size: 92,
                color: _weatherIconColor(weather.conditionId),
              ),
              if (weather.daily.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(
                  'H: ${displayTemp(weather.daily.first.highC)}°  '
                  'L: ${displayTemp(weather.daily.first.lowC)}°$unit',
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _HourlyCard extends StatelessWidget {
  const _HourlyCard({
    required this.hourly,
    required this.unit,
    required this.displayTemp,
  });

  final List<HourlyWeather> hourly;
  final String unit;
  final int Function(double) displayTemp;

  @override
  Widget build(BuildContext context) {
    return _GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Today's forecast",
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 118,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: hourly.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final item = hourly[index];
                return Container(
                  width: 92,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: index == 0
                        ? const Color(0x2AFFFFFF)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        index == 0 ? 'Now' : _hourLabel(item.time),
                        style: const TextStyle(color: Color(0xCCFFFFFF)),
                      ),
                      Icon(
                        _weatherIcon(item.conditionId),
                        color: _weatherIconColor(item.conditionId),
                        size: 32,
                      ),
                      Text(
                        '${displayTemp(item.temperatureC)}°$unit',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ForecastCard extends StatelessWidget {
  const _ForecastCard({
    required this.forecast,
    required this.unit,
    required this.displayTemp,
  });

  final List<DailyWeather> forecast;
  final String unit;
  final int Function(double) displayTemp;

  @override
  Widget build(BuildContext context) {
    return _GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '5-day forecast',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          ...forecast.map(
            (item) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 58,
                    child: Text(
                      item.date.day == forecast.first.date.day &&
                              item.date.month == forecast.first.date.month &&
                              item.date.year == forecast.first.date.year
                          ? 'Today'
                          : _weekday(item.date),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  Icon(
                    _weatherIcon(item.conditionId),
                    color: _weatherIconColor(item.conditionId),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      item.condition,
                      style: const TextStyle(color: Color(0xCCFFFFFF)),
                    ),
                  ),
                  Text(
                    '${displayTemp(item.lowC)}°',
                    style: const TextStyle(color: Color(0x99FFFFFF)),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 42,
                    child: Text(
                      '${displayTemp(item.highC)}°$unit',
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeatherDetails extends StatelessWidget {
  const _WeatherDetails({required this.weather});

  final WeatherData weather;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth = constraints.maxWidth < 620
            ? (constraints.maxWidth - 12) / 2
            : (constraints.maxWidth - 36) / 4;
        final details = [
          (
            icon: Icons.water_drop_outlined,
            title: 'Humidity',
            value: '${weather.humidity}%',
            color: const Color(0xFF70C8FF),
          ),
          (
            icon: Icons.air_rounded,
            title: 'Wind',
            value: '${(weather.windSpeedMetersPerSecond * 3.6).round()} km/h',
            color: const Color(0xFFB5A8FF),
          ),
          (
            icon: Icons.visibility_outlined,
            title: 'Visibility',
            value: '${(weather.visibilityMeters / 1000).toStringAsFixed(1)} km',
            color: const Color(0xFFFFCA78),
          ),
          (
            icon: Icons.thermostat_outlined,
            title: 'Pressure',
            value: '${weather.pressureHpa} hPa',
            color: const Color(0xFF82DDB8),
          ),
        ];

        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: details
              .map(
                (item) => SizedBox(
                  width: cardWidth,
                  child: _GlassCard(
                    padding: const EdgeInsets.all(18),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: item.color.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: Icon(item.icon, color: item.color),
                        ),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.title,
                                style: const TextStyle(
                                  color: Color(0x99FFFFFF),
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                item.value,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _GlassCard extends StatelessWidget {
  const _GlassCard({
    required this.child,
    this.padding = const EdgeInsets.all(22),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: const Color(0x16FFFFFF),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0x12FFFFFF)),
      ),
      child: child,
    );
  }
}
