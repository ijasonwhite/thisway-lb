# thisway

A lightweight, single-binary HTTP load balancer for Linux (and macOS/Windows).
Zero runtime dependencies, one JSON config file, a built-in web dashboard and
CLI. Cloudflare-native.

> This repository distributes the **compiled binaries** and documentation only.
> The source code is private. Binaries are published on the
> [Releases](https://github.com/ijasonwhite/thisway-lb/releases) page with
> SHA-256 checksums.

---

## Features

- **Hostname routing + origin groups** — each hostname maps to one named pool;
  balancing never crosses a group. Wildcards (`*.example.com`) supported;
  unknown hostnames get `421`.
- **Balancing** — smooth weighted round-robin, or health-aware client
  **affinity** (rendezvous hashing, optional signed cookie), per-origin weights.
- **Health** — active heartbeats (JSON status probe) plus a passive circuit
  breaker; idempotent requests retry on another origin; slow-start ramp for
  recovered origins. Optional **content-aware** check pulls an origin serving
  garbled/corrupted bodies its heartbeat can't see, and auto-returns it once
  the content recovers.
- **TLS / SNI** — terminate HTTPS with multiple certificates selected per
  handshake by hostname; hot add/replace/remove, no restart. Ideal for a
  Cloudflare **Origin CA** cert per zone.
- **Cloudflare-native** — real client IP from `CF-Connecting-IP`, optional
  **Cloudflare-only lockdown** (serve only Cloudflare edge IPs, else `403`),
  header stripping for origins behind their own WAF.
- **Response-header rewriting** — strip headers (`Server`, `X-Powered-By`) or
  set them (`Strict-Transport-Security`, …) on every response.
- **Web dashboard** — live analytics (request-rate/error/latency trends,
  latency percentiles, status/method/host/country/path/referrer breakdowns,
  per-origin reliability), plus full runtime management of origins, groups,
  hosts, TLS, and every runtime setting. Off by default, IP-allowlisted, login.
- **Multi-user admin + 2FA** — multiple admin accounts, each with its own
  password and optional **TOTP** two-factor (RFC 6238; QR or manual enrolment,
  works with Google Authenticator / 1Password / Authy). Manage in-panel or via
  `ctl web-user` / `ctl web-mfa`.
- **Public admin hostname** — optionally serve the panel on a Cloudflare-fronted
  hostname (`web_public_host`) instead of a loopback port: no SSH tunnel, with
  Cloudflare-edge + IP-allowlist + password + 2FA all enforced.
- **Origin response probe** — send a one-off request to a single origin with a
  chosen `Host` header and inspect the raw status/headers/body (panel **Test**
  button, **Probe** tab, or admin API) to catch a misbehaving origin fast.
- **Response validation & failover** — optionally verify a 2xx text/JSON/XML
  body is valid before serving; if an origin returns corrupted content its
  health check can't see, fail over to another origin (or `502`) and trip it.
- **CLI** (`thisway ctl`) — manage everything from the shell, no restart.
- **Ops-friendly** — SIGHUP config reload, systemd socket activation, graceful
  shutdown, Prometheus `/metrics`, structured logs with `CF-Ray` correlation.

---

## Install

Binaries are available for `linux/amd64`, `linux/arm64`, `darwin/arm64`,
`darwin/amd64` and `windows/amd64`.

### Quick install (Linux / macOS)

```sh
curl -fsSL https://raw.githubusercontent.com/ijasonwhite/thisway-lb/main/install.sh | sh
```

This downloads the right binary for your OS/arch, **verifies its SHA-256
checksum**, and installs it to `/usr/local/bin/thisway`.

### Manual install

Download the binary for your platform (replace `latest` with a version tag to
pin one):

```sh
# Linux amd64
curl -fsSL -o thisway https://github.com/ijasonwhite/thisway-lb/releases/latest/download/thisway-linux-amd64
# Linux arm64
curl -fsSL -o thisway https://github.com/ijasonwhite/thisway-lb/releases/latest/download/thisway-linux-arm64
# macOS Apple Silicon
curl -fsSL -o thisway https://github.com/ijasonwhite/thisway-lb/releases/latest/download/thisway-darwin-arm64

chmod +x thisway
sudo mv thisway /usr/local/bin/
thisway -version
```

Windows: download `thisway-windows-amd64.exe` from the Releases page.

### Verify the download

Every release includes a `CHECKSUMS.txt`. Verify before running:

```sh
curl -fsSL -O https://github.com/ijasonwhite/thisway-lb/releases/latest/download/CHECKSUMS.txt
sha256sum -c CHECKSUMS.txt --ignore-missing   # Linux
shasum -a 256 -c CHECKSUMS.txt --ignore-missing  # macOS
```

---

## Quick start

1. Create a config (start from [`config.example.json`](config.example.json)):

```json
{
  "listen": ":8080",
  "admin_listen": "127.0.0.1:9090",
  "strategy": "round_robin",
  "groups": {
    "web": {
      "origins": [
        { "name": "app1", "url": "http://10.0.0.11:8080", "health_url": "http://10.0.0.11:8080/health" },
        { "name": "app2", "url": "http://10.0.0.12:8080", "health_url": "http://10.0.0.12:8080/health" }
      ]
    }
  },
  "hosts": { "www.example.com": { "group": "web" } },
  "default_group": "web"
}
```

2. Validate and run:

```sh
thisway -config config.json -check     # validate only
thisway -config config.json            # run
```

Point your DNS (or Cloudflare) at the machine, and traffic to `:8080` is
balanced across the origins in the `web` group.

### Command-line flags

```
thisway -config PATH      run with a config file (default config.json)
thisway -config PATH -check   validate the config and exit
thisway -web              enable the web UI for this run
thisway -web-listen ADDR  override the web UI listen address
thisway -version          print version
thisway hash-password     create a web_password_hash (prompts, no echo)
thisway ctl ...           control a running instance (see below)
```

---

## Run as a service (systemd)

```sh
sudo useradd --system --no-create-home --shell /usr/sbin/nologin thisway
sudo mkdir -p /etc/thisway
sudo cp config.json /etc/thisway/config.json
sudo chown -R thisway:thisway /etc/thisway
sudo chmod 600 /etc/thisway/config.json     # if it holds secrets

sudo cp thisway.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now thisway
sudo systemctl status thisway
journalctl -u thisway -f
```

The provided [`thisway.service`](thisway.service) runs as an unprivileged
`thisway` user with `CAP_NET_BIND_SERVICE` so it can bind `:80`/`:443` without
root, and hardening (`ProtectSystem=strict`, `NoNewPrivileges`, private tmp).

---

## Configuration reference

See [`config.example.json`](config.example.json) for the full shape. Key fields:

| Key | Meaning |
| --- | --- |
| `listen` | Plain-HTTP listener (e.g. `:80`, `:8080`; empty with `listen_tls` = HTTPS only). |
| `listen_tls` | HTTPS listener, e.g. `:443`. Needs `tls_cert`/`tls_key` (the SNI fallback cert). |
| `tls_certs` | Additional SNI certs `[{label?, cert, key}]`, chosen per handshake by hostname. Run TLS for several zones on one instance. |
| `tls_client_ca` | Require client certs signed by this CA (e.g. Cloudflare Authenticated Origin Pulls). |
| `origin_tls_skip_verify` | Encrypt to `https://` origins without verifying their certs. |
| `admin_listen` | Admin/CLI listener — keep it private (default loopback). Empty disables the admin API and `ctl`. |
| `admin_token` | Bearer token for the admin API. Env `LB_ADMIN_TOKEN` overrides. |
| `persist_changes` | Write runtime `ctl`/web edits back to the config file. |
| `web_enabled` | Serve the web UI. Default `false`; `-web` enables it for one run. |
| `web_listen` | Web UI listener. Default `127.0.0.1:8976` (loopback only). |
| `web_allowed_ips` | Web UI IP allowlist (exact IPs / CIDRs). Requests outside get `403` before login. |
| `web_username` / `web_password_hash` | Login. Create the hash with `thisway hash-password`. |
| `strategy` | `round_robin` or `affinity` (global default; groups may override). |
| `affinity_cookie` / `affinity_cookie_secret` | Signed-cookie affinity (survives IP changes). Empty = IP-hash affinity. |
| `behind_cloudflare` | Take client IP from `CF-Connecting-IP`. Enable only when actually behind Cloudflare. |
| `cloudflare_only` | Serve only Cloudflare edge IPs (checked on the socket peer); others get `403`. |
| `cloudflare_ips_auto_update` | Refresh Cloudflare's IP ranges from their live endpoints (fallback to a built-in list). |
| `fail_open` | With zero healthy origins: `false` → 503, `true` → try them anyway. |
| `retry_idempotent` | Replay GET/HEAD/OPTIONS once on connection failure. Default true. |
| `slow_start_seconds` | Ramp window for a recovered origin's share. 0 = off. |
| `add_origin_header` | Add `X-Thisway-Origin: <name>` to responses (off by default). |
| `resp_headers_remove` / `resp_headers_set` | Strip / set response headers on every origin response. |
| `slow_request_ms` | Log successful requests slower than this as `slow` events (default 1000). |
| `event_log_size` | In-memory recent-events ring size (default 200). |
| `access_log` / `log_format` / `log_level` | Per-request logs; `text`/`json`; `debug`..`error`. |
| `max_header_bytes` / `max_body_bytes` / `max_concurrent` | Limits (0 = unlimited where applicable). |
| `groups` | Named origin pools: `{"web": {"strategy"?, "origins": [...]}}`. |
| `hosts` | Hostname → group routing, with optional `host_override`, `strip_cf_headers`, `strip_xff`. Keys may be `*.example.com`. |
| `default_group` | Where unmatched hostnames go. Empty = reject them with `421`. |
| `health` | Active heartbeat: `interval_seconds`, `timeout_seconds`, `rise`, `fall`, optional JSON status checks, `webhook_url`. |
| `passive` | Circuit breaker: trip an origin after N consecutive live-traffic failures. |

Most behaviour flags (`fail_open`, `retry_idempotent`, `behind_cloudflare`,
`slow_start_seconds`, `max_concurrent`, `max_body_bytes`, `access_log`,
`log_level`, response headers, cloudflare-only, affinity cookie, …) are
**runtime-settable** from the web UI or `ctl` with no restart. Listeners, the
TLS client CA, the global strategy, `max_header_bytes` and the health cadence
need a restart.

---

## CLI — `thisway ctl`

Manage a running instance via its admin listener (default
`http://127.0.0.1:9090`; set `LB_ADMIN`/`LB_ADMIN_TOKEN` to point elsewhere):

```sh
thisway ctl status                      # health of every origin
thisway ctl stats                       # traffic statistics
thisway ctl watch                       # live dashboard in the terminal

thisway ctl add web3 http://10.0.0.13:8080 group=web weight=2
thisway ctl edit web3 http://10.0.0.14:8080
thisway ctl drain web1                  # stop new clients, let existing finish
thisway ctl undrain web1
thisway ctl remove web3
thisway ctl check web1                  # force a health probe now

thisway ctl group add api strategy=affinity
thisway ctl host add api.example.com api
thisway ctl tls add cert=z.crt key=z.key   # add/replace an SNI cert (hot)

thisway ctl cloudflare-only on          # serve only Cloudflare edge IPs
thisway ctl affinity-cookie lb_aff      # signed-cookie affinity
thisway ctl response-header set X-Content-Type-Options nosniff
thisway ctl set validate_responses on   # fail over on garbled origin responses
thisway ctl set content_health_check on # pull origins serving garbled content
thisway ctl set content_health_host example.com  # Host header for the content probe
thisway ctl set log_level debug         # change a runtime setting live
thisway ctl reload                      # re-read the config file (= SIGHUP)

thisway ctl web-user add alice          # admin accounts (prompts for password)
thisway ctl web-user list               # list accounts + whether 2FA is on
thisway ctl web-mfa off alice           # disable an account's 2FA (recovery)
thisway ctl web-host lb1.example.com    # serve the panel on a public CF host
thisway ctl web-allow 203.0.113.5       # add an IP to the panel allowlist
```

Run `thisway ctl` with no arguments for the full command list.

---

## Web dashboard

Off by default. To enable:

```sh
thisway hash-password                    # set the login password hash
# put the hash in config as web_password_hash, then:
sudo thisway ctl web enable              # or run with -web
```

It binds to loopback (`127.0.0.1:8976`) and is gated by an **IP allowlist** and
username/password login. To reach it from your machine, tunnel over SSH:

```sh
ssh -L 8976:127.0.0.1:8976 user@your-server
# then open http://127.0.0.1:8976
```

The dashboard gives you a live **Overview** (request-rate / error-rate /
p95-latency trends, status & method breakdowns, per-origin traffic and a
filterable/sortable recent-events log), an **Analytics** tab (traffic by host,
country, path and referrer, plus per-origin reliability and connection stats),
and full management of **Origins / Groups / Hosts / TLS / Config** — with a
built-in help "Key" on every tab explaining each control.

For safety, the IP allowlist and the login password are managed only from the
CLI (`thisway ctl web-allow …`, `thisway hash-password`), never from the web UI
they protect.

---

## TLS & Cloudflare

Run behind Cloudflare with end-to-end TLS:

1. In Cloudflare, create an **Origin CA** certificate for your zone and save the
   cert + key on the server.
2. Point `listen_tls` at `:443` and load the cert via `tls_cert`/`tls_key` (or
   `thisway ctl tls add cert=… key=…`). Add one cert per zone for **Full
   (strict)** across several zones on one instance.
3. Set `behind_cloudflare: true` so the real client IP comes from
   `CF-Connecting-IP`.
4. Optionally set `cloudflare_only: true` so only Cloudflare's edge IPs can
   reach the origin directly — everything else gets `403`.
5. Optionally point `tls_client_ca` at Cloudflare's **Authenticated Origin
   Pulls** CA to require client certs.

---

## Admin API (for automation / monitoring)

All under the admin listener; the same API drives `ctl` and the web UI.

```
GET  /healthz        200 if >=1 origin healthy (no auth)
GET  /status         per-origin health
GET  /stats          per-origin traffic + latency percentiles
GET  /metrics        Prometheus exposition (latency histograms, per-origin counters)
GET  /timeseries     server-sampled metric history for trend charts
GET  /breakdown      request counts by HTTP status code and method
GET  /analytics      traffic by host / country / path / referrer
GET  /reliability    per-origin probe availability + retry/TLS/upgrade stats
```

Plus `POST`/`PUT`/`DELETE` endpoints for origins, groups, hosts, TLS and every
runtime setting (see `thisway ctl` — it wraps them).

---

## Security notes

- Keep `admin_listen` on loopback (or firewalled) — it has no auth by default;
  set `admin_token` if it must be exposed.
- The web UI is off by default, loopback-bound, IP-allowlisted, and
  password-protected (PBKDF2, signed HttpOnly sessions).
- Passwords are never handled in plaintext by the tooling — you create a hash
  with `thisway hash-password`.
- Config files may hold secrets (session/cookie secrets); `chmod 600` them.

---

## Versioning & checksums

Binaries are versioned (`thisway -version` prints the release). Each release
ships a `CHECKSUMS.txt` (SHA-256) — always verify downloads. See
[`CHANGELOG.md`](CHANGELOG.md) for what changed in each version.

## Licence

Proprietary — free to download and run, no redistribution. See
[`LICENSE.txt`](LICENSE.txt). The source code is not included and remains
private.
