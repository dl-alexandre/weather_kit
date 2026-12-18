defmodule WeatherKit.Config do
  @moduledoc """
  Runtime configuration for WeatherKit.

  Values in application environment are merged with per-call options; per-call
  options take precedence.
  """

  @default_base_url "https://weatherkit.apple.com"
  @default_token_ttl 60 * 60

  @derive {Inspect, except: [:private_key, :private_key_path, :req_options]}
  defstruct [
    :team_id,
    :key_id,
    :service_id,
    :private_key,
    :private_key_path,
    :base_url,
    :token_ttl_seconds,
    :req_options
  ]

  @type t :: %__MODULE__{
          team_id: String.t() | nil,
          key_id: String.t() | nil,
          service_id: String.t() | nil,
          private_key: String.t() | nil,
          private_key_path: String.t() | nil,
          base_url: String.t(),
          token_ttl_seconds: pos_integer(),
          req_options: keyword()
        }

  @doc "Load configuration from application environment and per-call options."
  @spec load(keyword()) :: t()
  def load(opts \\ []) when is_list(opts) do
    merged = Keyword.merge(Application.get_all_env(:weather_kit), opts)

    %__MODULE__{
      team_id: value(merged, :team_id),
      key_id: value(merged, :key_id),
      service_id: value(merged, :service_id),
      private_key: value(merged, :private_key),
      private_key_path: value(merged, :private_key_path),
      base_url: Keyword.get(merged, :base_url, @default_base_url),
      token_ttl_seconds: Keyword.get(merged, :token_ttl_seconds, @default_token_ttl),
      req_options: Keyword.get(merged, :req_options, [])
    }
  end

  @doc false
  @spec private_key_pem(t()) :: {:ok, String.t()} | {:error, :missing_private_key | :read_failed}
  def private_key_pem(%__MODULE__{private_key: pem}) when is_binary(pem) and pem != "",
    do: {:ok, pem}

  def private_key_pem(%__MODULE__{private_key_path: path})
      when is_binary(path) and path != "" do
    case File.read(path) do
      {:ok, pem} -> {:ok, pem}
      {:error, _reason} -> {:error, :read_failed}
    end
  end

  def private_key_pem(_config), do: {:error, :missing_private_key}

  @doc false
  @spec valid_base_url?(term()) :: boolean()
  def valid_base_url?(base_url) when is_binary(base_url) do
    case URI.new(base_url) do
      {:ok,
       %URI{
         scheme: "https",
         host: host,
         userinfo: nil,
         query: nil,
         fragment: nil,
         path: path,
         port: port
       }}
      when is_binary(host) and host != "" and port in 1..65_535 and path in [nil, "", "/"] ->
        true

      {:ok,
       %URI{
         scheme: "http",
         host: host,
         userinfo: nil,
         query: nil,
         fragment: nil,
         path: path,
         port: port
       }}
      when is_binary(host) and host != "" and port in 1..65_535 and path in [nil, "", "/"] ->
        loopback_host?(host)

      _ ->
        false
    end
  rescue
    _error -> false
  end

  def valid_base_url?(_base_url), do: false

  defp loopback_host?(host) do
    host = String.downcase(host)

    host == "localhost" or host == "::1" or
      case :inet.parse_ipv4_address(String.to_charlist(host)) do
        {:ok, {127, _second, _third, _fourth}} -> true
        _ -> false
      end
  end

  defp value(opts, key) do
    case Keyword.get(opts, key) do
      "" -> nil
      value -> value
    end
  end
end
