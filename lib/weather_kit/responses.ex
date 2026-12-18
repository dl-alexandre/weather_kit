defmodule WeatherKit.DataSet do
  @moduledoc """
  A WeatherKit REST data set.

  Apple currently documents current weather, daily, hourly, next-hour, and
  weather-alert data sets.
  """

  @type t ::
          :current_weather
          | :forecast_daily
          | :forecast_hourly
          | :forecast_next_hour
          | :weather_alerts

  @values %{
    current_weather: "currentWeather",
    forecast_daily: "forecastDaily",
    forecast_hourly: "forecastHourly",
    forecast_next_hour: "forecastNextHour",
    weather_alerts: "weatherAlerts"
  }

  @doc "Return the REST API name for a supported dataset."
  @spec to_api_name(t()) :: String.t()
  def to_api_name(dataset), do: Map.fetch!(@values, dataset)

  @doc "Return the currently documented datasets."
  @spec all() :: [t()]
  def all, do: Map.keys(@values)

  @doc false
  @spec parse(String.t()) :: {:ok, t()} | :error
  def parse(value) when is_binary(value) do
    case Enum.find(@values, fn {_atom, api_name} -> api_name == value end) do
      {dataset, _api_name} -> {:ok, dataset}
      nil -> :error
    end
  end

  def parse(_value), do: :error
end

defmodule WeatherKit.Weather do
  @moduledoc """
  The top-level weather response.

  Dataset payloads remain maps with Apple's original camelCase field names so
  newly added provider fields are preserved without lossy conversion.
  """

  defstruct [
    :current_weather,
    :forecast_daily,
    :forecast_hourly,
    :forecast_next_hour,
    :weather_alerts,
    raw: %{}
  ]

  @type product_data :: %{optional(String.t()) => term()}
  @type t :: %__MODULE__{
          current_weather: product_data() | nil,
          forecast_daily: product_data() | nil,
          forecast_hourly: product_data() | nil,
          forecast_next_hour: product_data() | nil,
          weather_alerts: product_data() | nil,
          raw: map()
        }

  @doc false
  @spec from_map(map()) :: t()
  def from_map(map) do
    %__MODULE__{
      current_weather: Map.get(map, "currentWeather"),
      forecast_daily: Map.get(map, "forecastDaily"),
      forecast_hourly: Map.get(map, "forecastHourly"),
      forecast_next_hour: Map.get(map, "forecastNextHour"),
      weather_alerts: Map.get(map, "weatherAlerts"),
      raw: map
    }
  end
end

defmodule WeatherKit.Availability do
  @moduledoc "Available WeatherKit data sets for a coordinate."

  defstruct data_sets: [], raw: []

  @type t :: %__MODULE__{
          data_sets: [WeatherKit.DataSet.t()],
          raw: [String.t()]
        }

  @doc false
  @spec from_list([String.t()]) :: {:ok, t()} | :error
  def from_list(values) do
    parsed = Enum.map(values, &WeatherKit.DataSet.parse/1)

    if Enum.all?(parsed, &match?({:ok, _dataset}, &1)) do
      {:ok,
       %__MODULE__{
         data_sets: Enum.map(parsed, fn {:ok, dataset} -> dataset end),
         raw: values
       }}
    else
      :error
    end
  end
end

defmodule WeatherKit.Attribution do
  @moduledoc """
  Apple Weather attribution assets.

  The logo URLs returned by Apple are partial URLs and must be joined to the
  WeatherKit service origin when used.
  """

  defstruct [
    :service_name,
    :logo_dark_1x,
    :logo_dark_2x,
    :logo_dark_3x,
    :logo_light_1x,
    :logo_light_2x,
    :logo_light_3x,
    :logo_square_1x,
    :logo_square_2x,
    :logo_square_3x,
    raw: %{}
  ]

  @type t :: %__MODULE__{
          service_name: String.t() | nil,
          logo_dark_1x: String.t() | nil,
          logo_dark_2x: String.t() | nil,
          logo_dark_3x: String.t() | nil,
          logo_light_1x: String.t() | nil,
          logo_light_2x: String.t() | nil,
          logo_light_3x: String.t() | nil,
          logo_square_1x: String.t() | nil,
          logo_square_2x: String.t() | nil,
          logo_square_3x: String.t() | nil,
          raw: map()
        }

  @doc false
  @spec from_map(map()) :: t()
  def from_map(map) do
    %__MODULE__{
      service_name: Map.get(map, "serviceName"),
      logo_dark_1x: Map.get(map, "logoDark@1x"),
      logo_dark_2x: Map.get(map, "logoDark@2x"),
      logo_dark_3x: Map.get(map, "logoDark@3x"),
      logo_light_1x: Map.get(map, "logoLight@1x"),
      logo_light_2x: Map.get(map, "logoLight@2x"),
      logo_light_3x: Map.get(map, "logoLight@3x"),
      logo_square_1x: Map.get(map, "logoSquare@1x"),
      logo_square_2x: Map.get(map, "logoSquare@2x"),
      logo_square_3x: Map.get(map, "logoSquare@3x"),
      raw: map
    }
  end
end

defmodule WeatherKit.WeatherAlert do
  @moduledoc """
  A detailed weather alert.

  The original Apple response is retained in raw, including official alert
  messages. Displayed alert text must remain unmodified.
  """

  defstruct [
    :id,
    :area_id,
    :area_name,
    :certainty,
    :country_code,
    :description,
    :details_url,
    :effective_time,
    :event_end_time,
    :event_onset_time,
    :expire_time,
    :issued_time,
    :responses,
    :severity,
    :source,
    :urgency,
    :area,
    :messages,
    raw: %{}
  ]

  @type t :: %__MODULE__{
          id: String.t() | nil,
          area_id: String.t() | nil,
          area_name: String.t() | nil,
          certainty: String.t() | nil,
          country_code: String.t() | nil,
          description: String.t() | nil,
          details_url: String.t() | nil,
          effective_time: String.t() | nil,
          event_end_time: String.t() | nil,
          event_onset_time: String.t() | nil,
          expire_time: String.t() | nil,
          issued_time: String.t() | nil,
          responses: [String.t()] | nil,
          severity: String.t() | nil,
          source: String.t() | nil,
          urgency: String.t() | nil,
          area: map() | nil,
          messages: [map()] | nil,
          raw: map()
        }

  @doc false
  @spec from_map(map()) :: t()
  def from_map(map) do
    %__MODULE__{
      id: Map.get(map, "id"),
      area_id: Map.get(map, "areaId"),
      area_name: Map.get(map, "areaName"),
      certainty: Map.get(map, "certainty"),
      country_code: Map.get(map, "countryCode"),
      description: Map.get(map, "description"),
      details_url: Map.get(map, "detailsUrl"),
      effective_time: Map.get(map, "effectiveTime"),
      event_end_time: Map.get(map, "eventEndTime"),
      event_onset_time: Map.get(map, "eventOnsetTime"),
      expire_time: Map.get(map, "expireTime"),
      issued_time: Map.get(map, "issuedTime"),
      responses: Map.get(map, "responses"),
      severity: Map.get(map, "severity"),
      source: Map.get(map, "source"),
      urgency: Map.get(map, "urgency"),
      area: Map.get(map, "area"),
      messages: Map.get(map, "messages"),
      raw: map
    }
  end
end
