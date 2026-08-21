defmodule Olam.SearchStatsTest do
  # Exercises a globally named GenServer and shared ETS/DETS state.
  use ExUnit.Case, async: false

  alias Olam.SearchStats

  setup do
    SearchStats.reset()
    on_exit(fn -> SearchStats.reset() end)
    :ok
  end

  test "record/1 counts committed searches, normalized to trimmed lowercase" do
    SearchStats.record("Tiger")
    SearchStats.record("  tiger ")
    SearchStats.record("water")

    assert SearchStats.top(10) == [{"tiger", 2}, {"water", 1}]
  end

  test "record/1 ignores blank and non-binary input" do
    SearchStats.record("")
    SearchStats.record("   ")
    SearchStats.record(nil)

    assert SearchStats.top(10) == []
  end

  test "top/1 returns the highest counts first, capped at n" do
    for {word, times} <- [{"one", 1}, {"two", 2}, {"three", 3}, {"four", 4}] do
      for _ <- 1..times, do: SearchStats.record(word)
    end

    assert SearchStats.top(2) == [{"four", 4}, {"three", 3}]
  end

  test "counts survive a restart via DETS persistence" do
    SearchStats.record("tiger")
    SearchStats.record("tiger")
    SearchStats.flush()

    GenServer.stop(SearchStats)
    wait_for_restart()

    assert {"tiger", 2} in SearchStats.top(10)
  end

  defp wait_for_restart(attempts \\ 50) do
    pid = Process.whereis(SearchStats)

    cond do
      pid && Process.alive?(pid) && :ets.whereis(:nila_search_stats) != :undefined ->
        :ok

      attempts == 0 ->
        flunk("Olam.SearchStats was not restarted by its supervisor")

      true ->
        Process.sleep(20)
        wait_for_restart(attempts - 1)
    end
  end
end
