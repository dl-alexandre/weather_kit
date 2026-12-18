defmodule WeatherKit.MixProject do
  use Mix.Project

  @version "0.1.0"
  @source_url "https://github.com/dl-alexandre/weather_kit"

  def project do
    [
      app: :weather_kit,
      version: @version,
      elixir: "~> 1.19",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      description: "Elixir client for the Apple WeatherKit REST API.",
      package: package(),
      docs: docs(),
      source_url: @source_url
    ]
  end

  def application do
    [extra_applications: [:logger, :crypto, :public_key]]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  defp deps do
    [
      {:req, ">= 0.6.1 and < 1.0.0"},
      {:jason, ">= 1.4.4 and < 2.0.0"},
      {:jose, ">= 1.11.13 and < 2.0.0"},
      # Keep patched HTTP dependencies when this package is used in a host app.
      {:mint, "~> 1.12", runtime: false},
      {:hpax, ">= 1.1.1 and < 2.0.0", runtime: false},
      {:bypass, "~> 2.1", only: :test},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false}
    ]
  end

  defp package do
    [
      licenses: ["MIT"],
      links: %{"GitHub" => @source_url},
      files: ~w(lib mix.exs README.md CHANGELOG.md LICENSE .formatter.exs)
    ]
  end

  defp docs do
    [
      main: "readme",
      extras: ["README.md", "CHANGELOG.md", "LICENSE"],
      source_ref: "v#{@version}",
      groups_for_modules: [
        Authentication: [WeatherKit.Config, WeatherKit.Token],
        Responses: [
          WeatherKit.Availability,
          WeatherKit.Attribution,
          WeatherKit.Weather,
          WeatherKit.WeatherAlert
        ],
        API: [WeatherKit],
        HTTP: [WeatherKit.Client],
        Errors: [WeatherKit.Error]
      ]
    ]
  end
end
