# Weather App

Weather data is loaded from OpenWeather when the app starts and whenever a city
is searched. The screen shows current conditions, an hourly forecast, a
five-day forecast, and weather details. Temperatures can be viewed in Celsius
or Fahrenheit.

## Run the app

Pass your OpenWeather API key through a Dart define instead of adding it to
source files:

```powershell
flutter run --dart-define=OPENWEATHER_API_KEY=your_api_key
```

In VS Code, add the same define to the Flutter launch configuration's
`toolArgs`. API keys included in a client app can be extracted from its
compiled binary; use a backend proxy and restrict the key for production.

Search for a city by name; adding a country code (for example, `Paris, FR`)
helps distinguish cities with the same name. The app needs an internet
connection and an active OpenWeather API key.
