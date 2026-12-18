# WeatherKit

An Elixir client for Apple's [WeatherKit REST API](https://developer.apple.com/documentation/weatherkitrestapi). It supports current and forecast datasets, location availability, alert summaries and detail, and the required attribution assets.

## Installation

Add the package to your dependencies:

~~~elixir
defp deps do
  [
    {:weather_kit, "~> 0.1.0"}
  ]
end
~~~

## Configuration

Create a WeatherKit key and Service ID in your Apple Developer account. Configure the package in config/runtime.exs:

~~~elixir
config :weather_kit,
  team_id: System.fetch_env!("APPLE_TEAM_ID"),
  key_id: System.fetch_env!("WEATHERKIT_KEY_ID"),
  service_id: System.fetch_env!("WEATHERKIT_SERVICE_ID"),
  private_key_path: System.fetch_env!("WEATHERKIT_PRIVATE_KEY_PATH")
~~~

You can also pass the PEM text with private_key instead of private_key_path. Do not commit the private key. The client creates ES256 developer tokens with the WeatherKit-specific header and claims; their default lifetime is one hour. Token lifetimes can be overridden with any positive token_ttl_seconds value.

Every API function accepts per-call overrides. base_url defaults to [weatherkit.apple.com](https://weatherkit.apple.com); custom endpoints must use HTTPS. Plain HTTP is accepted only for localhost test servers. req_options supports selected Req transport settings such as timeouts and retries; request headers, base URLs, and redirect behavior cannot be changed through it.

## Weather and forecasts

The default request asks for current conditions, the daily forecast, and the hourly forecast. The timezone defaults to UTC.

~~~elixir
{:ok, weather} =
  WeatherKit.weather(37.323, -122.032,
    language: "en",
    timezone: "America/Los_Angeles",
    country: "US",
    data_sets: [:current_weather, :forecast_daily, :forecast_hourly]
  )

weather.current_weather
weather.forecast_daily
weather.forecast_hourly
~~~

The documented dataset atoms are :current_weather, :forecast_daily, :forecast_hourly, :forecast_next_hour, and :weather_alerts. Their REST names are available from WeatherKit.datasets/0. Date options accept DateTime values or ISO 8601 strings:

~~~elixir
WeatherKit.weather(37.323, -122.032,
  data_sets: [:forecast_hourly],
  hourly_start: "2026-12-18T08:00:00-08:00",
  hourly_end: "2026-12-19T08:00:00-08:00",
  timezone: "America/Los_Angeles"
)
~~~

Weather response fields are typed at the top level in WeatherKit.Weather. Dataset values remain maps with Apple's original camelCase keys, and the complete response is available in weather.raw.

## Dataset availability

Apple requires an ISO alpha-2 country parameter for availability:

~~~elixir
{:ok, available} = WeatherKit.availability(37.323, -122.032, country: "US")
available.data_sets
~~~

## Weather alerts

Request :weather_alerts together with a country to receive active alert summaries for a location. Get the full alert using its UUID:

~~~elixir
{:ok, weather} =
  WeatherKit.weather(37.323, -122.032,
    data_sets: [:weather_alerts],
    country: "US",
    timezone: "America/Los_Angeles"
  )

alerts = get_in(weather.weather_alerts, ["alerts"])
alert_id = hd(alerts)["id"]

{:ok, alert} = WeatherKit.weather_alert(alert_id, language: "en")
alert.source
alert.messages
alert.details_url
~~~

Preserve the official alert text as returned. Apple requires the alert source and Apple's details link when displaying alerts.

## Attribution

~~~elixir
{:ok, attribution} = WeatherKit.attribution(language: "en")
attribution.service_name
attribution.logo_dark_2x
~~~

The logo URLs are partial paths. Join them to [weatherkit.apple.com](https://weatherkit.apple.com) when loading the images. Follow Apple's [attribution requirements](https://developer.apple.com/weatherkit/#attribution-requirements) whenever you display WeatherKit data.

## Overrides and errors

Per-call options override application configuration:

~~~elixir
WeatherKit.weather(37.323, -122.032,
  team_id: "ABC123DEFG",
  key_id: "HIJ123KLMN",
  service_id: "com.example.weather",
  private_key: pem,
  base_url: "https://weatherkit.apple.com"
)
~~~

Calls return ok or error tuples containing a WeatherKit response or WeatherKit.Error. Errors include a kind, an HTTP status when applicable, a safe message, and selected redacted API error details. Authorization tokens and private key data are not included. Requests do not follow redirects and do not cache weather responses.

~~~elixir
case WeatherKit.weather(37.323, -122.032) do
  {:ok, weather} ->
    weather.current_weather

  {:error, %WeatherKit.Error{kind: :validation, message: message}} ->
    IO.puts("Check the request: #{message}")

  {:error, %WeatherKit.Error{status: 401} = error} ->
    IO.puts("WeatherKit rejected the developer token: #{error.message}")

  {:error, error} ->
    IO.inspect(error)
end
~~~

WeatherKit is not intended for emergency or life-saving services. Apple's terms also limit caching, bulk downloads, and the use or redistribution of weather data. See Apple's [WeatherKit terms](https://developer.apple.com/support/terms/apple-developer-program-license-agreement/).

## License

MIT
