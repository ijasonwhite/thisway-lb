# Changelog

All notable changes to the **thisway** binaries are documented here. This
project adheres to [Semantic Versioning](https://semver.org/) and the format is
based on [Keep a Changelog](https://keepachangelog.com/).

## [1.1.1] — 2026-08-02

### Added
- **Content-aware health check** (`content_health_check`, off by default). On
  top of the JSON heartbeat, the active checker fetches a real page
  (`content_health_path`, default `/`) from each origin using
  `content_health_host` as the `Host` header and requires the body to be valid
  UTF-8 text. An origin serving corrupted/garbled content its heartbeat can't
  see is marked unhealthy and pulled from rotation — and **auto-returns** once
  its content recovers, with no manual drain. Any HTTP status is accepted as
  long as the body is real text (a login/challenge page still passes); it only
  trips on garbage bytes. Runtime-toggleable via `ctl set content_health_check /
  content_health_host / content_health_path`, the admin API, and the Config tab.
  Runs out of band on the health interval, so it adds no client latency.

## [1.1.0] — 2026-08-02

### Added
- **Public admin hostname.** `web_public_host` (e.g. `lb1.example.com`) serves
  the browser control plane through the main `:80`/`:443` listeners instead of
  the loopback `web_listen` port, so the panel is reachable in a browser with no
  SSH tunnel. Cloudflare-fronted by design: the socket peer must be a Cloudflare
  edge IP (making `CF-Connecting-IP` trustworthy), `web_allowed_ips` is matched
  against that real client IP, and password + session auth still apply. Runtime:
  `ctl web-host <host>|off`.
- **Two-factor authentication (TOTP).** Per-account authenticator codes
  (RFC 6238; works with Google Authenticator / 1Password / Authy). Enrol from
  the panel with a scannable **QR code** (bundled pure-Go, dependency-free QR
  encoder) or a manual key; a pending secret only activates once you confirm a
  working code, so a mis-scan can't lock you out. Recovery: `ctl web-mfa off
  <username>`.
- **Multiple admin accounts.** `web_users` — each with its own password and its
  own optional MFA. Manage from the panel or `ctl web-user
  list|add|remove|passwd|rename`. Existing single-account configs keep working.
- **Origin response probe.** Send a one-off request straight to a single
  origin's address with a chosen `Host` header and inspect the raw status,
  headers and body (decoded, or a hex dump if binary) — from the panel's
  **Test** button / **Probe** tab or the admin API. Spots an origin serving
  wrong/corrupted content for a hostname without shelling in.
- **Optional origin response validation with failover.** `validate_responses`
  (off by default): before serving a 2xx text/HTML/JSON/XML response, verify the
  decoded body is valid UTF-8; if an origin returns corrupted content its health
  check can't see, the request fails over to another origin or returns `502` and
  the origin is tripped via passive health. Bounded to bodies under 1 MiB, so
  downloads and streaming are untouched.

### Changed
- **Redesigned login page** — a centred, branded card (theme-aware) with a
  two-step reveal of the authenticator-code field when MFA is enabled.

## [1.0.2] — 2026-07-28

### Added
- **RFC 7239 `Forwarded` header.** Origins now also receive the standardised
  `Forwarded` header (`for=…;host=…;proto=…`) alongside the `X-Forwarded-*`
  family — any inbound chain is preserved and this hop appended. `strip_xff`
  now removes both the `X-Forwarded-For` and `Forwarded` headers.

## [1.0.1] — 2026-07-28

### Fixed
- **X-Forwarded-For pass-through.** The inbound `X-Forwarded-For` chain is now
  preserved and extended toward the origin (the LB's hop is appended), instead
  of being replaced with only the immediate peer. Behind Cloudflare this means
  the origin's `X-Forwarded-For` again shows the real client IP rather than
  Cloudflare's edge IP. `X-Forwarded-Host`/`X-Forwarded-Proto` and all other
  client headers were already forwarded; `strip_xff` still removes the header.

## [1.0.0] — 2026-07-28

First public binary release. Built as a single static binary with zero runtime
dependencies (Go standard library only) for `linux/amd64`, `linux/arm64`,
`darwin/arm64`, `darwin/amd64` and `windows/amd64`.

### Routing & balancing
- Hostname routing to named origin groups; balancing never crosses a group.
- Wildcard host matching (`*.example.com`); unmatched hostnames get `421`
  (or a configurable default group).
- Smooth weighted round-robin and health-aware client **affinity** (rendezvous
  hashing) with optional signed-cookie stickiness and per-origin weights.
- Per-host `host_override` (rewrite the upstream Host header) and header
  stripping (`strip_cf_headers`, `strip_xff`).

### Health & resilience
- Active heartbeats with configurable interval/timeout/rise/fall and optional
  JSON status-field checks; optional webhook on state changes.
- Passive circuit breaker (trip an origin out after consecutive live failures).
- Idempotent-request retry on another origin, fail-open mode, and slow-start
  ramp for recovered origins.
- Graceful drain (stop new clients, let existing finish).

### TLS & Cloudflare
- HTTPS termination with **multiple SNI certificates** selected per handshake;
  hot add/replace/remove with no restart.
- Optional client-certificate requirement (Authenticated Origin Pulls).
- `behind_cloudflare` client identity from `CF-Connecting-IP`.
- **Cloudflare-only lockdown** — serve only Cloudflare edge IP ranges (checked
  on the socket peer), with optional live refresh of the ranges.

### Headers
- Response-header rewriting: remove headers (e.g. `Server`, `X-Powered-By`) and
  set headers (e.g. security headers) on every origin response.
- Optional `X-Thisway-Origin` response header naming the chosen origin.

### Web dashboard & CLI
- Built-in web dashboard (off by default, loopback-bound, IP-allowlisted,
  PBKDF2 login) with:
  - Live **Overview**: server-sampled request-rate / error-rate / p95-latency
    trends, response-status and method breakdowns, per-origin traffic, and a
    filterable & sortable recent-events log.
  - **Analytics**: traffic by host, country (Cloudflare `CF-IPCountry`), path
    and referrer, plus per-origin reliability (probe availability, flap count,
    probe sparkline) and connection stats (retries, WebSocket upgrades,
    over-capacity, TLS-version mix).
  - Full runtime management of origins, groups, hosts, TLS and every runtime
    setting, each with an in-page help "Key".
- `thisway ctl` CLI covering the same admin API — manage everything with no
  restart.

### Operations
- Single JSON config file; most settings runtime-adjustable without a restart.
- SIGHUP config reload, systemd socket activation, graceful shutdown.
- Prometheus `/metrics` (latency histograms, per-origin counters) and
  structured logs (text/JSON) with `CF-Ray` correlation.

[1.0.2]: https://github.com/ijasonwhite/thisway-lb/releases/tag/v1.0.2
[1.0.1]: https://github.com/ijasonwhite/thisway-lb/releases/tag/v1.0.1
[1.0.0]: https://github.com/ijasonwhite/thisway-lb/releases/tag/v1.0.0
