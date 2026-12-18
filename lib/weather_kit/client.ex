defmodule WeatherKit.Client do
  @moduledoc false

  alias WeatherKit.{Config, Error, Token}

  @safe_req_options [
    :connect_options,
    :pool_timeout,
    :receive_timeout,
    :retry,
    :max_retries,
    :retry_delay,
    :retry_log_level
  ]

  @spec get(String.t(), map(), keyword()) :: {:ok, term()} | {:error, Error.t()}
  def get(path, params, opts) do
    config = Config.load(opts)

    with :ok <- validate_transport_config(config),
         {:ok, token} <- Token.generate_jwt(opts),
         {:ok, body} <- request(config, token, path, params) do
      {:ok, body}
    end
  end

  defp validate_transport_config(config) do
    unsupported =
      if Keyword.keyword?(config.req_options) do
        Keyword.keys(config.req_options) -- @safe_req_options
      else
        []
      end

    cond do
      not Config.valid_base_url?(config.base_url) ->
        {:error,
         Error.configuration(
           "base_url must use HTTPS; plain HTTP is allowed only for localhost test servers"
         )}

      not Keyword.keyword?(config.req_options) ->
        {:error, Error.configuration("req_options must be a keyword list")}

      unsupported != [] ->
        {:error, Error.configuration("unsupported req_options: #{inspect(unsupported)}")}

      true ->
        :ok
    end
  end

  defp request(config, token, path, params) do
    req_options = Keyword.take(config.req_options, @safe_req_options)

    req =
      Req.new(
        base_url: config.base_url,
        headers: [
          {"accept", "application/json"},
          {"authorization", "Bearer " <> token}
        ],
        retry: false,
        redirect: false,
        receive_timeout: 15_000
      )
      |> Req.merge(req_options)

    req
    |> Req.get(url: path, params: params)
    |> normalize()
  rescue
    _error ->
      {:error, Error.configuration("invalid Req transport options")}
  end

  defp normalize({:ok, %Req.Response{status: status, body: body}})
       when status in 200..299,
       do: {:ok, body}

  defp normalize({:ok, %Req.Response{status: status, body: body}}),
    do: {:error, Error.from_http(status, body)}

  defp normalize({:error, %Req.TransportError{reason: reason}}),
    do: {:error, Error.transport(reason)}

  defp normalize({:error, %Jason.DecodeError{}}),
    do: {:error, Error.invalid_response()}

  defp normalize({:error, %_{} = error}) do
    {:error, Error.transport(error.__struct__)}
  end

  defp normalize({:error, reason}), do: {:error, Error.transport(reason)}
end
