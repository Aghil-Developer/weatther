import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

abstract interface class WeatherService {
  Future<WeatherData> fetchByCity(String city);

  void close();
}

class OpenWeatherService implements WeatherService {
  OpenWeatherService({required this.apiKey, http.Client? client})
    : _client = client ?? http.Client();

  final String apiKey;
  final http.Client _client;

  @override
  Future<WeatherData> fetchByCity(String city) async {
    if (apiKey.trim().isEmpty) {
      throw const WeatherException(
        'OpenWeather API key is missing. Run the app with '
        '--dart-define=OPENWEATHER_API_KEY=your_api_key.',
      );
    }

    final normalizedCity = city.trim();
    if (normalizedCity.isEmpty) {
      throw const WeatherException('Enter a city name to search.');
    }

    try {
      final currentUri = _buildUri('/weather', normalizedCity);
      final forecastUri = _buildUri('/forecast', normalizedCity);
      final responses = await Future.wait([
        _client.get(currentUri).timeout(const Duration(seconds: 15)),
        _client.get(forecastUri).timeout(const Duration(seconds: 15)),
      ]);

      final currentJson = _decodeResponse(responses[0]);
      final forecastJson = _decodeResponse(responses[1]);
      return WeatherData.fromJson(currentJson, forecastJson);
    } on WeatherException {
      rethrow;
    } on TimeoutException {
      throw const WeatherException(
        'Weather request timed out. Check your connection and try again.',
      );
    } on http.ClientException {
      throw const WeatherException(
        'Could not connect to the weather service. Check your internet connection.',
      );
    } on FormatException {
      throw const WeatherException(
        'The weather service returned an unreadable response.',
      );
    }
  }

  Uri _buildUri(String path, String city) => Uri.https(
    'api.openweathermap.org',
    '/data/2.5$path',
    {'q': city, 'appid': apiKey, 'units': 'metric'},
  );

  Map<String, dynamic> _decodeResponse(http.Response response) {
    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const WeatherException(
        'The weather service returned an unreadable response.',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const WeatherException(
        'The weather service returned an unexpected response.',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final code = decoded['cod']?.toString();
      if (response.statusCode == 401 || code == '401') {
        throw const WeatherException(
          'The OpenWeather API key was rejected. Check that it is valid and active.',
        );
      }
      if (response.statusCode == 404 || code == '404') {
        throw const WeatherException(
          'City not found. Try a city name with its country, e.g. Paris, FR.',
        );
      }
      throw WeatherException(
        decoded['message'] is String
            ? decoded['message'] as String
            : 'Could not load weather (HTTP ${response.statusCode}).',
      );
    }
    return decoded;
  }

  @override
  void close() => _client.close();
}

class WeatherException implements Exception {
  const WeatherException(this.message);

  final String message;

  @override
  String toString() => message;
}

class WeatherData {
  const WeatherData({
    required this.city,
    required this.country,
    required this.temperatureC,
    required this.feelsLikeC,
    required this.condition,
    required this.conditionId,
    required this.humidity,
    required this.windSpeedMetersPerSecond,
    required this.visibilityMeters,
    required this.pressureHpa,
    required this.hourly,
    required this.daily,
  });

  final String city;
  final String country;
  final double temperatureC;
  final double feelsLikeC;
  final String condition;
  final int conditionId;
  final int humidity;
  final double windSpeedMetersPerSecond;
  final int visibilityMeters;
  final int pressureHpa;
  final List<HourlyWeather> hourly;
  final List<DailyWeather> daily;

  factory WeatherData.fromJson(
    Map<String, dynamic> current,
    Map<String, dynamic> forecast,
  ) {
    final weather = _mapAt(current, 'weather', 0);
    final main = _mapAt(current, 'main');
    final wind = _mapAt(current, 'wind');
    final sys = _mapAt(current, 'sys');
    final city = current['name'];
    if (city is! String || city.trim().isEmpty) {
      throw const WeatherException(
        'The weather response did not include a city.',
      );
    }

    final timezoneOffset = _number(current['timezone'], fallback: 0).round();
    final forecastItems = forecast['list'];
    if (forecastItems is! List) {
      throw const WeatherException(
        'The forecast response did not include forecast data.',
      );
    }

    final hourly = <HourlyWeather>[];
    final dailyByDate = <String, _DailyAccumulator>{};
    for (final item in forecastItems) {
      if (item is! Map<String, dynamic>) continue;
      final itemMain = item['main'];
      final itemWeather = item['weather'];
      final timestamp = item['dt'];
      if (itemMain is! Map<String, dynamic> ||
          itemWeather is! List ||
          itemWeather.isEmpty ||
          itemWeather.first is! Map<String, dynamic> ||
          timestamp is! num) {
        continue;
      }
      final conditionData = itemWeather.first as Map<String, dynamic>;
      final localTime = DateTime.fromMillisecondsSinceEpoch(
        timestamp.toInt() * 1000,
        isUtc: true,
      ).add(Duration(seconds: timezoneOffset));
      final temperature = _number(itemMain['temp']);
      final condition = _string(conditionData['main'], fallback: 'Unknown');
      final conditionId = _number(conditionData['id']).toInt();
      if (hourly.length < 6) {
        hourly.add(
          HourlyWeather(
            time: localTime,
            temperatureC: temperature,
            conditionId: conditionId,
          ),
        );
      }

      final key =
          '${localTime.year}-${localTime.month.toString().padLeft(2, '0')}-'
          '${localTime.day.toString().padLeft(2, '0')}';
      final accumulator = dailyByDate.putIfAbsent(
        key,
        () => _DailyAccumulator(localTime, condition, conditionId),
      );
      accumulator.add(temperature, condition, conditionId);
    }
    if (hourly.isEmpty || dailyByDate.isEmpty) {
      throw const WeatherException(
        'The weather service did not return a usable forecast.',
      );
    }

    return WeatherData(
      city: city.trim(),
      country: _string(sys['country'], fallback: ''),
      temperatureC: _number(main['temp']),
      feelsLikeC: _number(main['feels_like']),
      condition: _string(weather['description'], fallback: 'Unknown'),
      conditionId: _number(weather['id']).toInt(),
      humidity: _number(main['humidity']).round(),
      windSpeedMetersPerSecond: _number(wind['speed']),
      visibilityMeters: _number(current['visibility']).round(),
      pressureHpa: _number(main['pressure']).round(),
      hourly: List.unmodifiable(hourly),
      daily: List.unmodifiable(
        dailyByDate.values.map((day) => day.toDailyWeather()).take(5),
      ),
    );
  }
}

class HourlyWeather {
  const HourlyWeather({
    required this.time,
    required this.temperatureC,
    required this.conditionId,
  });

  final DateTime time;
  final double temperatureC;
  final int conditionId;
}

class DailyWeather {
  const DailyWeather({
    required this.date,
    required this.condition,
    required this.conditionId,
    required this.highC,
    required this.lowC,
  });

  final DateTime date;
  final String condition;
  final int conditionId;
  final double highC;
  final double lowC;
}

class _DailyAccumulator {
  _DailyAccumulator(this.date, this.condition, this.conditionId);

  final DateTime date;
  String condition;
  int conditionId;
  double highC = double.negativeInfinity;
  double lowC = double.infinity;

  void add(double temperature, String nextCondition, int nextConditionId) {
    highC = temperature > highC ? temperature : highC;
    lowC = temperature < lowC ? temperature : lowC;
    if (condition == 'Unknown') {
      condition = nextCondition;
      conditionId = nextConditionId;
    }
  }

  DailyWeather toDailyWeather() => DailyWeather(
    date: date,
    condition: condition,
    conditionId: conditionId,
    highC: highC,
    lowC: lowC,
  );
}

Map<String, dynamic> _mapAt(
  Map<String, dynamic> source,
  String key, [
  int index = 0,
]) {
  final value = source[key];
  if (value is Map<String, dynamic>) return value;
  if (value is List &&
      value.length > index &&
      value[index] is Map<String, dynamic>) {
    return value[index] as Map<String, dynamic>;
  }
  return const {};
}

double _number(Object? value, {double fallback = 0}) =>
    value is num ? value.toDouble() : fallback;

String _string(Object? value, {required String fallback}) =>
    value is String ? value : fallback;
