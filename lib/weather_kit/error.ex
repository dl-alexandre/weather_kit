defmodule WeatherKit.Error do
  @moduledoc """
  A safe, structured error returned by the WeatherKit client.

  API response details contain only selected error fields. Authorization tokens,
  private key material, and unfiltered response bodies are never included.
  """

  defexception [:message, :kind, :status, :code, :details]

  @type t :: %__MODULE__{
          message: String.t(),
          kind: :validation | :configuration | :authentication | :http | :transport | :response,
          status: non_neg_integer() | nil,
          code: String.t() | nil,
          details: map() | nil
        }

  @doc false
  @spec validation(atom(), String.t()) :: t()
  def validation(field, expected) do
    %__MODULE__{
      kind: :validation,
      message: "invalid #{inspect(field)}: #{expected}"
    }
  end

  @doc false
  @spec configuration(String.t()) :: t()
  def configuration(message) do
    %__MODULE__{kind: :configuration, message: message}
  end

  @doc false
  @spec from_http(non_neg_integer(), term()) :: t()
  def from_http(status, body) do
    {code, details} = safe_api_details(body)
    kind = if status in [401, 403], do: :authentication, else: :http
    default_message = http_message(status)

    message =
      details
      |> Map.get(:title)
      |> case do
        title when is_binary(title) and title != "" -> redact(title)
        _ -> default_message
      end

    %__MODULE__{
      kind: kind,
      status: status,
      code: code,
      message: message,
      details: Map.drop(details, [:title])
    }
  end

  @doc false
  @spec transport(term()) :: t()
  def transport(reason) do
    %__MODULE__{
      kind: :transport,
      message: "WeatherKit request failed before receiving a response",
      details: %{reason: reason_name(reason)}
    }
  end

  @doc false
  @spec invalid_response() :: t()
  def invalid_response do
    %__MODULE__{
      kind: :response,
      message: "WeatherKit returned a response in an unexpected format"
    }
  end

  defp safe_api_details(%{"errors" => [%{} = error | _]}) do
    code = string_field(error, "code")
    title = string_field(error, "title")
    detail = string_field(error, "detail")

    {code,
     %{}
     |> maybe_put(:title, title)
     |> maybe_put(:detail, detail)}
  end

  defp safe_api_details(%{"error" => %{} = error}) do
    code = string_field(error, "code")
    title = string_field(error, "message") || string_field(error, "title")
    detail = string_field(error, "detail")

    {code,
     %{}
     |> maybe_put(:title, title)
     |> maybe_put(:detail, detail)}
  end

  defp safe_api_details(_body), do: {nil, %{}}

  defp string_field(map, key) do
    case Map.get(map, key) do
      value when is_binary(value) -> redact(value)
      _ -> nil
    end
  end

  defp maybe_put(map, _key, nil), do: map
  defp maybe_put(map, key, value), do: Map.put(map, key, value)

  defp http_message(400), do: "WeatherKit rejected the request parameters"
  defp http_message(401), do: "WeatherKit rejected the developer token"
  defp http_message(403), do: "WeatherKit denied access to this resource"
  defp http_message(404), do: "WeatherKit resource was not found or is no longer active"
  defp http_message(429), do: "WeatherKit rate limit was reached"
  defp http_message(status) when status >= 500, do: "WeatherKit service returned an error"
  defp http_message(_status), do: "WeatherKit request failed"

  defp reason_name(reason) when is_atom(reason), do: Atom.to_string(reason)

  defp reason_name({reason, _details}) when is_atom(reason), do: Atom.to_string(reason)

  defp reason_name(_reason), do: "network_error"

  defp redact(value) do
    value
    |> String.replace(~r/Bearer\s+[^\s,;"]+/i, "Bearer [REDACTED]")
    |> String.replace(
      ~r/-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----.*?-----END [A-Z0-9 ]*PRIVATE KEY-----/s,
      "[REDACTED PRIVATE KEY]"
    )
    |> String.replace(
      ~r/(?<![A-Za-z0-9_-])[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}(?![A-Za-z0-9_-])/,
      "[REDACTED JWT]"
    )
  end
end
