defmodule WeatherKit.TokenTest do
  use ExUnit.Case, async: true

  alias WeatherKit.Token

  setup do
    {:ok,
     opts: [
       team_id: "TEAM123456",
       key_id: "KEY1234567",
       service_id: "com.example.weather",
       private_key: WeatherKit.TestKey.generate_private_key()
     ]}
  end

  test "signs a verifiable ES256 token with WeatherKit's exact header and claims", %{opts: opts} do
    assert {:ok, token} = Token.generate_jwt(opts)
    key = JOSE.JWK.from_pem(opts[:private_key])
    assert {true, _jwt, _jws} = JOSE.JWT.verify_strict(key, ["ES256"], token)

    [header64, payload64, _signature] = String.split(token, ".")
    {:ok, header_json} = Base.url_decode64(header64, padding: false)
    {:ok, payload_json} = Base.url_decode64(payload64, padding: false)
    header = Jason.decode!(header_json)
    claims = Jason.decode!(payload_json)

    assert header == %{
             "alg" => "ES256",
             "kid" => "KEY1234567",
             "id" => "TEAM123456.com.example.weather",
             "typ" => "JWT"
           }

    assert MapSet.new(Map.keys(claims)) == MapSet.new(["iss", "iat", "exp", "sub"])
    assert claims["iss"] == "TEAM123456"
    assert claims["sub"] == "com.example.weather"
    assert is_integer(claims["iat"])
    assert claims["exp"] == claims["iat"] + 3600
  end

  test "inspecting the configuration hides credential material", %{opts: opts} do
    config = WeatherKit.Config.load(opts ++ [private_key_path: "/secure/key.p8"])
    refute inspect(config) =~ "PRIVATE KEY"
    refute inspect(config) =~ "/secure/key.p8"
  end

  test "uses the configured token lifetime", %{opts: opts} do
    assert {:ok, token} = Token.generate_jwt(Keyword.put(opts, :token_ttl_seconds, 900))
    [_, payload64, _] = String.split(token, ".")
    {:ok, payload_json} = Base.url_decode64(payload64, padding: false)
    claims = Jason.decode!(payload_json)
    assert claims["exp"] == claims["iat"] + 900
  end

  test "returns safe errors for missing configuration and bad private keys", %{opts: opts} do
    assert {:error, %WeatherKit.Error{kind: :configuration}} =
             Token.generate_jwt(Keyword.delete(opts, :team_id))

    assert {:error, %WeatherKit.Error{kind: :configuration, message: message}} =
             Token.generate_jwt(Keyword.put(opts, :private_key, "not a private key"))

    refute message =~ "not a private key"
  end

  test "rejects non-positive token lifetimes and permits long caller-selected lifetimes", %{
    opts: opts
  } do
    assert {:error, %WeatherKit.Error{kind: :configuration}} =
             Token.generate_jwt(Keyword.put(opts, :token_ttl_seconds, 0))

    long_lifetime = 60 * 60 * 24 * 560
    assert {:ok, token} = Token.generate_jwt(Keyword.put(opts, :token_ttl_seconds, long_lifetime))
    [_, payload64, _] = String.split(token, ".")
    {:ok, payload_json} = Base.url_decode64(payload64, padding: false)
    claims = Jason.decode!(payload_json)
    assert claims["exp"] == claims["iat"] + long_lifetime
  end
end
