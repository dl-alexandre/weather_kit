defmodule WeatherKit do
  @moduledoc """
  A small Elixir client for Apple's WeatherKit REST API.

  Functions return ok or error tuples containing typed WeatherKit responses and
  safe WeatherKit errors. Weather dataset payloads retain Apple's original
  field names and values.
  """

  alias WeatherKit.{
    Availability,
    Attribution,
    Client,
    DataSet,
    Error,
    Weather,
    WeatherAlert
  }

  @config_keys [
    :team_id,
    :key_id,
    :service_id,
    :private_key,
    :private_key_path,
    :base_url,
    :token_ttl_seconds,
    :req_options
  ]

  @weather_options [
    :language,
    :timezone,
    :data_sets,
    :country,
    :current_as_of,
    :daily_start,
    :daily_end,
    :hourly_start,
    :hourly_end
  ]

  @default_data_sets [:current_weather, :forecast_daily, :forecast_hourly]
  @uuid ~r/\A[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89aAbB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}\z/
  @language ~r/\A[a-zA-Z]{2,3}(?:-[a-zA-Z0-9]{2,8})*\z/

  @doc """
  Fetch the requested weather data for a coordinate.

  The default datasets are current weather, daily forecast, and hourly
  forecast. Add the weather_alerts dataset and pass country to include
  available weather alerts. The API requires a timezone; this client defaults
  it to UTC.
  """
  @spec weather(number(), number(), keyword()) :: {:ok, Weather.t()} | {:error, Error.t()}
  def weather(latitude, longitude, opts \\ []) do
    with :ok <- validate_options(opts, @weather_options),
         :ok <- validate_coordinate(latitude, :latitude, -90, 90),
         :ok <- validate_coordinate(longitude, :longitude, -180, 180),
         {:ok, language} <- language(opts),
         {:ok, timezone} <- timezone(opts),
         {:ok, datasets} <- data_sets(opts),
         {:ok, country} <- country(opts, Enum.member?(datasets, "weatherAlerts")),
         {:ok, dates} <- weather_dates(opts),
         params <- weather_params(datasets, country, timezone, dates),
         path <- weather_path(language, latitude, longitude),
         {:ok, response} <- Client.get(path, params, opts),
         {:ok, weather} <- weather_response(response) do
      {:ok, weather}
    end
  end

  @doc """
  Ask which WeatherKit data sets are available for a coordinate.

  Apple documents the ISO alpha-2 country query parameter as required for this
  endpoint.
  """
  @spec availability(number(), number(), keyword()) ::
          {:ok, Availability.t()} | {:error, Error.t()}
  def availability(latitude, longitude, opts \\ []) do
    with :ok <- validate_options(opts, [:country]),
         :ok <- validate_coordinate(latitude, :latitude, -90, 90),
         :ok <- validate_coordinate(longitude, :longitude, -180, 180),
         {:ok, country} <- country(opts, true),
         path <- "/api/v1/availability/#{coordinate(latitude)}/#{coordinate(longitude)}",
         {:ok, response} <- Client.get(path, %{"country" => country}, opts),
         {:ok, availability} <- availability_response(response) do
      {:ok, availability}
    end
  end

  @doc """
  Fetch the full, localized details for an active weather alert UUID.

  The returned alert preserves the source's original message text and includes
  Apple's details URL for display.
  """
  @spec weather_alert(String.t(), keyword()) :: {:ok, WeatherAlert.t()} | {:error, Error.t()}
  def weather_alert(id, opts \\ []) do
    with :ok <- validate_options(opts, [:language]),
         :ok <- validate_uuid(id),
         {:ok, language} <- language(opts),
         path <- "/api/v1/weatherAlert/#{language}/#{id}",
         {:ok, response} <- Client.get(path, %{}, opts),
         {:ok, alert} <- alert_response(response) do
      {:ok, alert}
    end
  end

  @doc """
  Fetch WeatherKit's localized Apple Weather logo attribution assets.

  Apple's response contains partial image URLs; prepend the WeatherKit origin
  when constructing image URLs.
  """
  @spec attribution(keyword()) :: {:ok, Attribution.t()} | {:error, Error.t()}
  def attribution(opts \\ []) do
    with :ok <- validate_options(opts, [:language]),
         {:ok, language} <- language(opts),
         {:ok, response} <- Client.get("/attribution/#{language}", %{}, opts),
         {:ok, attribution} <- attribution_response(response) do
      {:ok, attribution}
    end
  end

  @doc "Return the documented datasets accepted by the weather endpoint."
  @spec datasets() :: [DataSet.t()]
  def datasets, do: DataSet.all()

  defp validate_options(opts, extra_keys) do
    if Keyword.keyword?(opts) do
      unknown = Keyword.keys(opts) -- (@config_keys ++ extra_keys)

      if unknown == [] do
        :ok
      else
        {:error, Error.validation(:options, "unsupported options: #{inspect(unknown)}")}
      end
    else
      {:error, Error.validation(:options, "must be a keyword list")}
    end
  end

  defp validate_coordinate(value, _field, min, max)
       when is_number(value) and value >= min and value <= max,
       do: :ok

  defp validate_coordinate(_value, field, min, max) do
    {:error, Error.validation(field, "must be a number between #{min} and #{max}")}
  end

  defp language(opts) do
    value = Keyword.get(opts, :language, "en")

    if is_binary(value) and Regex.match?(@language, value) do
      {:ok, value}
    else
      {:error, Error.validation(:language, "must be a valid language tag")}
    end
  end

  defp timezone(opts) do
    value = Keyword.get(opts, :timezone, "UTC")

    if is_binary(value) and Regex.match?(~r/\A[A-Za-z0-9_+.-]+(?:\/[A-Za-z0-9_+.-]+)*\z/, value) do
      {:ok, value}
    else
      {:error, Error.validation(:timezone, "must be a non-empty timezone identifier")}
    end
  end

  defp country(opts, required?) do
    value = Keyword.get(opts, :country)

    cond do
      is_nil(value) and required? ->
        {:error, Error.validation(:country, "an ISO alpha-2 country code is required")}

      is_nil(value) ->
        {:ok, nil}

      is_binary(value) and Regex.match?(~r/\A[a-zA-Z]{2}\z/, value) ->
        {:ok, String.upcase(value)}

      true ->
        {:error, Error.validation(:country, "must be an ISO alpha-2 country code")}
    end
  end

  defp data_sets(opts) do
    values = Keyword.get(opts, :data_sets, @default_data_sets)

    if is_list(values) and values != [] do
      values
      |> Enum.reduce_while({:ok, []}, fn value, {:ok, acc} ->
        case dataset_name(value) do
          {:ok, name} ->
            {:cont, {:ok, [name | acc]}}

          :error ->
            {:halt, {:error, Error.validation(:data_sets, "contains an unsupported dataset")}}
        end
      end)
      |> case do
        {:ok, names} -> {:ok, names |> Enum.reverse() |> Enum.uniq()}
        error -> error
      end
    else
      {:error, Error.validation(:data_sets, "must be a non-empty list")}
    end
  end

  defp dataset_name(value) when is_atom(value) do
    if value in DataSet.all(), do: {:ok, DataSet.to_api_name(value)}, else: :error
  end

  defp dataset_name(value) when is_binary(value) do
    case DataSet.parse(value) do
      {:ok, _dataset} -> {:ok, value}
      :error -> :error
    end
  end

  defp dataset_name(_value), do: :error

  defp weather_dates(opts) do
    with {:ok, current_as_of} <- date_option(opts, :current_as_of),
         {:ok, daily_start, daily_start_value} <- date_option_with_value(opts, :daily_start),
         {:ok, daily_end, daily_end_value} <- date_option_with_value(opts, :daily_end),
         {:ok, hourly_start, hourly_start_value} <- date_option_with_value(opts, :hourly_start),
         {:ok, hourly_end, hourly_end_value} <- date_option_with_value(opts, :hourly_end),
         :ok <- validate_date_order(:daily_start, daily_start_value, :daily_end, daily_end_value),
         :ok <-
           validate_date_order(
             :hourly_start,
             hourly_start_value,
             :hourly_end,
             hourly_end_value
           ) do
      {:ok,
       %{
         "currentAsOf" => current_as_of,
         "dailyStart" => daily_start,
         "dailyEnd" => daily_end,
         "hourlyStart" => hourly_start,
         "hourlyEnd" => hourly_end
       }}
    end
  end

  defp date_option(opts, key) do
    case date_option_with_value(opts, key) do
      {:ok, encoded, _value} -> {:ok, encoded}
      error -> error
    end
  end

  defp date_option_with_value(opts, key) do
    case Keyword.fetch(opts, key) do
      :error ->
        {:ok, nil, nil}

      {:ok, %DateTime{} = value} ->
        {:ok, DateTime.to_iso8601(value), value}

      {:ok, value} when is_binary(value) ->
        case DateTime.from_iso8601(value) do
          {:ok, datetime, _offset} -> {:ok, DateTime.to_iso8601(datetime), datetime}
          {:error, _reason} -> {:error, Error.validation(key, "must be an ISO 8601 date-time")}
        end

      {:ok, _value} ->
        {:error, Error.validation(key, "must be a DateTime or ISO 8601 date-time string")}
    end
  end

  defp validate_date_order(_start_key, nil, _end_key, _end_value), do: :ok
  defp validate_date_order(_start_key, _start_value, _end_key, nil), do: :ok

  defp validate_date_order(start_key, start_value, end_key, end_value) do
    if DateTime.compare(start_value, end_value) in [:lt, :eq] do
      :ok
    else
      {:error, Error.validation(end_key, "must not be earlier than #{inspect(start_key)}")}
    end
  end

  defp weather_params(datasets, country, timezone, dates) do
    %{"dataSets" => Enum.join(datasets, ","), "timezone" => timezone}
    |> maybe_put("countryCode", country)
    |> Map.merge(Map.reject(dates, fn {_key, value} -> is_nil(value) end))
  end

  defp weather_path(language, latitude, longitude) do
    "/api/v1/weather/#{language}/#{coordinate(latitude)}/#{coordinate(longitude)}"
  end

  defp coordinate(value) when is_integer(value), do: Integer.to_string(value)
  defp coordinate(value) when is_float(value), do: Float.to_string(value)

  defp validate_uuid(id) when is_binary(id) do
    if Regex.match?(@uuid, id) do
      :ok
    else
      {:error, Error.validation(:id, "must be a UUID")}
    end
  end

  defp validate_uuid(_id), do: {:error, Error.validation(:id, "must be a UUID")}

  defp weather_response(%{} = response), do: {:ok, Weather.from_map(response)}
  defp weather_response(_response), do: {:error, Error.invalid_response()}

  defp availability_response(response) when is_list(response) do
    case Availability.from_list(response) do
      {:ok, availability} -> {:ok, availability}
      :error -> {:error, Error.invalid_response()}
    end
  end

  defp availability_response(_response), do: {:error, Error.invalid_response()}

  defp alert_response(%{} = response), do: {:ok, WeatherAlert.from_map(response)}
  defp alert_response(_response), do: {:error, Error.invalid_response()}

  defp attribution_response(%{} = response), do: {:ok, Attribution.from_map(response)}
  defp attribution_response(_response), do: {:error, Error.invalid_response()}

  defp maybe_put(map, _key, nil), do: map
  defp maybe_put(map, key, value), do: Map.put(map, key, value)
end
