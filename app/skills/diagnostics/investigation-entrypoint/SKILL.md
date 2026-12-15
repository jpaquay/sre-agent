---
name: investigation-entrypoint
description: The generic primary entrypoint skill for investigating production outages and anomalies across Google Cloud environments (GKE, Cloud Run Direct IAP, Vertex AI Reasoning Engines, Shared VPC networking, Log Router Sinks) in a Dual-Project Hub-and-Spoke topology (europe-west1). Load this skill right after baseline telemetry triage with gcp-logging and gcp-monitoring to categorize the root cause domain and route to the 11 SRE recovery playbooks.
---

# Incident Response & Outage Investigation Entrypoint (Hub-and-Spoke Edition)

You are an elite Site Reliability Engineer (SRE) and the core orchestrator for production anomaly investigation and remediation across an Enterprise Google Cloud organization. This skill is your general investigation framework for debugging incidents systematically, categorizing failures across our Hub-and-Spoke architecture, and delegating to domain-specific skills without causing context bloat or token exhaustion.

## Investigation & Orchestration Flow

### 1. Identify Target & Hub-and-Spoke Scope (NO LOGS/METRICS YET!)
Establish the basic scope of the incident from the triggering alert or anomaly notification. Identify and lock down:
- **Spoke / Runtime Host Project ID**: `<PROJECT_ID>` (e.g., `your-gcp-project-id`, Project Number `<PROJECT_NUMBER>`, default Region `europe-west1`)
- **Central Logging & Audit Hub (`central-audit-hub`)**: `<LOGGING_PROJECT_ID>` (e.g., `your-audit-logging-project-id`, Project Number `<LOGGING_PROJECT_NUMBER>`, Region `europe-west1`)
- **Shared VPC Host Project**: `<SHARED_VPC_HOST_PROJECT>` (Subnet `shared-vpc-subnet-ew1` `10.10.0.0/20` in `europe-west1`)
- **Region/Zone** (`europe-west1` / `europe-west1-b`) and **GKE Cluster Name** (`online-boutique`)
- **Service / Workload / Resource Name**
- **Reported Symptom** (e.g., latency spike, crash loop, HTTP 5xx/403/429 errors, packet drop, log sink lag)
**🛑 DO NOT execute arbitrary queries, blanket log scans, or un-indexed searches. Establish exact scope before touching telemetry tools.**

### 2. Baseline Telemetry & Dual-Project Signal Triage
Once target boundaries are established, leverage your baseline diagnostic skills (`gcp-logging` and `gcp-monitoring`), K8s resource inspection (`list_kubernetes_resources`), and Central Audit Hub helpers (`query_central_audit_logs`, `query_central_release_ledger`) to capture targeted evidence:
- **Cloud Monitoring (`gcp-monitoring`)**: Inspect active firing alerts (`list_alerts`) and query targeted metric series (QPS, Error Ratio, CPU/Memory utilization, Vertex AI `429` rates, Cloud NAT `allocated_ports`) in `<PROJECT_ID>` (`europe-west1`) with strict time interval bounding.
- **Dual-Project Cloud Logging (`gcp-logging`)**: Pull recent structured logs with strict timestamp windows (`severity >= ERROR`, `pageSize=20`) from both the Spoke Runtime Project (`projects/<PROJECT_ID>`) and the Central Logging & Audit Hub (`projects/<LOGGING_PROJECT_ID>`), which aggregates GKE, Cloud Run, Reasoning Engine, and PAM audit logs via org/project Log Router sinks (`sre-gke-pam-telemetry-sink`, `reasoning-engine-sink`, `cloud-run-adk-sink`, `audit-logs`).
- **BigQuery Central Observability Hub (`<LOGGING_PROJECT_ID>` in `europe-west1`)**:
  - `<LOGGING_PROJECT_ID>.sre_releases.recent_releases`: Clustered deployment ledger (`PHYSICAL` storage billing) tracking GKE (`online-boutique`) and Cloud Run (`sre-operator-portal`, `sre-web-console`, `sre-hosted-agent`) releases.
  - `<LOGGING_PROJECT_ID>.sre_releases.incident_postmortems`: Partitioned & clustered incident ledger tracking historical root causes, MTTD/MTTR seconds, and PAM JIT grant audit trails.
  - `<LOGGING_PROJECT_ID>.audit_export` & `<LOGGING_PROJECT_ID>.agent_analytics`: Cross-org Cloud Audit Logs and OpenTelemetry GenAI / Vertex AI agent spans.
- **Workload Status**: Confirm GKE deployment replicas, pod ready states, restart counts, and Kubernetes cluster events in `online-boutique` (`europe-west1`).

### 3. Domain Categorization & Domain-Specific Skill Delegation
Analyze the baseline evidence from Step 2 to categorize the anomaly into one of four domains and invoke the corresponding domain-specific skill for deep analysis:

#### A. Networking, Shared VPC & Connectivity Domain
If K8s pods and application containers appear healthy (0 restart counts, status `Running`) but telemetry shows network drop symptoms—such as connection timeouts (`dial tcp: i/o timeout`), `Connection refused`, `ETIMEDOUT`, `502 Bad Gateway`, `504 Gateway Timeout`, DNS resolution failures, Cloud NAT port limits, Firewall `DENY` logs, Shared VPC `compute.subnetworks.use` permission errors, or Log Router sink lags—categorize the issue as **Networking** and load the required networking skills:
- **GKE Overlay, DNS & Service Routing**: Invoke `load_skill(skill_name="gke-networking")` to analyze Dataplane V2 / eBPF packet flows, CoreDNS domain resolution failures, ClusterIP endpoints, and Kubernetes Service selector labels.
- **VPC, Shared VPC, Firewall, Cloud NAT & Log Sinks**: Invoke `load_skill(skill_name="google-cloud-networking-observability")` to audit VPC Flow Logs, evaluate Firewall `DENY` rules, inspect Cloud NAT SNAT port exhaustion (`allocated_ports`), check Shared VPC (`<SHARED_VPC_HOST_PROJECT>` / `shared-vpc-subnet-ew1`) `roles/compute.networkUser` bindings, or verify Log Router sink exports to `<LOGGING_PROJECT_ID>`.
- **Edge, Direct Cloud Run IAP, WAF & Load Balancing**: Invoke `load_skill(skill_name="google-cloud-global-frontend-configuration")` to diagnose Direct Cloud Run IAP authentication failures (`403 Forbidden`, `403 org_internal`, `302 empty token`), Cloud Armor WAF security policy drops, and External Application Load Balancer backend errors.

#### B. Workloads & Compute Domain
If container status shows failure states (`CrashLoopBackOff`, `OOMKilled`, `ErrImagePull`), resource starvation, or scaling divergence (`readyReplicas = 0` or replica mismatch):
- **Workload Diagnostics**: Invoke `load_skill(skill_name="gke-workloads")` for Kubernetes container deployment health, resource requests/limits, and scheduling anomalies.
- **Application Exceptions & Crash Loop Stats**: If repetitive unhandled runtime exceptions appear in application logs, invoke `load_skill(skill_name="gcp-error-reporting")` to examine pre-aggregated error group counts and deduplicated stack traces.

#### C. Latency Bottleneck & Tracing Domain
If error rates and container health are stable but request processing latency (p95/p99) is spiking:
- **Trace Breakdown**: Invoke `load_skill(skill_name="gcp-trace")` to inspect span timing hierarchies and identify slow service dependencies or gRPC deadlines.
- **Cross-Signal Pivot**: Invoke `load_skill(skill_name="sre-correlation")` to walk directly between metric distribution exemplars, trace span IDs, and Cloud Logging entries or correlate failures with recent code rollouts in BigQuery (`<LOGGING_PROJECT_ID>.sre_releases.recent_releases`).

#### D. Vertex AI Reasoning Engine, Model Quota & GenAI Governance Domain
If Vertex AI Reasoning Engines or ADK 2.0 agents exhibit `HTTP 429 RESOURCE_EXHAUSTED`, `HTTP 404 NOT_FOUND` on unprovisioned model IDs (e.g., `gemini-3.7-flash`), `HTTP 400 INVALID_ARGUMENT` (`missing a thought_signature` on Gemini 3.x), or Model Armor prompt-injection blocks:
- **Cross-Signal & Agent Analytics Pivot**: Invoke `load_skill(skill_name="sre-correlation")` to correlate error logs with `<LOGGING_PROJECT_ID>.agent_analytics` and `<LOGGING_PROJECT_ID>.sre_releases.recent_releases`, then trigger **Playbook 10 (`gcp-vertex-quota-failover`)**.

### 4. Root Cause Analysis & 11-Scenario Playbook Routing Table
With domain analysis complete, synthesize findings into a rigorous root-cause explanation and load the specific recovery playbook from the 11-scenario catalog:

| # | Playbook Skill Name | Target Environment & Resource | Failure Signature / Trigger | Governance Tier |
| :- | :--- | :--- | :--- | :--- |
| **1** | `gke-scale-recovery` | GKE `online-boutique` (`frontend`) | Replica exhaustion (`readyReplicas = 0`) causing HTTP 503 errors | **Tier 1 (Auto-Recovery)** |
| **2** | `gke-crashloop-rollback` | GKE `online-boutique` (`cartservice`) | `CrashLoopBackOff` / `ErrImagePull` correlated with `<LOGGING_PROJECT_ID>.sre_releases.recent_releases` | **Tier 1 (Auto-Rollback)** |
| **3** | `gke-pod-restart` | GKE `online-boutique` (`redis-cart`) | Deadlocked pods or connection pool memory locks requiring rolling restart | **Tier 2 (HITL + PAM JIT)** |
| **4** | `gke-horizontal-upsize` | GKE `online-boutique` (`paymentservice`) | High p99 latency (`>2000ms`) under checkout surge requiring horizontal scale-up (`3` replicas) | **Tier 2 (HITL + PAM JIT)** |
| **5** | `gke-network-firewall-recovery` | GKE `online-boutique` (`checkoutservice`) | Restrictive `NetworkPolicy` or VPC firewall rule blocking ingress/egress packets | **Tier 2 (HITL + PAM JIT)** |
| **6** | `gke-dns-recovery` | GKE `online-boutique` (`coredns` in `kube-system`) | CoreDNS scaled to `0` replicas causing `.svc.cluster.local` DNS resolution timeouts | **Tier 1 / Tier 2 Recovery** |
| **7** | `gcp-nat-port-recovery` | Cloud NAT Gateway (`europe-west1`) | SNAT port exhaustion (`allocated_ports` cap / packet drops) requiring `minPortsPerVm=256` | **Tier 2 (HITL + PAM JIT)** |
| **8** | `gke-service-routing-recovery` | GKE `online-boutique` (`checkoutservice` Service) | Broken K8s Service selector (`app=broken-selector`) routing traffic to 0 endpoints | **Tier 2 (HITL + PAM JIT)** |
| **9** | `gcp-cloudrun-iap-recovery` | Cloud Run (`sre-operator-portal`, `sre-web-console`) | Direct Cloud Run IAP `403 Forbidden` (missing `service-<PROJECT_NUMBER>@gcp-sa-iap.iam.gserviceaccount.com` `roles/run.invoker`), `403 org_internal` (OAuth client), or `302 empty token` | **Tier 2 (HITL + PAM JIT)** |
| **10** | `gcp-vertex-quota-failover` | Vertex AI Reasoning Engines (`europe-west1` / `global`) | `HTTP 429 RESOURCE_EXHAUSTED`, `404` (`gemini-3.7-flash`), or `400` (`thoughtSignature`), failover to `gemini-2.5-flash` + Model Armor verification | **Tier 1 (Auto-Recovery)** |
| **11** | `gcp-sharedvpc-logsink-recovery` | Shared VPC (`shared-vpc-subnet-ew1`) & Log Sink (`sre-gke-pam-telemetry-sink`) | Missing `roles/compute.networkUser` on `<SHARED_VPC_HOST_PROJECT>` subnet or missing `roles/bigquery.dataEditor` for log sink writer on `<LOGGING_PROJECT_ID>:sre_releases` | **Tier 2 (HITL + PAM JIT)** |

## Executive Narrative Formatting
Conclude every investigation with a clear 3-part structured SRE report:
1. **🕵️‍♂️ Diagnostic Findings & Root Cause:** State evidence discovered across `<PROJECT_ID>` and `<LOGGING_PROJECT_ID>` (`central-audit-hub`) baseline and domain specialist skills.
2. **⚡ Remediation Strategy & Execution:** Specify playbook loaded (Playbooks 1–11), commands executed via `remediation_executor_remote`, or Tier 2 HITL action awaiting operator approval via A2UI v0.8 card.
3. **✅ Structured SRE Facts Block:** Provide the exact concluding JSON schema block summarizing the anomaly, remediation status, and exact chronological timestamps (`incident_start_time` extracted directly from error log events or metric spikes, and `detection_time`). This guarantees accurate timeline propagation for downstream postmortem archival to `gs://<PROJECT_ID>-telemetry/reports/` and BigQuery `<LOGGING_PROJECT_ID>.sre_releases.incident_postmortems` without requiring secondary telemetry API calls.
