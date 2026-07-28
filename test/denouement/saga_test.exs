defmodule Denouement.SagaTest do
  @moduledoc """
  Every failure and unwind path in the system, decided without a database, a
  job queue or a clock. `use ExUnit.Case` and nothing else is the point.
  """

  use ExUnit.Case, async: true

  alias Denouement.Saga
  alias Denouement.Saga.State

  describe "moving forward" do
    test "starts at the first step" do
      assert {:continue, "escrow_funds"} = advance([])
    end

    test "continues from wherever the log left off" do
      assert {:continue, "execute_rofr_waiver"} =
               advance([ok("escrow_funds"), ok("execute_documents")])
    end

    test "is done once every step has run" do
      assert {:done, :settled} = advance(Enum.map(all_steps(), &ok/1))
    end
  end

  describe "unwinding a compensable failure" do
    test "undoes the last successful step first, not the one that failed" do
      log = [ok("escrow_funds"), ok("execute_documents"), failed("execute_rofr_waiver")]

      assert {:compensate, "execute_documents"} = advance(log)
    end

    test "walks backwards through the steps that succeeded" do
      log = [
        ok("escrow_funds"),
        ok("execute_documents"),
        failed("execute_rofr_waiver"),
        undone("execute_documents")
      ]

      assert {:compensate, "escrow_funds"} = advance(log)
    end

    test "lands on refunded once the unwind reaches the beginning" do
      log = [
        ok("escrow_funds"),
        ok("execute_documents"),
        failed("execute_rofr_waiver"),
        undone("execute_documents"),
        undone("escrow_funds")
      ]

      assert {:done, :refunded} = advance(log)
    end

    test "unwinds a failure at the pivot step itself" do
      log = [
        ok("escrow_funds"),
        ok("execute_documents"),
        ok("execute_rofr_waiver"),
        failed("notify_transfer_agent")
      ]

      assert {:compensate, "execute_rofr_waiver"} = advance(log)
    end
  end

  describe "past the pivot point" do
    test "a failed release is parked rather than unwound" do
      log = [
        ok("escrow_funds"),
        ok("execute_documents"),
        ok("execute_rofr_waiver"),
        ok("notify_transfer_agent"),
        failed("release_to_seller")
      ]

      assert {:done, :requires_intervention} = advance(log)
    end

    test "a failed settle is parked too" do
      log = Enum.map(Enum.take(all_steps(), 5), &ok/1) ++ [failed("settle")]

      assert {:done, :requires_intervention} = advance(log)
    end
  end

  describe "a compensation that itself fails" do
    test "is parked, because retrying an unwind into a worse state helps nobody" do
      log = [
        ok("escrow_funds"),
        ok("execute_documents"),
        failed("execute_rofr_waiver"),
        %{step: "execute_documents", direction: :compensate, result: :error}
      ]

      assert {:done, :requires_intervention} = advance(log)
    end
  end

  defp advance(log), do: Saga.advance(%State{trade_id: 1, log: log})

  defp all_steps, do: Denouement.Steps.order()

  defp ok(step), do: %{step: step, direction: :execute, result: :ok}
  defp failed(step), do: %{step: step, direction: :execute, result: :error}
  defp undone(step), do: %{step: step, direction: :compensate, result: :ok}
end
