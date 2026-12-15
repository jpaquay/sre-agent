# 🏛️ NovaSRE Enterprise WAF Architecture Blueprint

**Document Version:** 2.0 (Enterprise Hardened Edition)  
**Organization:** `<ORG_DOMAIN>` (`organizations/<ORG_ID>`)  
**Runtime Host Project (Spoke):** `<PROJECT_ID>` (`<PROJECT_NUMBER>`, `europe-west1`)  
**Central Audit & Logging Hub (`central-audit-hub`):** `<LOGGING_PROJECT_ID>` (`<LOGGING_PROJECT_NUMBER>`, `europe-west1`)  

---

## 1. Google Cloud Well-Architected Framework (WAF) 5-Pillar Alignment

| WAF Pillar | Design Pattern Implemented in NovaSRE | Verification Artifact |
| :--- | :--- | :--- |
| **1. Security, Privacy & Compliance** | - **4 Dedicated Least-Privilege SAs**: `sre-investigator-sa` (Read-Only), `sre-remediator-sa` (A2A Mutating + PAM JIT), `sre-reporter-sa` (BQ/GCS Post-Mortem Writer), `sre-simulator-sa` (Chaos Engine).<br>- **Zero Org Policy Override**: Removed `constraints/iam.allowedPolicyMemberDomains` override; enforces zero `allUsers` and zero `allAuthenticatedUsers` bindings.<br>- **Model Armor Inline Screening**: `screen_prompt_with_model_armor()` blocks prompt injection (`<ce_input>` override), jailbreaks, and secret exfiltration.<br>- **PAM JIT Elevation**: Tier 2 mutating actions require A2UI v0.8 human approval and `[PAM_JUSTIFICATION]:` audit trail on the `gke-editor` entitlement with `manual_approvals`. | `terraform/modules/iam/main.tf`<br>`app/config.py`<br>`app/remediation_agent.py` |
| **2. Operational Excellence** | - **Hub-and-Spoke Multi-Project Observability**: Runtime agents execute in `<PROJECT_ID>` (`europe-west1`) while all GKE, PAM, Cloud Run, and Reasoning Engine logs and BigQuery ledgers (`sre_releases.recent_releases`, `sre_releases.incident_postmortems`) are centralized in `<LOGGING_PROJECT_ID>` (`central-audit-hub`).<br>- **Dual-Project OneMCP Routing**: Seamless cross-project telemetry correlation via `LOGGING_MCP_SERVER` and `BQ_MCP_SERVER`. | `terraform/modules/bq_seed/main.tf`<br>`app/investigator_agent.py` |
| **3. Reliability** | - **11 End-to-End Self-Healing Scenarios (35 Modular Skills)**: Covers 8 GKE Autopilot (`online-boutique`) scenarios plus 3 Enterprise GCP fleet scenarios (Direct Cloud Run IAP, Vertex AI Quota/Model Failover, Shared VPC & Central Log Sink Recovery).<br>- **Automatic Regional & Model Failover**: `GlobalGemini` fails over between `europe-west1`, `europe-west4`, and `global` using verified `gemini-2.5-flash` and `gemini-3.1-pro-preview`. | `app/skills/playbooks/*`<br>`app/skills/simulations/*`<br>`docs/ENTERPRISE_SRE_PLAYBOOKS_RUNBOOK.md` |
| **4. Performance Optimization** | - **Unified Single-Hop Investigator**: Embeds workload, networking, trace, and GCP fleet diagnostics in `rca-telemetry-expert` to eliminate extra A2A serialization hops.<br>- **Zero-Call Async Post-Mortem Compiler**: `incident-report-writer` synthesizes timelines directly from log-derived ISO 8601 timestamps without secondary telemetry API calls. | `app/investigator_agent.py`<br>`app/skills/reporting/*` |
| **5. Cost Optimization (FinOps)** | - **BigQuery `PHYSICAL` Storage Billing & Clustering**: `<LOGGING_PROJECT_ID>:sre_releases` uses `storage_billing_model = "PHYSICAL"` in `europe-west1`, with `recent_releases` clustered by `service_name, namespace` and `incident_postmortems` partitioned by `DATE(incident_start_time)` and clustered by `severity, target_resource`.<br>- **Model Tiering**: Uses `gemini-2.5-flash` for baseline triage and reserves `gemini-3.1-pro-preview` for Tier 3 novel escalations. | `terraform/modules/bq_seed/main.tf`<br>`app/config.py` |

---

## 2. Related Documentation
- [**WAF ADR & Master Implementation Plan**](WAF_ADR_AND_IMPLEMENTATION_PLAN.md)
- [**Platform Architecture & Workflow Deep-Dive**](architecture.md)
- [**Enterprise 11-Scenario SRE Operator Runbook**](ENTERPRISE_SRE_PLAYBOOKS_RUNBOOK.md)
