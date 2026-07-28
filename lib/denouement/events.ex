defmodule Denouement.Events do
  @moduledoc """
  One PubSub topic. The screen subscribes to it and never polls for trade state.
  """

  @topic "saga"

  def subscribe, do: Phoenix.PubSub.subscribe(Denouement.PubSub, @topic)

  def broadcast(event), do: Phoenix.PubSub.broadcast(Denouement.PubSub, @topic, event)
end
