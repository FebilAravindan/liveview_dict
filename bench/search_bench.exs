# Dictionary search benchmark.
#
#     mix run bench/search_bench.exs
#
# Measures the same things every time so before/after numbers are comparable.
# Record results in PERF.md, including attempts that were reverted.

defmodule SearchBench do
  @queries ~w(a ab abs abso absolut absolute z the run tiger)
  @runs 5
  @table :nila_dict_cache

  def run do
    header()
    table_stats()
    IO.puts("")
    latency()
    IO.puts("")
    load()
  end

  defp header do
    IO.puts("\n=== dictionary search benchmark ===")
    IO.puts("otp #{:erlang.system_info(:otp_release)}  elixir #{System.version()}")
    IO.puts("source #{csv_path()}\n")
  end

  defp table_stats do
    IO.puts("objects   #{:ets.info(@table, :size)}")
    IO.puts("memory    #{mb(:ets.info(@table, :memory))} MB")
    IO.puts("type      #{:ets.info(@table, :type)}")
  end

  # Median of @runs, so a single slow run does not move the number.
  defp latency do
    IO.puts("latency (median of #{@runs})")

    for q <- @queries do
      times =
        for _ <- 1..@runs do
          {us, _} = :timer.tc(fn -> Olam.Dict.search(%{"query" => q}) end)
          us
        end

      median = times |> Enum.sort() |> Enum.at(div(@runs, 2))
      IO.puts("  #{String.pad_trailing(q, 10)} #{pad_ms(median)} ms")
    end
  end

  # Builds the target index shape in a throwaway table, so the running cache is
  # untouched. Until Phase 3 lands this is a forecast, not a measurement of the
  # live implementation; afterwards the two are the same shape.
  defp load do
    rows = rows()

    {us, table} =
      :timer.tc(fn ->
        t = :ets.new(:bench_load, [:ordered_set, read_concurrency: true])

        rows
        |> Enum.with_index()
        |> Enum.each(fn {[e, p, m], i} ->
          :ets.insert(
            t,
            {{String.downcase(e), i},
             %{english_entry: e, part_of_speech: p, malayalam_definition: m}}
          )
        end)

        t
      end)

    IO.puts("load      #{Float.round(us / 1_000_000, 2)} s for #{length(rows)} rows")
    IO.puts("          #{mb(:ets.info(table, :memory))} MB in a fresh ordered_set")
    :ets.delete(table)
  end

  defp rows do
    unless Code.ensure_loaded?(BenchCSV),
      do: NimbleCSV.define(BenchCSV, separator: "\t", escape: "\"")

    csv_path() |> File.stream!() |> BenchCSV.parse_stream() |> Enum.to_list()
  end

  defp csv_path, do: Application.app_dir(:nila, "priv/csv/enml")
  defp mb(words), do: Float.round(words * 8 / 1_048_576, 1)
  defp pad_ms(us), do: String.pad_leading(to_string(Float.round(us / 1000, 2)), 8)
end

SearchBench.run()
