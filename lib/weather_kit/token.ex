defmodule WeatherKit.Token do
  @moduledoc """
  Generates ES256 developer tokens for WeatherKit REST requests.

  Apple requires the WeatherKit header fields alg, kid, and id, and the claims
  iss, iat, exp, and sub. The default token lifetime is one hour.
  """

  alias WeatherKit.{Config, Error}

  @type jwt :: String.t()

  @doc "Generate a signed WeatherKit developer token."
  @spec generate_jwt(keyword()) :: {:ok, jwt()} | {:error, Error.t()}
  def generate_jwt(opts \\ []) when is_list(opts) do
    config = Config.load(opts)

    with :ok <- validate_credentials(config),
         :ok <- validate_ttl(config.token_ttl_seconds),
         {:ok, pem} <- private_key_pem(config),
         {:ok, jwt} <- sign(config, pem) do
      {:ok, jwt}
    end
  end

  defp private_key_pem(config) do
    case Config.private_key_pem(config) do
      {:ok, pem} ->
        {:ok, pem}

      {:error, :missing_private_key} ->
        {:error, Error.configuration("private_key or private_key_path is required")}

      {:error, :read_failed} ->
        {:error, Error.configuration("could not read the configured private key file")}
    end
  end

  defp validate_credentials(config) do
    cond do
      not valid_team_id?(config.team_id) ->
        {:error, Error.configuration("team_id must be a 10-character Apple Team ID")}

      not valid_key_id?(config.key_id) ->
        {:error, Error.configuration("key_id must be a 10-character Apple key ID")}

      not valid_service_id?(config.service_id) ->
        {:error, Error.configuration("service_id must be a valid WeatherKit Service ID")}

      true ->
        :ok
    end
  end

  defp validate_ttl(ttl) when is_integer(ttl) and ttl > 0, do: :ok

  defp validate_ttl(_ttl),
    do: {:error, Error.configuration("token_ttl_seconds must be a positive integer")}

  defp valid_team_id?(value), do: is_binary(value) and Regex.match?(~r/\A[A-Z0-9]{10}\z/, value)
  defp valid_key_id?(value), do: is_binary(value) and Regex.match?(~r/\A[A-Z0-9]{10}\z/, value)

  defp valid_service_id?(value) do
    is_binary(value) and Regex.match?(~r/\A[A-Za-z0-9][A-Za-z0-9.-]{0,254}\z/, value)
  end

  defp sign(config, pem) do
    now = System.system_time(:second)

    header = %{
      "alg" => "ES256",
      "kid" => config.key_id,
      "id" => config.team_id <> "." <> config.service_id,
      "typ" => "JWT"
    }

    claims = %{
      "iss" => config.team_id,
      "iat" => now,
      "exp" => now + config.token_ttl_seconds,
      "sub" => config.service_id
    }

    try do
      jwk = JOSE.JWK.from_pem(pem)
      {_, token} = JOSE.JWT.sign(jwk, header, claims) |> JOSE.JWS.compact()
      {:ok, token}
    rescue
      _error ->
        {:error,
         Error.configuration("could not sign WeatherKit token; check the configured ES256 key")}
    end
  end
end
