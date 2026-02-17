# URL Shortener Phoenix Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Build a URL shortener with Phoenix LiveView and PostgreSQL, all running in Docker.

**Architecture:** Two Docker containers (app + db). Phoenix LiveView handles the interactive UI (form, copy, history table with real-time updates). A plain controller handles /:code redirects. Ecto manages the database layer.

**Tech Stack:** Elixir, Phoenix 1.7+, LiveView, Ecto, PostgreSQL, Docker Compose

---

### Task 1: Scaffold Phoenix project and Docker infrastructure

**Files:**
- Create: `docker-compose.yml`
- Create: `.env`
- Create: `Dockerfile`
- Create: `Dockerfile.dev`
- Scaffold: entire Phoenix project via `mix phx.new`

**Step 1: Install Elixir/Phoenix locally (if needed) and scaffold**

```bash
cd /Users/frankferreira/git/frank/poc/url-shortener-phoenix
mix phx.new . --app shortener --module Shortener
```

When prompted to install dependencies, say Y.

**Step 2: Create `.env`**

```env
POSTGRES_USER=shortener
POSTGRES_PASSWORD=shortener123
POSTGRES_DB=shortener
DATABASE_URL=ecto://shortener:shortener123@db:5432/shortener
SECRET_KEY_BASE=super-secret-key-base-that-is-at-least-64-bytes-long-for-phoenix-to-work-ok
PHX_HOST=localhost
PORT=4000
```

**Step 3: Create `Dockerfile.dev`**

```dockerfile
FROM elixir:1.17-alpine

RUN apk add --no-cache build-base git inotify-tools postgresql-client

WORKDIR /app

RUN mix local.hex --force && mix local.rebar --force

COPY mix.exs mix.lock ./
RUN mix deps.get

COPY . .

CMD ["sh", "-c", "mix ecto.create && mix ecto.migrate && mix phx.server"]
```

**Step 4: Create `docker-compose.yml`**

```yaml
services:
  db:
    image: postgres:16-alpine
    restart: unless-stopped
    environment:
      POSTGRES_USER: ${POSTGRES_USER}
      POSTGRES_PASSWORD: ${POSTGRES_PASSWORD}
      POSTGRES_DB: ${POSTGRES_DB}
    ports:
      - "5433:5432"
    volumes:
      - pgdata:/var/lib/postgresql/data

  app:
    build:
      context: .
      dockerfile: Dockerfile.dev
    restart: unless-stopped
    env_file: .env
    ports:
      - "4000:4000"
    volumes:
      - .:/app
      - deps:/app/deps
      - build:/app/_build
    depends_on:
      - db

volumes:
  pgdata:
  deps:
  build:
```

**Step 5: Update `config/dev.exs` for Docker database**

Replace the Repo config in `config/dev.exs` to use DATABASE_URL:

```elixir
config :shortener, Shortener.Repo,
  url: System.get_env("DATABASE_URL") || "ecto://postgres:postgres@localhost/shortener_dev",
  stacktrace: true,
  show_sensitive_data_on_connection_error: true,
  pool_size: 10
```

**Step 6: Update `config/runtime.exs`**

Ensure `config/runtime.exs` uses DATABASE_URL and SECRET_KEY_BASE from env for all envs (not just prod). The default Phoenix scaffold already handles prod. Ensure dev works in Docker too by updating the Repo config.

**Step 7: Update `.gitignore`** - add `.env` to the existing gitignore

**Step 8: Init git and commit**

```bash
cd /Users/frankferreira/git/frank/poc/url-shortener-phoenix
git init
git add -A
git commit -m "feat: scaffold Phoenix project with Docker infrastructure"
```

---

### Task 2: Ecto schema, migration, and context

**Files:**
- Create: `lib/shortener/url.ex`
- Create: `lib/shortener/urls.ex`
- Create: `priv/repo/migrations/*_create_urls.exs`
- Create: `test/shortener/urls_test.exs`

**Step 1: Generate the migration**

```bash
cd /Users/frankferreira/git/frank/poc/url-shortener-phoenix
mix ecto.gen.migration create_urls
```

**Step 2: Write the migration**

Edit the generated migration file in `priv/repo/migrations/`:

```elixir
defmodule Shortener.Repo.Migrations.CreateUrls do
  use Ecto.Migration

  def change do
    create table(:urls) do
      add :original_url, :text, null: false
      add :short_code, :string, size: 10, null: false
      add :clicks, :integer, default: 0, null: false

      timestamps()
    end

    create unique_index(:urls, [:short_code])
  end
end
```

**Step 3: Create the schema `lib/shortener/url.ex`**

```elixir
defmodule Shortener.Url do
  use Ecto.Schema
  import Ecto.Changeset

  schema "urls" do
    field :original_url, :string
    field :short_code, :string
    field :clicks, :integer, default: 0

    timestamps()
  end

  @doc false
  def changeset(url, attrs) do
    url
    |> cast(attrs, [:original_url, :short_code])
    |> validate_required([:original_url, :short_code])
    |> validate_url(:original_url)
    |> unique_constraint(:short_code)
  end

  defp validate_url(changeset, field) do
    validate_change(changeset, field, fn _, value ->
      case URI.parse(value) do
        %URI{scheme: scheme, host: host}
        when scheme in ["http", "https"] and is_binary(host) and host != "" ->
          []

        _ ->
          [{field, "must be a valid URL"}]
      end
    end)
  end
end
```

**Step 4: Create the context `lib/shortener/urls.ex`**

```elixir
defmodule Shortener.Urls do
  import Ecto.Query
  alias Shortener.Repo
  alias Shortener.Url

  @code_length 7
  @alphabet Enum.concat([?a..?z, ?A..?Z, ?0..?9])

  def list_urls do
    Url
    |> order_by(desc: :inserted_at)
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
```

**Step 5: Create test `test/shortener/urls_test.exs`**

```elixir
defmodule Shortener.UrlsTest do
  use Shortener.DataCase

  alias Shortener.Urls

  describe "create_url/1" do
    test "creates a url with valid data" do
      assert {:ok, url} = Urls.create_url(%{"original_url" => "https://example.com"})
      assert url.original_url == "https://example.com"
      assert String.length(url.short_code) == 7
      assert url.clicks == 0
    end

    test "fails with invalid url" do
      assert {:error, changeset} = Urls.create_url(%{"original_url" => "not-a-url"})
      assert "must be a valid URL" in errors_on(changeset).original_url
    end

    test "fails with missing url" do
      assert {:error, changeset} = Urls.create_url(%{})
      assert "can't be blank" in errors_on(changeset).original_url
    end
  end

  describe "get_url_by_code/1" do
    test "returns url by short code" do
      {:ok, url} = Urls.create_url(%{"original_url" => "https://example.com"})
      assert found = Urls.get_url_by_code(url.short_code)
      assert found.id == url.id
    end

    test "returns nil for unknown code" do
      assert Urls.get_url_by_code("ZZZZZZZ") == nil
    end
  end

  describe "increment_clicks/1" do
    test "increments click count" do
      {:ok, url} = Urls.create_url(%{"original_url" => "https://example.com"})
      assert url.clicks == 0
      {:ok, updated} = Urls.increment_clicks(url)
      assert updated.clicks == 1
    end
  end

  describe "list_urls/0" do
    test "lists urls ordered by newest first" do
      {:ok, _first} = Urls.create_url(%{"original_url" => "https://first.com"})
      {:ok, second} = Urls.create_url(%{"original_url" => "https://second.com"})
      [head | _] = Urls.list_urls()
      assert head.id == second.id
    end
  end
end
```

**Step 6: Commit**

```bash
git add lib/shortener/url.ex lib/shortener/urls.ex priv/repo/migrations/ test/shortener/urls_test.exs
git commit -m "feat: add Url schema, Urls context, migration, and tests"
```

---

### Task 3: Redirect controller

**Files:**
- Create: `lib/shortener_web/controllers/redirect_controller.ex`
- Modify: `lib/shortener_web/router.ex`
- Create: `test/shortener_web/controllers/redirect_controller_test.exs`

**Step 1: Create `lib/shortener_web/controllers/redirect_controller.ex`**

```elixir
defmodule ShortenerWeb.RedirectController do
  use ShortenerWeb, :controller

  alias Shortener.Urls

  def show(conn, %{"code" => code}) do
    case Urls.get_url_by_code(code) do
      nil ->
        conn
        |> put_status(:not_found)
        |> text("Not found")

      url ->
        Urls.increment_clicks(url)
        redirect(conn, external: url.original_url)
    end
  end
end
```

**Step 2: Update `lib/shortener_web/router.ex`**

Add at the bottom, outside the existing scopes (but inside the router module):

```elixir
scope "/", ShortenerWeb do
  get "/:code", RedirectController, :show
end
```

IMPORTANT: This catch-all route MUST be the LAST route in the router file.

**Step 3: Create test `test/shortener_web/controllers/redirect_controller_test.exs`**

```elixir
defmodule ShortenerWeb.RedirectControllerTest do
  use ShortenerWeb.ConnCase

  alias Shortener.Urls

  describe "GET /:code" do
    test "redirects to original url", %{conn: conn} do
      {:ok, url} = Urls.create_url(%{"original_url" => "https://example.com"})

      conn = get(conn, "/#{url.short_code}")
      assert redirected_to(conn) == "https://example.com"
    end

    test "increments click count", %{conn: conn} do
      {:ok, url} = Urls.create_url(%{"original_url" => "https://example.com"})
      assert url.clicks == 0

      get(conn, "/#{url.short_code}")

      updated = Urls.get_url_by_code(url.short_code)
      assert updated.clicks == 1
    end

    test "returns 404 for unknown code", %{conn: conn} do
      conn = get(conn, "/ZZZZZZZ")
      assert conn.status == 404
    end
  end
end
```

**Step 4: Commit**

```bash
git add lib/shortener_web/controllers/redirect_controller.ex lib/shortener_web/router.ex test/shortener_web/controllers/redirect_controller_test.exs
git commit -m "feat: add redirect controller with tests"
```

---

### Task 4: LiveView UI

**Files:**
- Create: `lib/shortener_web/live/home_live.ex`
- Create: `lib/shortener_web/live/home_live.html.heex`
- Modify: `lib/shortener_web/router.ex` (update "/" route)
- Create: JS hook for clipboard copy

**Step 1: Update router - replace the default "/" route**

In `lib/shortener_web/router.ex`, in the `scope "/", ShortenerWeb` block that has `pipe_through :browser`, replace the existing `get "/", PageController, :home` with:

```elixir
live "/", HomeLive
```

**Step 2: Create `lib/shortener_web/live/home_live.ex`**

```elixir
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
```

**Step 3: Create `lib/shortener_web/live/home_live.html.heex`**

```heex
<div class="mx-auto max-w-2xl py-10 px-4">
  <h1 class="text-4xl font-bold text-center mb-8 bg-gradient-to-r from-indigo-500 to-purple-500 bg-clip-text text-transparent">
    URL Shortener
  </h1>

  <.flash_group flash={@flash} />

  <form phx-submit="shorten" class="flex gap-2 mb-6">
    <input
      type="text"
      name="url"
      value={@form["url"].value}
      placeholder="Cole sua URL aqui..."
      class="flex-1 px-4 py-3 bg-slate-800 border border-slate-600 rounded-lg text-slate-200 placeholder-slate-400 focus:border-indigo-500 focus:outline-none"
    />
    <button
      type="submit"
      class="px-6 py-3 bg-indigo-500 hover:bg-indigo-600 text-white rounded-lg font-medium transition-colors"
    >
      Encurtar
    </button>
  </form>

  <%= if @short_url do %>
    <div class="flex items-center gap-2 p-4 bg-slate-800 border border-slate-600 rounded-lg mb-8">
      <a href={@short_url} target="_blank" class="text-indigo-400 flex-1 break-all">
        {@short_url}
      </a>
      <button
        id="copy-btn"
        phx-hook="Clipboard"
        data-clipboard-text={@short_url}
        class="px-4 py-2 bg-slate-600 hover:bg-slate-500 text-slate-200 rounded-md text-sm whitespace-nowrap transition-colors"
      >
        <%= if @copied, do: "Copiado!", else: "Copiar" %>
      </button>
    </div>
  <% end %>

  <%= if @urls != [] do %>
    <table class="w-full">
      <thead>
        <tr>
          <th class="text-left p-3 border-b-2 border-slate-600 text-slate-400 text-sm uppercase tracking-wider">
            URL Original
          </th>
          <th class="text-left p-3 border-b-2 border-slate-600 text-slate-400 text-sm uppercase tracking-wider">
            Curta
          </th>
          <th class="text-center p-3 border-b-2 border-slate-600 text-slate-400 text-sm uppercase tracking-wider">
            Cliques
          </th>
        </tr>
      </thead>
      <tbody>
        <%= for url <- @urls do %>
          <tr>
            <td class="p-3 border-b border-slate-800 text-sm max-w-[250px] truncate" title={url.original_url}>
              <a href={url.original_url} target="_blank" class="text-indigo-400 hover:underline">
                {url.original_url}
              </a>
            </td>
            <td class="p-3 border-b border-slate-800 text-sm">
              <a href={"#{ShortenerWeb.Endpoint.url()}/#{url.short_code}"} target="_blank" class="text-indigo-400 hover:underline">
                {url.short_code}
              </a>
            </td>
            <td class="p-3 border-b border-slate-800 text-sm text-center tabular-nums">
              {url.clicks}
            </td>
          </tr>
        <% end %>
      </tbody>
    </table>
  <% else %>
    <p class="text-center py-8 text-slate-500">Nenhuma URL encurtada ainda.</p>
  <% end %>
</div>
```

**Step 4: Add Clipboard JS hook**

Edit `assets/js/app.js` and add the hook before the LiveSocket creation:

```js
let Hooks = {};

Hooks.Clipboard = {
  mounted() {
    this.el.addEventListener("click", () => {
      const text = this.el.dataset.clipboardText;
      navigator.clipboard.writeText(text).then(() => {
        this.pushEvent("copied", {});
      });
    });
  },
};
```

Then pass hooks to LiveSocket:

```js
let liveSocket = new LiveSocket("/live", Socket, {
  hooks: Hooks,
  longPollFallbackMs: 2500,
  params: { _csrf_token: csrfToken },
});
```

**Step 5: Set dark background in root layout**

In `lib/shortener_web/components/layouts/root.html.heex`, add dark background class to `<body>`:

```html
<body class="bg-slate-900 text-slate-200 antialiased">
```

**Step 6: Commit**

```bash
git add lib/shortener_web/live/ lib/shortener_web/router.ex assets/js/app.js lib/shortener_web/components/layouts/root.html.heex
git commit -m "feat: add LiveView UI with real-time updates and clipboard hook"
```

---

### Task 5: Build, run, and verify

**Step 1: Start all containers**

```bash
cd /Users/frankferreira/git/frank/poc/url-shortener-phoenix
docker compose up --build -d
```

**Step 2: Wait for services to be ready**

```bash
sleep 10
docker compose logs --tail=10
```

Expected: "Access ShortenerWeb.Endpoint at http://localhost:4000"

**Step 3: Run tests inside the container**

```bash
docker compose exec app mix test
```

Expected: All tests pass.

**Step 4: Verify in browser**

Open `http://localhost:4000`. Should show the URL shortener UI with dark theme.

**Step 5: Final commit if any adjustments needed**
