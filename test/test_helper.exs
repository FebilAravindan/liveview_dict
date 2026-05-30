ExUnit.start()

if Process.whereis(Olam.Repo) do
  Ecto.Adapters.SQL.Sandbox.mode(Olam.Repo, :manual)
end
