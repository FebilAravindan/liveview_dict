# Suggestion Box — Design Spec

**Date:** 2026-05-30
**Status:** Approved (design); pending spec review
**App:** Nila Malayalam Dictionary (`:nila`, modules under `Olam` / `OlamWeb`)

## Goal

Let visitors send a free-text suggestion from any page of the site. The site
owner reads submitted suggestions on a private, password-protected admin page.
No database server is required.

## Context & Constraints

- The app currently runs **without a database**: `Olam.Repo` is commented out in
  the supervision tree (`lib/nila/application.ex:12`), there are no migrations,
  and DB config is commented out. The dictionary loads from CSV files into ETS
  (`Olam.FastDictCache`).
- The mailer uses `Swoosh.Adapters.Local` (does not send real email).
- The app deploys to a long-lived EC2 instance (`setup_ec2.sh`) with a
  persistent disk, so a file on disk survives restarts and redeploys.
- The root layout (`lib/nila_web/components/layouts/root.html.heex`) wraps the
  app and already exposes a CSRF token via `get_csrf_token()`.
- The `:browser` router pipeline already includes `protect_from_forgery`.

These constraints drive two decisions: store suggestions in a **flat file**
(no DB, matches the app's existing file-based data grain), and submit via a
**plain HTML form** (the footer lives in the shared root layout, where a normal
POST form is simpler and more reliable than embedding LiveView).

## User-Facing Behaviour

### Submitting (every page, footer)
- A compact "Send us a suggestion" form appears in the site footer on every page.
- Fields: a single message text box + a "Send" button. **Anonymous** — no name
  or email collected.
- A hidden honeypot field is included to trap spam bots.
- On success: the page reloads and shows a flash message
  ("Thanks for your suggestion! 🙏").
- On validation error: the page reloads with a friendly error flash and the
  suggestion is not saved.

### Reading (private admin page)
- URL: `/admin/suggestions`.
- Protected by HTTP Basic Auth (`Plug.BasicAuth`). Credentials come from
  environment variables `ADMIN_USER` / `ADMIN_PASSWORD`, with dev defaults so it
  works locally.
- Renders a static HTML table of all suggestions, newest-first, each with its
  timestamp.

## Architecture

Four small, independently-testable pieces.

### 1. Context: `Olam.Suggestions`
Single public interface for the feature.

- `create(attrs) :: {:ok, suggestion} | {:error, Ecto.Changeset.t()}`
  - Validates input via an Ecto **embedded schema** (no DB / Repo involved):
    `body` is required and capped at ~2000 characters.
  - On valid input, builds a record (`id`, `body`, `inserted_at`) and appends it
    to the storage file as one JSON line.
- `list() :: [map()]`
  - Reads the storage file, parses each line, returns records newest-first.
  - Returns `[]` if the file does not exist yet.

The embedded schema (`Olam.Suggestions.Suggestion`) holds fields `body`,
`id`, `inserted_at` and a `changeset/2` used for validation and for building the
footer form via `Phoenix.Component.to_form/1`.

### 2. Storage (flat JSONL file)
- Append-only file; one JSON object per line: `{"id", "body", "inserted_at"}`.
- `id` is a generated unique value (e.g. `Ecto.UUID.generate/0`, available via
  the existing `ecto` dep). `inserted_at` is an ISO-8601 UTC timestamp.
- Writes use append mode (`File.write(path, line, [:append])`). Append-only keeps
  writes simple; suggestion volume is low enough that write contention is a
  non-issue for this app.
- Path is configuration-driven: `Application.get_env(:nila, :suggestions_file)`.
  - Dev/test default: a writable path under the project (e.g.
    `priv/data/suggestions.jsonl`), with test using a temp path override.
  - Prod: set via env var in `config/runtime.exs` to a persistent, writable
    location on the EC2 disk.

### 3. Submission: `OlamWeb.SuggestionController`
- Route: `POST /suggestions` through the existing `:browser` pipeline (so CSRF is
  enforced).
- Footer form: a plain HTML `<form method="post" action={~p"/suggestions"}>` in
  the root layout, containing the CSRF token, a `textarea` for the message, a
  hidden honeypot input, and a submit button. Styled to stay visually compact.
- `create/2`:
  - If the honeypot field is filled → redirect back as if successful, save
    nothing (don't tip off bots).
  - Otherwise call `Olam.Suggestions.create/1`.
    - `{:ok, _}` → redirect back (to referer, else `/`) with success flash.
    - `{:error, _}` → redirect back with error flash.

### 4. Admin: `OlamWeb.AdminSuggestionController`
- New router scope `/admin` with `pipe_through [:browser, :admin_auth]`.
- `:admin_auth` pipeline runs `Plug.BasicAuth` with credentials from
  `Application.get_env(:nila, :admin_auth)` (populated from `ADMIN_USER` /
  `ADMIN_PASSWORD` in `config/runtime.exs`, dev defaults in `config/dev.exs`).
- `index/2` calls `Olam.Suggestions.list/0` and renders a static HTML table
  (`AdminSuggestionHTML` + `index.html.heex`). Controller-rendered (not
  LiveView) so Basic Auth fully covers the page.

## Data Flow

```
Visitor types message in footer form
  → POST /suggestions (CSRF-protected)
    → SuggestionController.create
      → honeypot? → redirect back (no save)
      → Olam.Suggestions.create/1
          → validate (embedded changeset)
          → append JSON line to suggestions file
      → redirect back with flash

Owner opens /admin/suggestions
  → Plug.BasicAuth challenge
    → AdminSuggestionController.index
      → Olam.Suggestions.list/0 (read + parse file, newest-first)
      → render HTML table
```

## Error Handling

- Blank or oversized message → changeset error → friendly flash, nothing saved.
- Honeypot field filled → pretend success, drop silently.
- Reading a missing storage file → treated as empty list (`[]`).
- File-write failure → logged and a generic error flash shown.
- Missing admin credentials in prod → Basic Auth fails closed (no access).

## Flash Rendering

Suggestions are submitted via a controller redirect; the flash is set in the
session and must be rendered on the page the visitor lands on (the LiveView home
page picks it up via `fetch_live_flash`). During implementation, verify the
landing page's layout renders a flash group (e.g. `<.flash_group flash={@flash} />`
in `app.html.heex`) and add it if missing.

## Testing

**Context (`Olam.Suggestions`):**
- `create/1` appends a single parseable JSON line.
- `create/1` rejects a blank body and an oversized body.
- `list/0` returns records newest-first.
- `list/0` returns `[]` when the file does not exist.
- Tests point `:suggestions_file` at a temp path.

**Controllers:**
- `POST /suggestions` saves a suggestion and redirects with a success flash.
- A filled honeypot field results in no saved suggestion.
- `GET /admin/suggestions` returns `401` without auth and `200` with valid auth,
  and lists previously submitted suggestions.

## Files to Add / Change

Add:
- `lib/nila/suggestions.ex` — context + `Suggestion` embedded schema + file I/O.
- `lib/nila_web/controllers/suggestion_controller.ex` — `create/2`.
- `lib/nila_web/controllers/admin_suggestion_controller.ex` — `index/2`.
- `lib/nila_web/controllers/admin_suggestion_html.ex` + `admin_suggestion_html/index.html.heex`.
- Tests under `test/`.

Change:
- `lib/nila_web/router.ex` — `POST /suggestions`; `/admin` scope + `:admin_auth`
  pipeline + `/admin/suggestions`.
- `lib/nila_web/components/layouts/root.html.heex` — footer form.
- `lib/nila_web/components/layouts/app.html.heex` — ensure flash rendering
  (verify during implementation).
- `config/config.exs` / `config/dev.exs` / `config/runtime.exs` —
  `:suggestions_file` path and `:admin_auth` credentials.

## Out of Scope (v1 / YAGNI)

- Delete / mark-read in the admin page (file is append-only; edit the file
  directly if needed). Easy follow-up.
- Categories, tags, or status workflow.
- Email notifications on new suggestions.
- Rate limiting beyond the honeypot.
