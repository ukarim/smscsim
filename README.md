# smscsim

Lightweight, zero-dependency and stupid SMSc simulator.

> **This is a fork of [ukarim/smscsim](https://github.com/ukarim/smscsim)**,
> maintained by [@legaress](https://github.com/legaress). Upstream is still
> active (not abandoned) -- this fork exists for a few concrete additions
> listed below, some of which may get upstreamed as PRs over time. All
> credit for the original design and implementation goes to
> [ukarim](https://github.com/ukarim); see [LICENSE](./LICENSE) for the
> full (MIT) attribution.

### What's different in this fork

- **`Listen`/`Serve`**, split out of `Start`, so a caller (a test, say) can
  bind an ephemeral port and read back which one it got before accepting
  connections -- `Start` itself is unchanged, now implemented in terms of
  the two new methods.
- **`FAILED_SUBMITS` is now deterministic.** Upstream rejects a `submit_sm`
  whose incoming `sequence_number` is even -- but a real SMPP client
  library doesn't necessarily draw one sequence number per `submit_sm`
  call (some allocate a PDU object to unmarshal each incoming response
  into, from the *same* global counter as outgoing PDUs), so "every even
  `sequence_number`" can end up never -- or always -- true for a given
  client, independent of how many messages it actually sent. This fork
  counts `submit_sm` PDUs internally instead and rejects every other one,
  regardless of what the client does with its own sequence numbers.
- **`DLR_DELAY_MS`** (env var) / `Smsc.DLRDelay` (Go field): configurable
  delay before a requested delivery receipt is sent, default 2000ms
  (same as upstream's hardcoded value) if unset.
- **Multi-arch Docker images** (`linux/amd64` + `linux/arm64`), built with
  Go's native cross-compilation (no QEMU emulation needed for the Go
  build itself) and published automatically via GitHub Actions on every
  tag.

### Usage

1) Use the published multi-arch image

```
docker run -p 2775:2775 -p 12775:12775 legaress/smscsim
```

2) Build from sources (need golang compiler)

```
go build
./smscsim
```

then, just configure your smpp client to connect to `localhost:2775`

### Features

#### Delivery reports (DLR)

If it was requested by _submit_sm_ packet, delivery receipt will be returned
after 2 sec with a message state always set to _DELIVERED_.

#### MO messages

Mobile originated messages (from `smsc` to `smpp client`) can be sent using
special web page available at `http://localhost:12775` . MO message will be
delivered to the selected smpp session using a _deliver_sm_ PDU.

### Warning

* simulator implements only a small subset of the SMPP3.4 specification and supports only the following PDUs:
  - `bind_transmitter`, `bind_receiver`, `bind_transceiver`
  - `unbind`
  - `submit_sm`
  - `enquire_link`
  - `deliver_sm_resp`
* simulator does not perform PDU validation

### Env variables

* SMSC_PORT - override default smpp port
* WEB_PORT - override default web port
* FAILED_SUBMITS - if this is set to true, submit_sm requests will fail
  - every other submit_sm (counted internally by this simulator, not by
    the incoming PDU's own sequence_number -- see "What's different in
    this fork" above) gets submit_sm_resp with command_status set to
    0x00000008 (System Error)
  - the other half, if they requested a delivery receipt, gets a DLR with
    UNDELIVERABLE message state instead of DELIVERED
* DLR_DELAY_MS - override the default 2000ms delay before a requested
  delivery receipt is sent (fork addition)
