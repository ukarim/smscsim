# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A lightweight, zero-dependency SMPP 3.4 SMSC (SMS center) simulator, written
in a single `main` package with no third-party Go dependencies. It is a fork
of [ukarim/smscsim](https://github.com/ukarim/smscsim) (upstream is active,
not abandoned) maintained by [@legaress](https://github.com/legaress); see
README.md for the list of fork-specific changes (deterministic
`FAILED_SUBMITS`, `Listen`/`Serve` split, `DLR_DELAY_MS`, multi-arch Docker
builds).

## Commands

- Build: `go build`
- Run: `./smscsim` (or `go run .`) — binds SMPP on `:2775` and the web UI on
  `:12775` by default
- Run all tests: `go test ./...`
- Run a single test: `go test -run TestName ./...` (e.g.
  `go test -run TestFailedSubmitsRejectsEveryOtherSubmit`)
- Verbose test output: `go test -v ./...`
- Docker build (multi-arch, native cross-compilation via
  `GOOS`/`GOARCH`, no QEMU needed for the Go build itself):
  `docker buildx build --platform linux/amd64,linux/arm64 .`

Env vars recognized by the binary: `SMSC_PORT`, `WEB_PORT`, `FAILED_SUBMITS`,
`DLR_DELAY_MS` (see README.md for exact semantics).

## Architecture

Three files make up the whole program:

- `main.go` — process entrypoint. Reads env vars, constructs a `Smsc` and a
  `WebServer`, and runs both concurrently via a shared `sync.WaitGroup`.
- `smsc.go` — the SMPP server and protocol implementation. Everything
  lives on the `Smsc` struct and the unexported `handleSmppConnection`
  function:
  - `Smsc.Listen`/`Serve`/`Start`: `Start` is the original all-in-one
    entrypoint (bind + accept loop); `Listen` and `Serve` are split out of
    it so a caller (e.g. a test) can bind an ephemeral port (`"127.0.0.1:0"`)
    and read back the actual bound address from the `net.Listener` before
    accepting connections.
  - `Smsc.Sessions` (`sync.Map` keyed by a random per-connection session id)
    tracks bound SMPP sessions (`Session{SystemId, Conn, ReceiveMo}`), one
    goroutine per connection via `handleSmppConnection`.
  - `handleSmppConnection` is a hand-rolled PDU parser/dispatcher: it reads
    the 16-byte SMPP header, switches on `command_id`, and manually walks
    null-terminated/fixed-offset fields for `submit_sm` (no generic PDU
    marshaling layer — see the `idxCounter` walk in the `SUBMIT_SM` case).
    Only `bind_transmitter/receiver/transceiver`, `unbind`, `submit_sm`,
    `enquire_link`, and `deliver_sm_resp` are handled; anything else gets a
    `GENERIC_NACK`.
  - `FailedSubmits` rejection is driven by `Smsc.submitCount`, an internal
    atomic counter of `submit_sm` PDUs seen — deliberately *not* the
    incoming PDU's own `sequence_number`, because real SMPP client
    libraries don't necessarily allocate one sequence number per
    `submit_sm` call. See the doc comment above `rejectThis` for the full
    rationale before changing this logic.
  - Delivery receipts (DLRs) are sent after `Smsc.DLRDelay` (default 2s) in
    a detached goroutine per `submit_sm` that requested one.
  - MO (mobile-originated) messages, sent via `Smsc.SendMoMessage`, are
    split into multipart `deliver_sm` PDUs using UCS2 coding whenever the
    message exceeds 140 bytes (`toUdhParts`/`toUcs2Coding`), with UDH
    headers for concatenation.
- `web.go` — a minimal HTTP UI (stdlib `net/http` + `text/template`, inline
  HTML/CSS template as a Go string constant) for triggering MO messages
  against a bound session. `GET /` renders the form; `POST /` calls
  `Smsc.SendMoMessage` and redirects back with a query-string-encoded
  result/error message.

There is no abstraction between "PDU bytes" and "protocol logic" — PDU
construction (`headerPDU`, `stringBodyPDU`, `deliverSmPDU`,
`deliveryReceiptPDU`) and parsing are both done by hand with
`encoding/binary` and byte-slice offsets directly inside `smsc.go`. Keep
that in mind when adding new PDU types or fields: there's no schema to
update, just the manual byte layout.

## Testing notes

`smsc_test.go` exercises both PDU byte-layout helpers directly (e.g.
`TestPduHeaderBytes`, `TestDeliverSmPduBytes`) and the full server via a
real TCP connection against an ephemeral port obtained through
`Smsc.Listen`/`Serve` (e.g. `TestFailedSubmitsRejectsEveryOtherSubmit`,
`TestListenServeEphemeralPort`). When adding tests that need a live
session, bind with `smsc.Listen("127.0.0.1:0")`, read the port back from
the listener's `Addr()`, then call `smsc.Serve(ln)` in a goroutine — don't
hardcode `:2775`.
