defmodule WeatherKitTest do
  use ExUnit.Case, async: false

  setup do
    bypass = Bypass.open()
    private_key = WeatherKit.TestKey.generate_private_key()
    original_env = Application.get_all_env(:weather_kit)

    Application.put_all_env(
      weather_kit: [
        team_id: "TEAM123456",
        key_id: "KEY1234567",
        service_id: "com.example.weather",
        private_key: private_key,
        base_url: "http://localhost:#{bypass.port}",
        req_options: [retry: false]
      ]
    )

    on_exit(fn -> Application.put_all_env(weather_kit: original_env) end)

    {:ok, bypass: bypass, private_key: private_key}
  end

  test "fetches current and forecast datasets with the correct path, query, and signed bearer token",
       %{
         bypass: bypass,
         private_key: private_key
       } do
    Bypass.expect_once(bypass, fn conn ->
      assert conn.method == "GET"
      assert conn.request_path == "/api/v1/weather/en/37.323/-122.032"
      query = Plug.Conn.fetch_query_params(conn).query_params
      assert query["timezone"] == "America/Los_Angeles"
      assert query["countryCode"] == "US"
      assert query["dataSets"] == "currentWeather,forecastDaily"

      [authorization] = Plug.Conn.get_req_header(conn, "authorization")
      assert String.starts_with?(authorization, "Bearer ")
      token = String.replace_prefix(authorization, "Bearer ", "")
      key = JOSE.JWK.from_pem(private_key)
      assert {true, _jwt, _jws} = JOSE.JWT.verify_strict(key, ["ES256"], token)

      json(conn, 200, %{
        "currentWeather" => %{"temperature" => 21.5},
        "forecastDaily" => %{"days" => [%{"forecastStart" => "2026-12-18T00:00:00Z"}]},
        "metadata" => %{"latitude" => 37.323, "longitude" => -122.032}
      })
    end)

    assert {:ok, %WeatherKit.Weather{} = weather} =
             WeatherKit.weather(37.323, -122.032,
               country: "us",
               timezone: "America/Los_Angeles",
               data_sets: [:current_weather, :forecast_daily]
             )

    assert weather.current_weather["temperature"] == 21.5
    assert length(weather.forecast_daily["days"]) == 1
    assert weather.raw["metadata"]["latitude"] == 37.323
  end

  test "fetches available datasets with the required country parameter", %{bypass: bypass} do
    Bypass.expect_once(bypass, fn conn ->
      query = Plug.Conn.fetch_query_params(conn).query_params
      assert conn.request_path == "/api/v1/availability/37/-122"
      assert query["country"] == "CA"
      json(conn, 200, ["currentWeather", "forecastHourly"])
    end)

    assert {:ok, %WeatherKit.Availability{data_sets: datasets}} =
             WeatherKit.availability(37, -122, country: "ca")

    assert :current_weather in datasets
    assert :forecast_hourly in datasets
  end

  test "fetches a detailed alert and preserves official fields", %{bypass: bypass} do
    alert_id = "9bdc1b9b-9517-4a1c-8fe1-2b1280c25d51"

    Bypass.expect_once(bypass, fn conn ->
      assert conn.request_path == "/api/v1/weatherAlert/fr/#{alert_id}"

      json(conn, 200, %{
        "id" => alert_id,
        "source" => "National Weather Service",
        "detailsUrl" => "https://weatherkit.apple.com/weatherAlerts/id",
        "messages" => [%{"text" => "Official alert text"}],
        "severity" => "severe"
      })
    end)

    assert {:ok, %WeatherKit.WeatherAlert{} = alert} =
             WeatherKit.weather_alert(alert_id, language: "fr")

    assert alert.source == "National Weather Service"
    assert alert.details_url == "https://weatherkit.apple.com/weatherAlerts/id"
    assert alert.messages == [%{"text" => "Official alert text"}]
    assert alert.raw["messages"] == alert.messages
  end

  test "fetches localized attribution data", %{bypass: bypass} do
    Bypass.expect_once(bypass, fn conn ->
      assert conn.request_path == "/attribution/en"

      json(conn, 200, %{
        "serviceName" => "Weather",
        "logoDark@2x" => "/assets/weather/dark@2x.png"
      })
    end)

    assert {:ok, %WeatherKit.Attribution{} = attribution} = WeatherKit.attribution()
    assert attribution.service_name == "Weather"
    assert attribution.logo_dark_2x == "/assets/weather/dark@2x.png"
  end

  test "per-call credentials and endpoint override application configuration" do
    override_bypass = Bypass.open()
    override_key = WeatherKit.TestKey.generate_private_key()

    Bypass.expect_once(override_bypass, fn conn ->
      [authorization] = Plug.Conn.get_req_header(conn, "authorization")
      token = String.replace_prefix(authorization, "Bearer ", "")

      assert {true, _jwt, _jws} =
               JOSE.JWT.verify_strict(JOSE.JWK.from_pem(override_key), ["ES256"], token)

      json(conn, 200, %{"currentWeather" => %{"temperature" => 18.0}})
    end)

    assert {:ok, %WeatherKit.Weather{current_weather: %{"temperature" => 18.0}}} =
             WeatherKit.weather(10, 20,
               team_id: "OVER123456",
               key_id: "NEWKEY1234",
               service_id: "org.example.override",
               private_key: override_key,
               base_url: "http://localhost:#{override_bypass.port}"
             )
  end

  test "returns a structured HTTP error with bearer tokens redacted", %{bypass: bypass} do
    Bypass.expect_once(bypass, fn conn ->
      [authorization] = Plug.Conn.get_req_header(conn, "authorization")

      json(conn, 401, %{
        "errors" => [
          %{
            "code" => "AUTH_FAILED",
            "title" => "Invalid developer token",
            "detail" => "Rejected " <> authorization
          }
        ]
      })
    end)

    assert {:error, %WeatherKit.Error{kind: :authentication, status: 401} = error} =
             WeatherKit.weather(37, -122)

    assert error.code == "AUTH_FAILED"
    assert error.details.detail == "Rejected Bearer [REDACTED]"
    refute error.details.detail =~ "TEAM123456"
  end

  test "does not follow redirects", %{bypass: bypass} do
    Bypass.expect_once(bypass, fn conn ->
      conn
      |> Plug.Conn.put_resp_header("location", "https://example.invalid/collect")
      |> Plug.Conn.resp(302, "")
    end)

    assert {:error, %WeatherKit.Error{kind: :http, status: 302}} =
             WeatherKit.weather(37, -122)
  end

  test "returns safe transport and validation errors", %{bypass: bypass} do
    Bypass.down(bypass)

    assert {:error, %WeatherKit.Error{kind: :transport} = transport_error} =
             WeatherKit.weather(37, -122)

    refute inspect(transport_error) =~ "Bearer"

    assert {:error, %WeatherKit.Error{kind: :validation, message: message}} =
             WeatherKit.weather(91, -122)

    assert message =~ "latitude"

    assert {:error, %WeatherKit.Error{kind: :validation}} =
             WeatherKit.availability(37, -122)
  end

  test "rejects invalid date ranges and unsupported options before sending requests" do
    assert {:error, %WeatherKit.Error{kind: :validation, message: message}} =
             WeatherKit.weather(37, -122,
               daily_start: "2026-12-19T00:00:00Z",
               daily_end: "2026-12-18T00:00:00Z"
             )

    assert message =~ "daily_end"

    assert {:error, %WeatherKit.Error{kind: :validation}} =
             WeatherKit.weather(37, -122, unknown: true)

    assert {:error, %WeatherKit.Error{kind: :validation}} =
             WeatherKit.weather(37, -122, timezone: "America/Los Angeles")
  end

  test "rejects non-loopback HTTP base URL overrides" do
    assert {:error, %WeatherKit.Error{kind: :configuration}} =
             WeatherKit.weather(37, -122,
               base_url: "http://example.com",
               team_id: "TEAM123456",
               key_id: "KEY1234567",
               service_id: "com.example.weather",
               private_key: WeatherKit.TestKey.generate_private_key()
             )
  end

  defp json(conn, status, body) do
    conn
    |> Plug.Conn.put_resp_content_type("application/json")
    |> Plug.Conn.resp(status, Jason.encode!(body))
  end
end
