defmodule Olam.ApplicationTest do
  use ExUnit.Case, async: true

  describe "start/2" do
    test "installs the Sentry logger handler" do
      # Olam.Application defined start/2 twice; the second clause carrying this
      # handler was unreachable, so crashes were never reported to Sentry.
      assert {:ok, _config} = :logger.get_handler_config(:my_sentry_handler)
    end

    test "starts the dictionary cache" do
      assert is_pid(Process.whereis(Olam.FastDictCache))
    end
  end
end
