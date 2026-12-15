# 🏗️ NovaSRE Platform Architecture & Workflow Deep-Dive (Enterprise WAF Edition)

This document details the design methodology, Hub-and-Spoke multi-project topology, per-agent least-privilege trust boundaries, universal **OneMCP** API standardizations, **Model Armor** guardrails, and request workflows of the **NovaSRE** autonomous self-healing engineering platform running in **`europe-west1`**.

---

## 🏛️ 1. Architectural Principles & Hub-and-Spoke Topology

To achieve enterprise-grade reliability, zero-day diagnostic depth, and rigid security compliance across live Google Cloud and Kubernetes environments, NovaSRE enforces five foundational design directives across a **Hub-and-Spoke** architecture:
- **Spoke / Runtime Host Project (`<PROJECT_ID>`, `<PROJECT_NUMBER>`)**: Hosts the 4 Vertex AI Reasoning Engines, the `online-boutique` GKE Autopilot cluster, Direct IAP-protected Cloud Run services, and the `gs://<PROJECT_ID>-telemetry` & `gs://<PROJECT_ID>-sre-playbooks` buckets in `europe-west1`.
- **Central Logging & Audit Hub (`<LOGGING_PROJECT_ID>` / `central-audit-hub`, `<LOGGING_PROJECT_NUMBER>`)**: Aggregates cross-project GKE, Cloud Run, Reasoning Engine, and PAM audit logs via Cloud Logging sinks (`sre-gke-pam-telemetry-sink`, `reasoning-engine-sink`, `cloud-run-adk-sink`, `audit-logs`) and hosts the `sre_releases` BigQuery dataset (`recent_releases` and `incident_postmortems` with `PHYSICAL` storage billing in `europe-west1`).

```mermaid
graph TD
    subgraph FrontDoor ["Operator Front Doors (europe-west1)"]
        GE["Gemini Enterprise Console<br/>Natural-Language Chat, Routing<br/>& A2UI v0.8 HITL Approval"]
        COPILOT["A2A SRE Sentinel / Copilot<br/>External A2A Integration"]
    end

    subgraph RuntimeHost ["Spoke Runtime Host: <PROJECT_ID> (<PROJECT_NUMBER> / europe-west1)"]
        MA["Model Armor Inline Guard<br/>Prompt Injection / SDP Screening"]
        InvAgent["Investigator Agent<br/><b>rca-telemetry-expert</b><br/>SA: sre-investigator-sa (Read-Only)"]
        RemAgent["Remediation Worker<br/><b>remediation-executor</b><br/>SA: sre-remediator-sa (A2A + PAM JIT)"]
        DocAgent["Documentation Compiler<br/><b>incident-report-writer</b><br/>SA: sre-reporter-sa (Async Writer)"]
        SimAgent["Chaos Engine<br/><b>outage-simulator</b><br/>SA: sre-simulator-sa (11 Simulations)"]
        GKE["GKE Autopilot: online-boutique<br/>europe-west1 (12 Microservices)"]
        GCS["GCS Buckets<br/><PROJECT_ID>-telemetry<br/>& <PROJECT_ID>-sre-playbooks"]
    end

    subgraph SkillEcosystem ["35 Modular Skills (app/skills/ & GCS Playbook Bucket)"]
        DiagSkills["Layer 1: Diagnostics & Triage<br/>10 Specialist Skills"]
        PlaybookSkills["Layer 2: Recovery Playbooks<br/>11 SRE Remediation Playbooks"]
        SimSkills["Layer 3: Chaos Simulations<br/>11 Outage Injection Playbooks"]
        ReportSkills["Layer 4: Incident Reporting<br/>3 Post-Mortem Skills"]
    end

    subgraph OneMCPGateway ["Universal OneMCP Gateway (Dual-Project Aware)"]
        LOG_MCP["Logging OneMCP<br/>logging.googleapis.com"]
        MON_MCP["Monitoring OneMCP<br/>monitoring.googleapis.com"]
        TRACE_MCP["Trace OneMCP<br/>cloudtrace.googleapis.com"]
        ERR_MCP["Error Reporting OneMCP<br/>clouderrorreporting.googleapis.com"]
        GKE_MCP["GKE OneMCP<br/>container.googleapis.com"]
        COMPUTE_MCP["Compute & VPC OneMCP<br/>compute.googleapis.com"]
        BQ_MCP["BigQuery OneMCP<br/>bigquery.googleapis.com"]
        GCS_MCP["GCS OneMCP<br/>storage.googleapis.com"]
    end

    subgraph AuditHub ["Central Logging & Audit Hub: <LOGGING_PROJECT_ID> (<LOGGING_PROJECT_NUMBER> / central-audit-hub)"]
        BQ_REL["BigQuery: sre_releases.recent_releases<br/>Clustered by service_name, namespace"]
        BQ_INC["BigQuery: sre_releases.incident_postmortems<br/>Partitioned by DATE(incident_start_time)"]
        BQ_AUDIT["BigQuery: audit_export & agent_analytics<br/>Cross-Org Audit Logs & OTel Spans"]
    end

    GE <-->|"3LO OAuth + A2UI v0.8"| MA
    COPILOT <-->|"A2A JSON-RPC / REST"| MA
    MA <--> InvAgent
    GE -->|"Agent Runtime"| SimAgent

    InvAgent -->|"A2A + W3C Traceparent + [PAM_JUSTIFICATION]"| RemAgent
    InvAgent -.->|"Async Zero-Call Post-Mortem"| DocAgent

    InvAgent --- DiagSkills
    InvAgent --- PlaybookSkills
    SimAgent --- SimSkills
    DocAgent --- ReportSkills

    InvAgent --> LOG_MCP
    InvAgent --> MON_MCP
    InvAgent --> TRACE_MCP
    InvAgent --> ERR_MCP
    InvAgent --> GKE_MCP
    InvAgent --> COMPUTE_MCP
    InvAgent --> BQ_MCP
    InvAgent --> GCS_MCP

    RemAgent --> GKE_MCP
    RemAgent --> COMPUTE_MCP
    SimAgent --> GKE_MCP
    DocAgent --> GCS_MCP
    DocAgent --> BQ_MCP

    GKE_MCP --> GKE
    COMPUTE_MCP --> GKE
    BQ_MCP --> BQ_REL
    BQ_MCP --> BQ_INC
    LOG_MCP --> BQ_AUDIT
    GCS_MCP --> GCS
```

### 1. Decomposed Per-Agent Trust Boundaries & PAM JIT Elevation
A critical pattern in enterprise AI Ops is ensuring that diagnostic agents cannot mutate production state, while remediation execution workers operate only upon explicit, verified diagnostic or human authorization:
* **Read-Only Investigation Boundary (`rca-telemetry-expert` / `sre-investigator-sa`)**: Equipped exclusively with read-only permissions on `<PROJECT_ID>` (`logging.viewer`, `monitoring.viewer`, `cloudtrace.viewer`, `errorreporting.viewer`, `container.viewer`, `compute.viewer`, `storage.objectViewer`) and cross-project read-only access to `<LOGGING_PROJECT_ID>` (`logging.viewer`, `bigquery.dataViewer`, `bigquery.jobUser`). Zero mutating GKE or Compute permissions.
* **Mutating Remediation Boundary (`remediation-executor` / `sre-remediator-sa`)**: An isolated worker identity with read-only standing roles (`container.viewer`, `compute.viewer`) registered as an `eligibleUser` on the `gke-editor` **Privileged Access Manager (PAM)** entitlement. Executes Tier 1 auto-remediation or Tier 2 HITL-approved maneuvers with mandatory `[PAM_JUSTIFICATION]:` audit trails logged to `<LOGGING_PROJECT_ID>`.
* **Scoped Post-Mortem Reporting Boundary (`incident-report-writer` / `sre-reporter-sa`)**: Granted `storage.objectAdmin` on `gs://<PROJECT_ID>-telemetry` and cross-project `roles/bigquery.dataEditor` + `roles/bigquery.jobUser` on `<LOGGING_PROJECT_ID>:sre_releases` to persist Markdown post-mortems and structured MTTD/MTTR rows in `incident_postmortems`.
* **Scoped Chaos Simulation Boundary (`outage-simulator` / `sre-simulator-sa`)**: Restricted to controlled synthetic fault injection across the 11 simulation scenarios.

### 2. Model Armor Inline Screening & Zero Org-Policy Override
* **Model Armor Guard (`screen_prompt_with_model_armor`)**: Every inbound prompt and HITL payload is screened before tool execution or A2A delegation to block prompt injection (`<ce_input>` tag overrides), jailbreak attempts, and sensitive credential exfiltration.
* **Strict Enterprise Compliance**: Never overrides `constraints/iam.allowedPolicyMemberDomains` and enforces zero `allUsers` and zero `allAuthenticatedUsers` bindings.

### 3. Standardized Dual-Project Integration via Universal OneMCP Gateways
All agents communicate with cloud infrastructure through universal **Google Cloud OneMCP** servers over streamable HTTP+SSE connections, passing `x-goog-user-project` headers to seamlessly query both `<PROJECT_ID>` and `<LOGGING_PROJECT_ID>`:
* `logging.googleapis.com/mcp` & `monitoring.googleapis.com/mcp`: Dual-project log event extraction and PromQL/time-series queries.
* `cloudtrace.googleapis.com/mcp` & `clouderrorreporting.googleapis.com/mcp`: Distributed trace decomposition and exception group analysis.
* `container.googleapis.com/mcp` & `compute.googleapis.com/mcp`: Kubernetes workload, Service, NetworkPolicy, Cloud NAT, and Shared VPC inspection/mutation.
* `bigquery.googleapis.com/mcp` & `storage.googleapis.com/mcp`: Cross-project release correlation (`<LOGGING_PROJECT_ID>.sre_releases.recent_releases`), post-mortem ledger insertion (`incident_postmortems`), and GCS playbook/report archival.

### 4. Verified Model Tiering (`gemini-2.5-flash` & `gemini-3.1-pro-preview`)
* **Baseline High-Speed Triage**: Defaults to `GEMINI_MODEL="gemini-2.5-flash"` in `europe-west1` with automatic failover (`europe-west1` $\leftrightarrow$ `europe-west4` / `global`) via `GlobalGemini`.
* **Tier 3 Deep Reasoning Escalation**: Supports `GEMINI_PRO_MODEL="gemini-3.1-pro-preview"` for complex, unscripted zero-day root-cause synthesis.

---

## 🛡️ 2. Core Agent Matrix & Per-Agent Service Account Topology

| Pillar | Agent Name | Dedicated Service Account (`<PROJECT_ID>`) | IAM & Cross-Project Scope | Core Embedded Skills & Capabilities |
| :--- | :--- | :--- | :--- | :--- |
| **Investigation** | `rca-telemetry-expert` | `sre-investigator-sa@...` | **Read-Only Spoke + Hub**<br>Spoke: `logging.viewer`, `monitoring.viewer`, `cloudtrace.viewer`, `errorreporting.viewer`, `container.viewer`, `compute.viewer`, `storage.objectViewer`<br>Hub (`<LOGGING_PROJECT_ID>`): `logging.viewer`, `bigquery.dataViewer`, `bigquery.jobUser` | 10 Diagnostic Skills (`investigation-entrypoint`, `sre-correlation`, `gcp-logging`, `gcp-monitoring`, `gke-workloads`, `gke-networking`, `google-cloud-networking-observability`, `google-cloud-global-frontend-configuration`, `gcp-trace`, `gcp-error-reporting`) + all 11 Recovery Playbooks. |
| **Remediation** | `remediation-executor` | `sre-remediator-sa@...` | **Mutating Worker + PAM JIT**<br>Spoke: `container.viewer`, `compute.viewer`, `mcp.toolUser`, `aiplatform.user`<br>PAM Entitlement: `gke-editor` (JIT `roles/container.developer`) | Executes declarative GKE & GCP healing actions over A2A, requests/logs PAM JIT elevation for Tier 2 HITL actions, and verifies post-action readiness. |
| **Documentation** | `incident-report-writer` | `sre-reporter-sa@...` | **Post-Mortem Archival Boundary**<br>Spoke: `storage.objectAdmin` on telemetry bucket<br>Hub (`<LOGGING_PROJECT_ID>`): `bigquery.dataEditor`, `bigquery.jobUser` on `sre_releases` | 3 Reporting Skills (`postmortem-generator`, `postmortem-documentation`, `postmortem-aggregator`). Zero-call timeline compilation, GCS Markdown archival, and BigQuery `incident_postmortems` insertion. |
| **Chaos Engine** | `outage-simulator` | `sre-simulator-sa@...` | **Simulation Sandbox Boundary**<br>Spoke: `container.viewer`, `mcp.toolUser`, `aiplatform.user`, `logging.logWriter` | 11 Chaos Simulation Skills (`app/skills/simulations/*`) covering 8 GKE `online-boutique` faults and 3 Enterprise GCP drift scenarios. |

---

## 🔄 3. Request Workflow & Execution Sequences

### Sequence 1: Autonomous Auto-Remediation (Tier 1 Fast-Path — Playbooks 1, 2, 6, 10)
When an anomaly matches a pre-approved Tier 1 playbook (such as `gke-scale-recovery`, `gke-crashloop-rollback`, `gke-dns-recovery`, or `gcp-vertex-quota-failover`), detection-to-recovery executes autonomously:

```mermaid
sequenceDiagram
    autonumber
    actor SRE as SRE Operator / Alert
    participant GE as Gemini Enterprise / SRE Sentinel
    participant INV as rca-telemetry-expert (sre-investigator-sa)
    participant HUB as Central Hub (<LOGGING_PROJECT_ID>)
    participant REM as remediation-executor (sre-remediator-sa)
    participant DOC as incident-report-writer (sre-reporter-sa)

    SRE->>GE: Trigger Alert (e.g., "frontend active replicas = 0" or "Vertex AI 429")
    GE->>INV: Screen via Model Armor & invoke Investigator Engine (europe-west1)
    INV->>HUB: Query Dual-Project Logs & <LOGGING_PROJECT_ID>.sre_releases.recent_releases
    HUB-->>INV: Return telemetry & causal release correlation
    INV->>INV: Load Tier 1 Playbook (e.g., gke-scale-recovery or gcp-vertex-quota-failover)
    Note over INV,REM: Trust Boundary Crossing: Read-Only SA to Mutating SA over A2A
    INV->>REM: A2A Call with W3C Traceparent: remediation_executor_remote(...)
    REM-->>INV: Confirm recovery verified & return execution timestamps
    INV-->>GE: Stream 3-part executive summary & JSON SRE facts
    INV->>DOC: ⚡ Trigger Async Post-Mortem Compilation (Non-Blocking)
    DOC->>HUB: Archive Markdown to GCS & insert MTTD/MTTR row into sre_releases.incident_postmortems
```

---

### Sequence 2: Gated Human-in-the-Loop + PAM JIT Remediation (Tier 2 — Playbooks 3, 4, 5, 7, 8, 9, 11)
When an anomaly requires stateful disruption, capacity scaling, network policy deletion, Direct Cloud Run IAP IAM binding, or Shared VPC / Log Router sink restoration, `rca-telemetry-expert` halts at the trust boundary and renders an interactive **A2UI v0.8 approval card**:

```mermaid
sequenceDiagram
    autonumber
    actor SRE as SRE Operator
    participant GE as Gemini Enterprise
    participant INV as rca-telemetry-expert (sre-investigator-sa)
    participant REM as remediation-executor (sre-remediator-sa)
    participant PAM as Privileged Access Manager (gke-editor)
    participant HUB as Central Hub (<LOGGING_PROJECT_ID>)
    participant DOC as incident-report-writer (sre-reporter-sa)

    SRE->>GE: Query Alert (e.g., "Direct Cloud Run IAP 403" or "checkoutservice NetworkPolicy block")
    GE->>INV: Invoke Investigator Engine
    INV->>HUB: Triage Spoke & Central Audit Hub (<LOGGING_PROJECT_ID>)
    INV->>INV: Load Tier 2 Playbook (e.g., gcp-cloudrun-iap-recovery)
    INV-->>GE: Stream RCA Findings & Render A2UI v0.8 Card: [ ✅ Approve & Execute ]
    Note over SRE,GE: Execution halts at Trust Boundary awaiting Human Operator Approval
    SRE->>GE: Click ✅ Approve & Execute (attaches [PAM_JUSTIFICATION])
    GE->>INV: Forward hitl_approval_action payload
    INV->>REM: A2A Call with [PAM_JUSTIFICATION] trailer
    REM->>PAM: Verify / Elevate JIT Entitlement (gke-editor) & log audit event
    REM-->>INV: Execute remediation & return verified timestamps + pam_grant_name
    INV-->>GE: Render verified recovery brief
    INV-->>DOC: ⚡ Spawn Async Post-Mortem Task
    DOC->>HUB: Write gs://<PROJECT_ID>-telemetry/reports/ & insert into sre_releases.incident_postmortems
```

---

## 📑 4. Telemetry Timeline Integrity & Dual GCS + BigQuery Archival

To eliminate arbitrary UI click timestamps and avoid redundant secondary telemetry API calls during post-mortem generation:
1. **`incident_start_time`**: Extracted directly from the earliest matching error log event or metric anomaly timestamp during triage.
2. **`detection_time`**: Recorded when `rca-telemetry-expert` initiates triage.
3. **`mitigation_executed_time` & `recovery_verified_time`**: Recorded by `remediation-executor` upon verifying healthy post-remediation state.
4. **Dual Persistence (`archive_postmortem_report`)**:
   - Writes the formatted GitHub Flavored Markdown report to **`gs://<PROJECT_ID>-telemetry/reports/post_mortem_<INCIDENT_ID>.md`**.
   - Inserts a structured row containing `mttd_seconds`, `mttr_seconds`, `pam_grant_name`, and `report_gcs_uri` into **`<LOGGING_PROJECT_ID>.sre_releases.incident_postmortems`** (`europe-west1`).
