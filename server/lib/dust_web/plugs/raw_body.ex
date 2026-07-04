defmodule DustWeb.Plugs.RawBody do
  @moduledoc """
  Body reader for `Plug.Parsers` that caches the raw request body for the
  Stripe webhook route, where signature verification needs the exact bytes
  Stripe signed. All other paths read the body normally with no caching.
  """

  def read_body(conn, opts) do
    case Plug.Conn.read_body(conn, opts) do
      {:ok, chunk, conn} -> {:ok, chunk, cache(conn, chunk)}
      {:more, chunk, conn} -> {:more, chunk, cache(conn, chunk)}
      other -> other
    end
  end

  defp cache(%Plug.Conn{path_info: ["webhooks", "stripe"]} = conn, chunk) do
    cached = Map.get(conn.private, :raw_body, "")
    Plug.Conn.put_private(conn, :raw_body, cached <> chunk)
  end

  defp cache(conn, _chunk), do: conn
end
