# Production n8n v2 Queue-Mode Cluster & Fault-Tolerant SMB AI Automations

Production-deployed **n8n v2.49+** multi-worker cluster and real-world **B2B / SMB AI Outreach & Operations Workflows** built and operated by **Juan Ignacio Morales Pestana** *(labeled: Internal Production System — Sintro B2B Outreach Stack, sanitized for public sharing)*.

> **Companion SMB Repository (Automation #3 — GoHighLevel API v2 + Dual Voice AI + HITL Receptionist):**  
> Pair this repository with **[`jmoralespestana/ghl-voice-ai-crm-concierge`](https://github.com/jmoralespestana/ghl-voice-ai-crm-concierge)** — a complete SMB AI Receptionist & Sales Concierge integrating **GoHighLevel (`GHL`) API v2** (`OAuth2` + Contacts/Opportunities/Notes dual-write), **Retell AI** (`HMAC-SHA256` PSTN/Web voice webhooks), **Gemini Live** WebSocket voice tool-calling, exact `BIGINT` integer-cent math, and automatic **GHL Inbox human-takeover bot silencing** across Dental, Veterinary, Accounting, and Real Estate verticals.

---

## System Architecture (Self-Hosted Queue Mode + External Task Runners)

```mermaid
flowchart TD
    subgraph Ingress["Public Edge (Caddy v2 Go Multi-Core · HTTP/2+3 · Zero-Buffering SSE)"]
        WH1["POST /webhook/smb-audit-outreach"]
        WH2["POST /webhook/omnichannel-reply-calcom"]
        WH3["POST /webhook/omnichannel-supply-chain-quote"]
    end

    subgraph Cluster["n8n v2.49.5 Distributed Cluster (8 Containers · ~925 MiB RAM)"]
        MAIN["n8n Main Ingress\n(Webhooks · UI · MCP Server)"]
        REDIS[("Redis 7 Alpine\nappendonly + noeviction")]
        W1["n8n-worker-1 (--concurrency=10)\n+ External Go/Python/JS Runner"]
        W2["n8n-worker-2 (--concurrency=10)\n+ External Go/Python/JS Runner"]
        PG[("PostgreSQL 16\n+ Daily SHA-256 pg_dump")]
    end

    subgraph Workflows["Data Tables & Fault-Tolerant Orchestration"]
        VAL["<5ms Set IIFE Schema Validator\n(HTTP 400 validation_error)"]
        DEDUP[("Data Table:\noutreachIdempotencyLedger")]
        SEQ[("Data Table:\noutreachSequenceState")]
        DLQ[("Data Table:\nworkflowDeadLetterQueue")]
        GEM1["Gemini 3 Flash Structured Triage\n(outputParserStructured + autoFix)"]
        CLF["Gemini 3 Flash Text Classifier\n(interested · question · objection · unsubscribe)"]
        HITL["1-Tap Telegram HITL Gate\n(sendAndWait inline buttons)"]
        ERR["Workflow #0: Global Error Trigger\n(DLQ Capture + Ops Alert)"]
    end

    subgraph Mesh["Internal Docker Microservice Mesh"]
        PULSE["Sintro Pulse API (:8010)\nPOST /api/v1/inspect-url\n(20-Check Technical Web Audit)"]
        FLOW["Sintro Flow CRM (:8080)\nPOST /api/v1/leads/ingest\n(Dual-Write Lead & Pipeline Ledger)"]
    end

    WH1 & WH2 --> MAIN --> REDIS --> W1 & W2
    W1 & W2 --> PG
    W1 --> VAL --> DEDUP --> PULSE --> GEM1 --> HITL --> FLOW
    W2 --> VAL --> CLF --> SEQ --> FLOW
    PULSE & GEM1 & CLF -. "Uncaught / Async Crash" .-> ERR --> DLQ
```

### Why Queue Mode + External Task Runners + Caddy?
- **Zero Event-Loop Starvation**: Default single-container n8n runs webhook ingestion, UI, LLM orchestration, and sandboxed JavaScript/Python execution on a single Node.js thread. Under concurrent webhook bursts, heavy payload transforms block incoming HTTP responses.
- **8-Container Production Isolation (`infra/docker-compose.queue-external-runners.yml`)**:
  - `n8n` handles HTTP/webhook ingress only and enqueues jobs into `Redis 7` (`--maxmemory-policy noeviction` so BullMQ job keys are never evicted under memory pressure).
  - `n8n-worker-1` and `n8n-worker-2` (`--concurrency=10`) pull jobs concurrently, each paired with a dedicated **`n8nio/runners` sidecar** (Go task broker + isolated **Native Python 3.13** and **Node.js** execution sandboxes).
  - **Caddy v2** (`infra/Caddyfile.example`, compiled in Go across all CPU cores) terminates TLS and sets `flush_interval -1` for zero-buffering Server-Sent Events (`SSE`) and WebSockets.
  - **Automated Disaster Recovery (`infra/run_daily_backups.example.sh`)**: Nightly `systemd` timer runs online `pg_dump -Fc`, archives `N8N_ENCRYPTION_KEY` (so encrypted credentials remain decryptable on restore), verifies `.sha256` manifests, and prunes archives older than 14 days.

![Cluster Queue Mode & DLQ Architecture](docs/screenshots/03-cluster-queue-mode-dlq-architecture.png)

---

## Project-by-Project Breakdown

### Automation #1 — Autonomous SMB Website Technical Audit, Gemini Structured Triage & 1-Tap HITL Outreach Gate
- **Label**: *Internal Production System (Sintro B2B Outreach Engine)*
- **Workflow Export**: [`workflows/01-audit-smb-website-ai-triage-hitl.json`](workflows/01-audit-smb-website-ai-triage-hitl.json)
- **What I Personally Built**:
  - Designed and deployed the end-to-end webhook API (`POST /webhook/smb-audit-outreach`), the upstream `Sintro Pulse` 20-check zero-scripts website auditor (`FastAPI` over internal Docker DNS), the n8n Data Table idempotency layer, the schema-enforced LLM triage chain, the non-blocking `HTTP 202` asynchronous webhook response, and the 1-tap Telegram inline approval gate feeding the `Sintro Flow` CRM ingestion API.
- **Tools & APIs Connected**:
  - **n8n v2.49.5** (`Webhook`, `Respond to Webhook`, `Data Tables`, `Basic LLM Chain`, `Structured Output Parser`)
  - **Sintro Pulse REST API** (`POST http://sintro-pulse-api:8010/api/v1/inspect-url` — evaluates TLS, TTFB, schema.org JSON-LD, mobile viewport, booking widget presence, security headers, and AI discoverability)
  - **Google Gemini API** (`models/gemini-3-flash-preview` via `googlePalmApi` credential — zero hardcoded keys)
  - **Telegram Bot API** (`sendAndWait` with native 1-tap `chatApproval` buttons `✅ Approve & Sync CRM` / `❌ Hold Outreach`)
  - **Cal.com** (dynamic pre-filled diagnostic booking URLs) & **Sintro Flow CRM API** (`POST http://sintro-flow-api:8080/api/v1/leads/ingest`)
- **How It Handles Errors, Retries & Idempotency**:
  1. **Upstream `<5ms` Schema Validator (Set IIFE)**: Validates `businessName`, `websiteUrl`, and `email` before touching external APIs; malformed requests immediately receive `HTTP 400 validation_error` echoing the JSON Schema so callers can self-correct.
  2. **Deterministic Idempotency Guard (`HTTP 409 conflict`)**: Queries `outreachIdempotencyLedger` by `domain::email`. Duplicate webhook retries short-circuit with `HTTP 409` and the cached `pulseScore`—preventing duplicate LLM spend and double-outreach.
  3. **Per-Node Retries + Dedicated Error Branches (`onError: continueErrorOutput`)**: `Audit Website via Sintro Pulse` (`maxTries: 3, waitBetweenTries: 5000ms`), `Triage SMB & Draft Pitch with Gemini` (`maxTries: 2, waitBetweenTries: 4000ms`), and Data Table writes absorb transient blips; persistent upstream failures route to an expression-driven `Return 5xx Upstream Failure` responder (`429` on rate limits, `504` on timeouts, `502` on upstream faults).
  4. **Self-Healing Structured Output (`autoFix: true`)**: Pairs `outputParserStructured` (`manual` JSON Schema enforcing `scopeCategory` enum + `urgencyScore` bounds) with a dedicated `temperature: 0` fixer model that automatically repairs malformed LLM JSON before failing.
  5. **Decoupled `HTTP 202` + Global DLQ (`errorWorkflow`)**: Responds `HTTP 202 Accepted` *before* entering `Telegram sendAndWait` so webhook callers never time out while waiting hours for human review; any post-response failure triggers **Workflow #0** (`workflows/00-capture-failed-execution-dlq.json`) to persist the crash payload into `workflowDeadLetterQueue` and page Ops.

![Workflow #1 Live Execution & Guardrails](docs/screenshots/01-workflow-smb-audit-hitl-execution.png)

---

### Automation #2 — Omnichannel Inbound Reply Intent Classifier, Cal.com Booking Sync & Sequence Auto-Halt
- **Label**: *Internal Production System (Sintro B2B Outreach Engine)*
- **Workflow Export**: [`workflows/02-classify-reply-calcom-halt-sequence.json`](workflows/02-classify-reply-calcom-halt-sequence.json)
- **What I Personally Built**:
  - Built the unified inbound event router (`POST /webhook/omnichannel-reply-calcom`) handling prospect email replies, interactive demo CTA clicks, and Cal.com booking events—guaranteeing that **no prospect ever receives an awkward automated follow-up email after replying or booking a call**.
- **Tools & APIs Connected**:
  - **n8n v2.49.5** (`Webhook`, `Switch` with named fallback, `@n8n/n8n-nodes-langchain.textClassifier`, `Data Tables`, `Respond to Webhook`)
  - **Google Gemini API** (`models/gemini-3-flash-preview`, `temperature: 0`, `enableAutoFixing: true`)
  - **Cal.com Booking Events**, **Sintro Flow CRM API**, and **Telegram Bot API** (instant Hot-Lead closer alerts)
- **How It Handles Errors, Retries & Idempotency**:
  1. **Deterministic Fast-Path vs. AI Classification**: `CALCOM_BOOKING` events bypass the LLM completely (`0` token cost, zero hallucination risk) and deterministically lock `outreachSequenceState` to `CANCELLED_BY_BOOKING` (`followupsCancelled: true`).
  2. **4-Way Self-Healing `Text Classifier` + Named Fallback**: Classifies `EMAIL_REPLY` / `DEMO_CTA_CLICK` into `interested`, `question`, `objection`, or `unsubscribe` (hard-locking `SUPPRESSED_DO_NOT_CONTACT`), with `fallback: 'other'` routed safely to human review (`PAUSED_FOR_HUMAN_ANSWER`) so unmatched phrasing is never silently dropped.
  3. **Multi-Output Error Port Isolation**: Wires `Classify Prospect Reply Intent` error port (`output[5]`) to a dedicated `Return 502/429 AI Classifier Error` node, while downstream Data Table (`maxTries: 3`) and CRM (`maxTries: 3, 5000ms`) nodes route failures to `Return 5xx Downstream Error` + Global DLQ **Workflow #0**.

![Workflow #2 Live Execution & Sequence Halt](docs/screenshots/02-workflow-reply-classifier-calcom-execution.png)

---

### Automation #3 — Omnichannel Order & Voice Transcript Quoting, Supply-Chain Inventory Check & Supplier PO HITL Gate
- **Label**: *Production Supply-Chain & Omnichannel Operations Workflow*
- **Workflow Export**: [`workflows/03-quote-omnichannel-supply-chain-hitl.json`](workflows/03-quote-omnichannel-supply-chain-hitl.json)
- **What I Personally Built**:
  - Built the 24-node omnichannel quoting & supply-chain pipeline (`POST /webhook/omnichannel-supply-chain-quote`) processing inbound `VOICE_CALL` transcripts, `SMS`, `WHATSAPP`, and `EMAIL` purchase requests across live warehouse inventory (`supplyChainInventory`), staging supplier replenishment POs (`supplyChainPurchaseOrders`), and gating outbound customer quotes + CRM ingestion behind 1-tap estimator approval.
- **Tools & APIs Connected**:
  - **n8n v2.49.5** (`Webhook`, `Basic LLM Chain`, `Structured Output Parser`, `Data Tables`, `Telegram sendAndWait`, `Respond to Webhook`)
  - **Google Gemini API** (`models/gemini-3-flash-preview` with `autoFix: true` + deterministic circuit-breaker fallback)
  - **Warehouse Inventory & Purchase Order Ledgers** (`supplyChainInventory` + `supplyChainPurchaseOrders`), **Sintro Flow CRM API**, and **Telegram Bot API**
- **How It Handles Errors, Retries & Guardrails**:
  1. **Zero-LLM Financial & Inventory Math**: AI is strictly confined to extracting `{sku, requestedQty, destinationCity}`; unit pricing, regional freight, `8.25%` tax, warehouse shortfall (`qty - onHand`), and supplier reorder thresholds (`Pacific Timber Mill` replenishment) execute in deterministic `BIGINT` integer cents.
  2. **Self-Healing Circuit-Breaker Fallback**: Wires `Extract SKU & Delivery Intent` error port (`output[1]`) to `Deterministic Circuit-Breaker Parser` so even during upstream LLM `429`/`402`/`503` outages, standard catalog SKUs self-heal in `<5ms` with zero downtime.
  3. **Non-Blocking `HTTP 202` + Estimator 1-Tap Sign-Off**: Stages the quote and supplier PO (`AWAITING_ESTIMATOR_SIGNOFF`), immediately returns `HTTP 202 Accepted` with the itemized JSON breakdown, and pauses for 1-tap human sign-off (`✅ Send Quote & Issue PO` vs. `❌ Hold for Estimator Edit`) before syncing to CRM and issuing the supplier PO.

![Workflow #3 Supply Chain & Omnichannel Quoting](docs/screenshots/04-workflow-omnichannel-supply-chain-execution.png)

---

### Automation #4 — GoHighLevel API v2, Dual Voice AI & HITL Receptionist Concierge (Companion Repo)
- **Label**: *Open-Source Reference Architecture for SMB Receptionists (Dental, Veterinary, Accounting & Real Estate)*
- **Full Source & Test Suite**: **[`https://github.com/jmoralespestana/ghl-voice-ai-crm-concierge`](https://github.com/jmoralespestana/ghl-voice-ai-crm-concierge)**
- **What I Personally Built**:
  - Full-stack `FastAPI` + Dual-Write CRM & Voice AI orchestration backend, automated `pytest` E2E verification suite (`httpx.MockTransport` + WebSocket harness), and real-time Staff HITL Kanban Cockpit (`<50ms` SSE).
- **Tools & APIs Connected**:
  - **GoHighLevel (`GHL`) Cloud API v2** (`OAuth 2.0` + Private Integration Tokens; upserts Contacts, Pipeline Opportunities, Notes, and State Tags), **Retell AI** (`HMAC-SHA256` verified PSTN/Web Call webhooks), **Gemini Live** real-time voice WebSocket with grounded function calling, and n8n-compatible REST/webhook endpoints.
- **How It Handles Errors, Retries & Guardrails**:
  - **Zero-Data-Loss SQLite WAL Dual-Write Ledger**: Persists every inbound message, voice transcript, and financial quote locally in `WAL` mode *before* calling GoHighLevel API v2, recording sync outcomes in `crm_sync_events` so GHL `429`/`5xx` outages never drop a lead.
  - **Bidirectional Human-Takeover Auto-Lock**: Listening to GHL's `OutboundMessage` webhook automatically transitions contacts to `HUMAN_TAKEN_OVER` and **100% silences AI responses** the instant a front-desk receptionist replies manually from the GHL mobile/web app.
  - **Deterministic Financial & Policy Guardrails**: Enforces `BIGINT` integer-cent amortization (zero floating-point drift), blocks reserved inventory, and escalates below-policy price negotiations to `PENDING_HITL` instead of hallucinating unauthorized discounts.

---

## Repository Contents

```text
├── workflows/
│   ├── 00-capture-failed-execution-dlq.json            # Global Error Trigger -> DLQ Data Table + Telegram Ops Alert
│   ├── 01-audit-smb-website-ai-triage-hitl.json        # Webhook -> Dedup -> Sintro Pulse -> Gemini AutoFix -> 1-Tap HITL -> CRM
│   ├── 02-classify-reply-calcom-halt-sequence.json     # Webhook -> Cal.com / Gemini Text Classifier -> Halt Sequence -> CRM + Alert
│   ├── 03-quote-omnichannel-supply-chain-hitl.json     # Voice/SMS/Email -> SKU + Circuit-Breaker -> Stock Check -> BIGINT Quote + Supplier PO HITL
│   └── 04-sync-delivery-reservation-supply-card-pay.json # Live ERP Event Bus (#DLV Soft-Reserve -> #SUP Supply Hold -> Card Pay -> Dispatch)
├── infra/
│   ├── docker-compose.queue-external-runners.yml     # n8n Main + Redis (noeviction) + 2 Workers + 3 Go/Py/JS Task Runners + PG16
│   ├── Caddyfile.example                             # Go HTTP/2+3 reverse proxy with flush_interval -1 for MCP & AI SSE
│   ├── run_daily_backups.example.sh                  # Unattended online pg_dump + N8N_ENCRYPTION_KEY archive + SHA-256 check
│   └── .env.example                                  # Zero-secret environment template
├── examples/
│   └── sample-webhook-requests.sh                    # Live curl suite exercising 400, 202, 409 conflict, AI reply & Cal.com halt
└── docs/
    └── screenshots/                                  # Live production execution & canvas evidence
```

---

## Author

**Juan Ignacio Morales Pestana** — Senior AI Automation & Backend Systems Engineer  
- **Website**: [juanignaciomorales.com](https://juanignaciomorales.com)  
- **LinkedIn**: [linkedin.com/in/jimoralespestana](https://www.linkedin.com/in/jimoralespestana/)  
- **GitHub**: [github.com/jmoralespestana](https://github.com/jmoralespestana)  
- **Schedule 15-Min Intro**: [cal.com/jimoralespestana/audit-intro-15](https://cal.com/jimoralespestana/audit-intro-15)
