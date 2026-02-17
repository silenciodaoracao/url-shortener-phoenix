defmodule ShortenerWeb.HomeLive do
  use ShortenerWeb, :live_view

  alias Shortener.Urls

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(Shortener.PubSub, "urls")
    end

    urls = Urls.list_urls()

    {:ok,
     socket
     |> assign(:urls, urls)
     |> assign(:short_url, nil)
     |> assign(:copied, false)
     |> assign(:form, to_form(%{"url" => ""}))}
  end

  @impl true
  def handle_event("shorten", %{"url" => url}, socket) do
    case Urls.create_url(%{"original_url" => url}) do
      {:ok, created} ->
        short_url = "#{ShortenerWeb.Endpoint.url()}/#{created.short_code}"

        {:noreply,
         socket
         |> assign(:short_url, short_url)
         |> assign(:copied, false)
         |> assign(:form, to_form(%{"url" => ""}))}

      {:error, changeset} ->
        error =
          changeset
          |> Ecto.Changeset.traverse_errors(fn {msg, _} -> msg end)
          |> Enum.map_join(", ", fn {_k, v} -> Enum.join(v, ", ") end)

        {:noreply,
         socket
         |> put_flash(:error, error)
         |> assign(:form, to_form(%{"url" => url}))}
    end
  end

  @impl true
  def handle_event("copied", _, socket) do
    {:noreply, assign(socket, :copied, true)}
  end

  @impl true
  def handle_info({:url_created, _url}, socket) do
    {:noreply, assign(socket, :urls, Urls.list_urls())}
  end

  @impl true
  def handle_info({:url_updated, _url}, socket) do
    {:noreply, assign(socket, :urls, Urls.list_urls())}
  end
end
