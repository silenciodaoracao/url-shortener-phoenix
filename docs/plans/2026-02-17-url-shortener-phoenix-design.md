# URL Shortener Phoenix - Design

## Scope

MVP: shorten URLs, redirect, click counter, real-time updates. No authentication.

## Stack

- **App:** Elixir + Phoenix + LiveView
- **Database:** PostgreSQL via Ecto
- **Infrastructure:** Docker Compose (2 containers: app + db)

## Architecture

Two containers: Phoenix app (port 4000) and PostgreSQL (port 5432).
LiveView handles the interactive UI. A plain controller handles redirects.

## Database Schema

Single table `urls`:
- `id` SERIAL PRIMARY KEY
- `original_url` TEXT NOT NULL
- `short_code` VARCHAR(10) UNIQUE NOT NULL
- `clicks` INTEGER DEFAULT 0
- `inserted_at` / `updated_at` TIMESTAMPS

## Routes

- `GET /` - LiveView with form + URL history table
- `GET /:code` - RedirectController, redirects to original URL, increments clicks

## LiveView Features

- Form to shorten URL
- Short URL display with copy button (JS hook)
- History table with click counts
- Real-time updates via PubSub when new URLs are created or clicks change

## Short Code Generation

Random 7-character alphanumeric string generated in Elixir.

## Docker

- `app`: Multi-stage Dockerfile (build + runtime)
- `db`: postgres:16-alpine
- Volume for DB persistence
