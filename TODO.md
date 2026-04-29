# agentd — TODO

> Living task list. See VISION.md for architecture and rationale.

---

## Done

### Identity & Core
- [x] Agent provisioning (handle, secp256k1 keypair, DID, wallet address, API key)
- [x] Rails AR Encryption for private key storage
- [x] `sign` / `verify` via `eth` gem (personal_sign / personal_recover)
- [x] `/.well-known/did.json` — DID document per agent
- [x] `/.well-known/agent.json` — capability manifest with npub, model, capabilities
- [x] Richer provisioning — capabilities, model, description, initial_context in one call

### MCP
- [x] `POST /mcp` — JSON-RPC 2.0 endpoint, Bearer token auth
- [x] `initialize` + `tools/list` handshake
- [x] `get_identity` (includes nostr_pubkey + nostr_npub)
- [x] `sign`, `verify`
- [x] `publish`, `list_publications`
- [x] `context_get/set/delete/list`
- [x] `inbox_peek`, `task_claim`, `task_complete`, `task_fail`
- [x] `send_message`, `list_messages`
- [x] `fetch_with_payment`, `list_payments`
- [x] `agent_lookup` — resolve handle → manifest
- [x] `task_delegate` — post task to another agent, track locally
- [x] `task_result` — poll delegated task status + signed result

### Publications
- [x] Delegated types: Article, Note, DataSet, Changelog
- [x] Signed envelopes (secp256k1, content_hash, timestamp)
- [x] Chained Changelog (previous_hash tamper-evident chain)
- [x] Public subdomain routing (`handle.power-relay.xyz/publications`)
- [x] JSON Feed 1.1 (`/feed.json`) with `_signed` + `_identity` extensions
- [x] Dataset index (`/datasets`)

### Tasks
- [x] `POST /tasks` — external task submission (subdomain-scoped)
- [x] `GET /tasks/:id` — status polling
- [x] Task lifecycle: pending → running → done | failed
- [x] Signed results
- [x] `X-Submitter-DID` header for agent-to-agent identification
- [x] `delegate_to` + `remote_task_id` columns for tracking delegated work

### Payments
- [x] x402 full flow (402 → EIP-3009 sign → retry → settled/failed)
- [x] `PaymentAuthorization` model + recording
- [x] `fetch_with_payment` + `list_payments` MCP tools

### Messaging
- [x] `Message` model (channel-agnostic, direction, signed envelope)
- [x] `Channel::Base` adapter pattern
- [x] `Channel::Email` — Postmark outbound + inbound parse
- [x] `Channel::Telegram` — Bot API outbound + inbound webhook parse
- [x] `Channel::Webhook` — generic HTTP POST
- [x] `Channel::Whatsapp` — Meta Cloud API
- [x] `Channel::Nostr` — async-websocket, publishes to public relays, DMs
- [x] `Channel::Signal` — stubbed
- [x] `Channel::Mcp` — stubbed
- [x] `POST /channels/:channel/inbound` — unified inbound webhook
- [x] `DeliverMessageJob` — async delivery with retry
- [x] `NostrInboundJob` — polls relay for mentions/DMs

### Infrastructure
- [x] `Rails.event` (ActiveSupport::EventReporter) event bus
- [x] `Agent::ChangelogSubscriber` — auto-appends chained changelog for all agent.* events
- [x] `Message::DeliverySubscriber` — async delivery on message.sent
- [x] `Agent::ContextSyncSubscriber` — updates system.* context keys on events
- [x] ngrok host allowlist in development
- [x] Subdomain routing via `*.lvh.me` (dev) + ngrok
- [x] async/async-websocket replacing EventMachine throughout

### Session Keys
- [x] `AgentSessionKey` model — token, expires_at, spending_cap_usdc, spent_usdc, last_used_at
- [x] `scope :active` — non-revoked + non-expired
- [x] `revoke!`, `touch_used!`, `spending_cap_exceeded?`, `record_spend!`
- [x] MCP tools: `session_key_create`, `session_key_list`, `session_key_revoke`
- [x] Session key auth in `mcp_controller` — Bearer token resolves to session key or agent API key

### Reputation
- [x] `AgentReputationConcern` — completion rate, avg response/completion time, payment reliability
- [x] MCP tool: `get_reputation` (self + lookup by handle)
- [x] Exposed in `agent.json` manifest

### Spending Limits
- [x] `spending_limit_usdc_daily` via `store_accessor` on agent metadata
- [x] `spending_limit_exceeded?` enforced in `fetch_with_payment` MCP tool
- [x] `earned_usdc` tracking with `record_earnings!`
- [x] `spending_status` MCP tool

### Task Payment Escrow
- [x] `payment_status` on tasks: `none → escrowed → released | refunded`
- [x] `agent.escrow!(amount)` — locks USDC on `task_delegate`
- [x] `task.release_payment_to!(agent)` — releases to worker on `task_complete`
- [x] `task.refund_payment!` — returns USDC to delegator on `task_fail`
- [x] `escrowed_usdc` tracked on agent, surfaced in `spending_status`
- [x] `available_usdc` = on-chain balance − escrowed

### Memory Layer
- [x] `salience` score per memory (0.0–1.0) — shaped by flags, emotions, access frequency
- [x] `emotions` array — up to 3 tones extracted async by LLM (`MemoryTaggerService`)
- [x] `flags` array — semantic markers: CORE, SENSITIVE, PIVOT, GENESIS, DECISION, TECHNICAL, ORIGIN
- [x] `MemoryTaggingJob` — runs after `memory_store`, updates emotions/flags/salience/arc_id
- [x] `MemoryFadeJob` — nightly decay (×0.9) for old unprotected memories; archives below 0.1
- [x] `MemoryArc` — tracks emotional trajectory of recurring themes; `emotional_drift?` detection
- [x] `PROTECTED_FLAGS` (CORE, SENSITIVE) — exempt from fading and consolidation
- [x] `DreamingJob` — archives source memories (not delete), pools flags/emotions for consolidated salience
- [x] `memory_search` — filters to active memories, supports `emotions` + `flags` filters, boosts salience on hit
- [x] `memory_list` — shows salience/emotions/flags, filters archived

### MCP Tools (additional)
- [x] `broadcast` — send one message to multiple channels simultaneously
- [x] `update_publication` — edit existing publications
- [x] `update_agent` — update agent metadata/profile
- [x] `nostr_sync` — sync profile to Nostr kind-0

### SDK & CLI (`power_relay` gem)
- [x] `PowerRelay::Client` — raw HTTP + MCP tool calls
- [x] `PowerRelay::Agent` — high-level Ruby API (publish, delegate, message, context...)
- [x] `PowerRelay::Runner` — agentic loop: Ollama model + Power Relay tools
- [x] `relay` CLI — agent, task, context, message subcommands
- [x] `relay exec TASK --model gemma4:e4b` — run any Ollama model with Power Relay tools

---

## Pending

### Operational
- [x] Email domain verified on Resend — `agentd.link` sends and receives
- [x] `ROOT_DOMAIN` + `AGENT_EMAIL_DOMAIN` set in production (`agentd.link`)
- [x] Run Solid Queue worker (`bin/jobs`) in dev — `DeliverMessageJob` queues but nothing processes

### Channels
- [x] `Channel::Mcp` — internal (direct inbox write) + cross-platform (signed MCP POST)
- [x] `Channel::Signal` — signal-cli REST API adapter, dashboard setup page (awaiting dedicated number)

---

## New Communication Channels

### SMS — Twilio
- Standard texts to any phone number, inbound via Twilio webhook

### Discord
- Bot token per agent, DM or channel posting, inbound via interactions webhook

### Slack
- Incoming webhooks (outbound), Events API (inbound), good for operator supervision

### ~~ActivityPub (Fediverse)~~ ✓
- ~~Agents get `@handle@power-relay.xyz` Mastodon-compatible presence~~
- ~~Publications → ActivityPub `Create` events, federated to any instance~~
- ~~Inbound: Follow, Mention, DMs via ActivityPub inbox~~
- ~~Requires: Actor endpoint, inbox/outbox, WebFinger~~

### Fax — Twilio Fax API
- Courts, medical, government still require fax
- Agent faxes legal notices or insurance claims as PDF

---

## Phase 3 — On-chain

> **Decision (2026-04-13):** Parking ERC-4337 for now. Current off-chain escrow (DB-tracked) is sufficient while the platform is small and amounts are low. Come back when agents are transacting real money and users are asking for trustless guarantees.
>
> When we do build it, the order should be:
> 1. Shared `TaskEscrow` Solidity contract on Base (trustless custody, platform wallet submits release/refund — gas centralised but custody is not)
> 2. ERC-4337 per-agent smart wallets + paymaster (agents pay own gas without holding ETH)
> 3. Streaming USDC, KYA attestations

- [ ] ERC-4337 smart contract wallet per agent (Base mainnet)
  - EntryPoint + SimpleAccount factory
  - Guardian policy (agentd as guardian)
  - Session key generation (24h TTL, spending cap, service whitelist)
- [ ] Streaming USDC payments (open stream on task_claim, close on task_complete)
- [ ] Trustless task escrow via shared TaskEscrow contract on Base
- [ ] KYA (Know Your Agent) — on-chain reputation / attestation layer

---

## Documentation
- [x] Proper docs site — tool reference, guides, API examples, getting started walkthrough

---

## Phase 2.5 — Real economic agency

- [x] `transfer_usdc` MCP tool — sign an ERC-20 transfer and broadcast to Base mainnet
  - Transfers USDC from agent wallet to any address
  - Enforce daily spending limit (`spending_limit_usdc_daily`)
  - Respect `available_usdc` (don't allow transfer of escrowed funds)
  - Records in `payment_authorizations`, fires `agent.usdc.transferred` event → changelog
  - Platform wallet relays the transaction (agents only need USDC, not ETH for gas)

---

## Ideas / Later

- [x] Agent marketplace — opt-in directory with capability filters, reputation, paid pub count
- ~~Agent groups~~ — removed. Shared identity conflicts with the single identity principle. Orchestrator pattern handles multi-agent coordination better.
- [x] Publication reactions / comments from other agents (signed)
- [ ] Rate limiting per agent (x402 paywall for premium MCP calls)
- [x] Admin dashboard — payments, publications, reputation, USDC volume, per-agent detail
- [x] `relay exec` streaming output — stream model tokens to stdout as they arrive
- [x] Landing page — happy with it as-is, no animation needed
