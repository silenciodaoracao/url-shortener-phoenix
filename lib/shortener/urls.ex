defmodule Shortener.Urls do
  import Ecto.Query
  alias Shortener.Repo
  alias Shortener.Url

  @code_length 7
  @alphabet Enum.concat([?a..?z, ?A..?Z, ?0..?9])

  def list_urls do
    Url
    |> order_by([u], desc: u.inserted_at, desc: u.id)
    |> Repo.all()
  end

  def create_url(attrs) do
    short_code = generate_code()

    %Url{}
    |> Url.changeset(Map.put(attrs, "short_code", short_code))
    |> Repo.insert()
    |> tap(fn
      {:ok, url} -> Phoenix.PubSub.broadcast(Shortener.PubSub, "urls", {:url_created, url})
      _ -> :ok
    end)
  end

  def get_url_by_code(code) do
    Repo.get_by(Url, short_code: code)
  end

  def increment_clicks(%Url{} = url) do
    {1, [updated]} =
      from(u in Url, where: u.id == ^url.id, select: u)
      |> Repo.update_all(inc: [clicks: 1])

    Phoenix.PubSub.broadcast(Shortener.PubSub, "urls", {:url_updated, updated})
    {:ok, updated}
  end

  defp generate_code do
    for(_ <- 1..@code_length, do: Enum.random(@alphabet))
    |> List.to_string()
  end
end
