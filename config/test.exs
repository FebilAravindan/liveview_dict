import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :nila, Olam.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  database: "nila_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :nila, OlamWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "IJW5J6oAFsCUz1c3mXkEPWyXz9uCPlCyODb10hkG83gKBlgXPE8VCSH6TWK6RaHW",
  server: false

# In test we don't send emails
config :nila, Olam.Mailer, adapter: Swoosh.Adapters.Test

# Disable swoosh api client as it is only required for production adapters
config :swoosh, :api_client, false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Disable Sentry in test
config :sentry,
  included_environments: [],
  enable_source_code_context: false

# Suggestion box: default test storage path (individual tests override per-test)
config :nila, :suggestions_file, Path.expand("../tmp/test_suggestions.jsonl", __DIR__)
