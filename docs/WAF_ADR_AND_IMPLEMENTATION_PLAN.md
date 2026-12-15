# 🛡️ NovaSRE Next-Gen Platform — WAF Architecture Decision Record (ADR) & Master Implementation Plan

**Document Version:** 2.0 (Enterprise Hardened Edition)  
**Date Generated:** 2026-10-05  
**Status:** 🟢 APPROVED BY PRINCIPAL SECURITY & WAF ARCHITECT  
**Baseline Upstream Repository:** `https://github.com/siri2421/sre-agent`  

---

## 🏢 1. Organization Profile & WAF Scoping

| Field | Value |
| :--- | :--- |
| **Organization** | `<ORG_DOMAIN>` (`organizations/<ORG_ID>`) |
| **Runtime Host Project** | `<PROJECT_ID>` (Project Number: `<PROJECT_NUMBER>`, Region: `europe-west1`) |
| **Central Logging & Audit Hub (`central-audit-hub`)** | `<LOGGING_PROJECT_ID>` (Project Number: `<LOGGING_PROJECT_NUMBER>`, Folder: `Security` `<SECURITY_FOLDER_ID>`) |
| **Core IaC & FinOps Hub** | `your-iac-core-project` (Project Number: `<IAC_CORE_PROJECT_NUMBER>`) |
| **Area of Technology** | `GKE_AUTOPILOT + VERTEX_AI_AGENT_ENGINE + A2A_A2UI + ONEMCP + BIGQUERY_OBSERVABILITY` |
| **Deployment Scale** | `ENTERPRISE_SCALE` (Multi-Project Hub-and-Spoke across Enterprise GCP Fleet) |
| **Primary WAF Priorities** | **Security, Operational Excellence, Reliability, Performance & FinOps** |
| **Governing Standards** | Google Cloud WAF 5 Pillars, Enterprise Agent Governance, Least-Privilege & Org Policy Compliance |

---

## 🎯 2. Executive Summary & Architectural Vision

This implementation plan upgrades [`siri2421/sre-agent`](https://github.com/siri2421/sre-agent) (**NovaSRE**) from a single-project `us-central1` prototype into an enterprise-hardened, multi-project autonomous SRE platform running natively in `europe-west1`.

```mermaid
graph TD
    subgraph FrontDoor["Operator Front Doors (europe-west1)"]
        GE["Gemini Enterprise & Agent Registry<br/>A2A + A2UI v0.8 HITL Cards"]
        COPILOT["A2A SRE Sentinel & Copilot<br/>External A2A Arena Integration"]
    end

    subgraph RuntimeHost["Runtime Host: <PROJECT_ID> (<PROJECT_NUMBER>)"]
        INV["rca-telemetry-expert<br/>SA: sre-investigator-sa (Read-Only)<br/>Model: gemini-2.5-flash / gemini-3.1-pro-preview"]
        REM["remediation-executor<br/>SA: sre-remediator-sa (A2A Mutating)<br/>PAM JIT Entitlement: gke-editor"]
        SIM["outage-simulator<br/>SA: sre-simulator-sa (Chaos Engine)<br/>11 Simulation Playbooks"]
        REP["incident-report-writer<br/>SA: sre-reporter-sa (Async Post-Mortem)<br/>Zero-Call Timeline Compiler"]
        MA["Model Armor Inline Screening<br/>PI/Jailbreak + SDP + RAI Guard"]
        GKE["GKE Autopilot: online-boutique<br/>europe-west1 (Private Nodes)"]
        GCS["GCS Bucket: <PROJECT_ID>-telemetry<br/>Playbooks & Post-Mortem Reports"]
    end

    subgraph AuditHub["Central Logging & Audit Hub: <LOGGING_PROJECT_ID> (<LOGGING_PROJECT_NUMBER> / central-audit-hub)"]
        LOGS["Central Cloud Logging Buckets<br/>_Default & _Required + Org Sinks"]
        BQ_REL["BigQuery: sre_releases.recent_releases<br/>PHYSICAL Billing + Clustered by service_name, namespace"]
        BQ_INC["BigQuery: sre_releases.incident_postmortems<br/>MTTD/MTTR Verified Timestamps & PAM Grant Audit"]
        BQ_ANALYTICS["BigQuery: agent_analytics & audit_export<br/>Cross-Org OTel Spans & Cloud Audit Logs"]
    end

    GE <-->|"3LO OAuth + A2UI v0.8"| MA
    COPILOT <-->|"A2A JSON-RPC / REST"| MA
    MA <--> INV
    GE -->|"Agent Runtime"| SIM
    INV -->|"A2A + W3C Traceparent + [PAM_JUSTIFICATION]"| REM
    INV -.->|"Async Zero-Call Post-Mortem"| REP
    INV -->|"Dual-Project OneMCP Query"| LOGS
    INV -->|"Causal Release Correlation"| BQ_REL
    INV -->|"Inspect Workloads & Traces"| GKE
    REM -->|"Declarative K8s / Compute OneMCP"| GKE
    SIM -->|"Controlled Fault Injection"| GKE
    REP -->|"Archive Markdown Report"| GCS
    REP -->|"Insert MTTD/MTTR Row"| BQ_INC
    GKE -->|"Log Router Sink"| LOGS
```

---

## 🔧 3. WAF 5-Pillar Gap Analysis & Architectural Decisions

### Decision 1: Hub-and-Spoke Multi-Project Topology (`Operational Excellence`)
- **Baseline Gap in `siri2421/sre-agent`**: Hardcoded to a single project in `us-central1` where logs, BigQuery, GKE, and Reasoning Engines are co-located.
- **Selected WAF Architecture**:
  - **Spoke / Runtime Project**: `<PROJECT_ID>` (`<PROJECT_NUMBER>`, `europe-west1`) hosts the 4 Vertex AI Reasoning Engines (`rca-telemetry-expert`, `remediation-executor`, `outage-simulator`, `incident-report-writer`), the `online-boutique` GKE Autopilot cluster, and the `<PROJECT_ID>-telemetry` / `<PROJECT_ID>-sre-playbooks` GCS buckets.
  - **Central Logging & Audit Hub (`central-audit-hub`)**: `<LOGGING_PROJECT_ID>` (`<LOGGING_PROJECT_NUMBER>`, `europe-west1`) acts as the centralized observability hub (`LOGGING_PROJECT_ID`). It receives GKE, Cloud Run, Reasoning Engine, and PAM logs via Cloud Logging sinks, and hosts the `sre_releases` BigQuery dataset (`recent_releases` and `incident_postmortems`).

### Decision 2: Decomposed Per-Agent IAM Identities, PAM JIT & Org Policy Compliance (`Security`)
- **Baseline Gap in `siri2421/sre-agent`**:
  1. Uses a single `sre-agent-runner` Service Account across all agents with standing `roles/container.developer`, `roles/bigquery.admin`, and `roles/storage.admin`.
  2. Overrides `constraints/iam.allowedPolicyMemberDomains` to `all = true` in `terraform/modules/iam/main.tf`.
- **Selected WAF Architecture**:
  1. **4 Dedicated Least-Privilege Service Accounts** in `<PROJECT_ID>`:
     - `sre-investigator-sa@<PROJECT_ID>.iam.gserviceaccount.com`: Strictly **Read-Only** (`logging.viewer`, `monitoring.viewer`, `cloudtrace.viewer`, `errorreporting.viewer`, `container.viewer`, `compute.viewer`, `mcp.toolUser`, `aiplatform.user`, `bigquery.jobUser` on `<PROJECT_ID>`, plus cross-project `roles/logging.viewer`, `roles/bigquery.dataViewer`, and `roles/bigquery.jobUser` on `<LOGGING_PROJECT_ID>`). Zero mutating GKE/Compute permissions.
     - `sre-remediator-sa@<PROJECT_ID>.iam.gserviceaccount.com`: Isolated **Mutating Worker** (`container.viewer`, `compute.viewer`, `mcp.toolUser`, `aiplatform.user`) registered as an `eligibleUser` on the `gke-editor` Privileged Access Manager (PAM) entitlement (`manual_approvals` via `var.pam_approver_principals`) for JIT `roles/container.developer` elevation with operator justification audit trails in `<LOGGING_PROJECT_ID>`.
     - `sre-reporter-sa@<PROJECT_ID>.iam.gserviceaccount.com`: Scoped **Reporting Identity** (`storage.objectAdmin` on telemetry bucket, `bigquery.dataEditor` + `bigquery.jobUser` on `<LOGGING_PROJECT_ID>.sre_releases`).
     - `sre-simulator-sa@<PROJECT_ID>.iam.gserviceaccount.com`: Scoped **Chaos Engineering Identity** (`container.viewer`, `mcp.toolUser`, `aiplatform.user`, `logging.logWriter`).
  2. **Zero Org Policy Override**: Delete `google_project_organization_policy.allow_all_domains` from `terraform/modules/iam/main.tf`. Enforce zero `allUsers` or `allAuthenticatedUsers` bindings.
  3. **Model Armor & Prompt-Injection Defense**: Add inbound/outbound prompt-injection and sensitive-data screening in `app/config.py` (`screen_prompt_with_model_armor()`) before executing tool calls or A2A delegations.

### Decision 3: Verified Vertex AI Model Routing & BigQuery FinOps Optimization (`Performance & Cost Optimization`)
- **Baseline Gap in `siri2421/sre-agent`**:
  1. Defaults to `gemini-3.7-flash` (non-existent model on Vertex AI), causing `404 Not Found` at runtime.
  2. BigQuery dataset created in `US` multi-region with unclustered tables and `LOGICAL` storage billing.
- **Selected WAF Architecture**:
  1. **Model Tiering**: Default `GEMINI_MODEL="gemini-2.5-flash"` (verified `HTTP 200 OK` in `europe-west1`, `europe-west4`, and `global`) with configurable escalation to `gemini-3.1-pro-preview` (`GEMINI_PRO_MODEL="gemini-3.1-pro-preview"`) for Tier 3 zero-shot novel root-cause analysis, and automatic regional failover (`europe-west1` $\rightarrow$ `europe-west4` $\rightarrow$ `global`).
  2. **BigQuery FinOps**: Deploy `sre_releases` in `<LOGGING_PROJECT_ID>` (`location = "europe-west1"`, `storage_billing_model = "PHYSICAL"`), with `recent_releases` clustered by `service_name, namespace` and `incident_postmortems` partitioned by `DATE(incident_start_time)` and clustered by `severity, target_resource`.

### Decision 4: Expanded 11-Scenario Playbook Catalog (8 GKE + 3 Enterprise GCP Fleet) (`Reliability`)
- Expand the 29 skills in `app/skills/` to **35 modular skills** by adding 3 Enterprise GCP remediation playbooks and 3 matching simulation skills:
  - **Playbook 9 (`gcp-cloudrun-iap-recovery`) & Sim 9 (`gcp-cloudrun-iap-drift`)**: Diagnoses and remediates Direct Cloud Run IAP `403 Forbidden` (missing `service-<PROJECT_NUMBER>@gcp-sa-iap.iam.gserviceaccount.com` `roles/run.invoker`), `403 org_internal` (system OAuth client vs custom OAuth client), and `302 empty token` on Nginx upstream proxies.
  - **Playbook 10 (`gcp-vertex-quota-failover`) & Sim 10 (`gcp-vertex-quota-spike`)**: Diagnoses Vertex AI `HTTP 429 RESOURCE_EXHAUSTED`, unprovisioned model IDs (`404`), or Gemini 3.x missing `thoughtSignature` `HTTP 400`, and executes regional/model failover (`global` $\leftrightarrow$ `europe-west1`, `gemini-2.5-flash`) + Model Armor Floor Settings verification.
  - **Playbook 11 (`gcp-sharedvpc-logsink-recovery`) & Sim 11 (`gcp-sharedvpc-logsink-lag`)**: Diagnoses Shared VPC (`<SHARED_VPC_HOST_PROJECT>` / `shared-vpc-subnet-ew1`) subnet `networkUser` IAM drift and centralized `<LOGGING_PROJECT_ID>` Log Router sink writer identity permissions.

---

## 🐝 4. Modular Ownership Summary

| Component | Ownership Scope | Definition of Done |
| :--- | :--- | :--- |
| **`infra-iam`** | `terraform/**` (`main.tf`, `variables.tf`, `outputs.tf`, `modules/*`) | All Terraform modules updated for `europe-west1`, parameterized `logging_project_id` & `pam_approver_principals`, 4 SAs, and zero org-policy override; `terraform validate` passes. |
| **`core-agents`** | `app/config.py`, `app/investigator_agent.py`, `app/remediation_agent.py`, `app/outage_simulator_agent.py`, `app/sre_supervisor.py`, `deploy_a2a.py` | Dual-project config (`PROJECT_ID`, `LOGGING_PROJECT_ID`, `LOCATION="europe-west1"`, `GEMINI_MODEL="gemini-2.5-flash"`), Model Armor guard, BigQuery `incident_postmortems` writer, 11 skills wired into Investigator & Simulator, per-agent SA support in `deploy_a2a.py`. |
| **`playbooks-docs`** | `app/skills/**`, `README.md`, `docs/**`, `register_agent.md` | 6 GCP fleet skill directories (`SKILL.md`), updated `investigation-entrypoint` & `sre-correlation`, comprehensive runbook, blueprint, and architecture guides. |
| **`verifier`** | `tests/**` | Automated unit & WAF compliance tests verifying all 11 scenarios, Model Armor guards, dual-project routing, and Terraform compliance. |
