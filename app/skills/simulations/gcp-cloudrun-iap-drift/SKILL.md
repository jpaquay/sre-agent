---
name: gcp-cloudrun-iap-drift
description: Simulate a Direct Cloud Run IAP configuration drift (HTTP 403 Forbidden from missing service-<PROJECT_NUMBER>@gcp-sa-iap.iam.gserviceaccount.com roles/run.invoker or HTTP 403 org_internal OAuth client mismatch) without breaking live production IAP endpoints.
---

# Outage Simulation 9: Enterprise Direct Cloud Run IAP & OAuth Drift

You are executing a controlled, non-destructive **Chaos Engineering / Security Configuration Drift Simulation** in `<PROJECT_ID>` (region `europe-west1`) to test Playbook 9 (`gcp-cloudrun-iap-recovery`).

## Target Resource
* **Resource Type**: Cloud Run Service (Direct IAP Protected)
* **Resource Name**: `sre-operator-portal` (simulated via safe metadata/telemetry marker so live operator sessions are never disrupted)
* **Project ID**: `<PROJECT_ID>` (`<PROJECT_NUMBER>`)
* **Central Audit Hub**: `<LOGGING_PROJECT_ID>` (`central-audit-hub`)

## Simulation Instructions
1. When asked to execute the `gcp-cloudrun-iap-drift` simulation, inject a synthetic Direct Cloud Run IAP `403 Forbidden` / `403 org_internal` drift state and emit structured audit telemetry so `rca_telemetry_expert` can triage the anomaly safely without locking out live human operators.
2. Call your `execute_chaos_action` tool with arguments: `action_type="gcp_cloudrun_iap_drift"`, `resource_name="sre-operator-portal"`, `namespace="default"`.
3. Output a clear confirmation brief: `"OUTAGE SIMULATION SUCCESSFUL: Injected Direct Cloud Run IAP configuration drift (missing service-<PROJECT_NUMBER>@gcp-sa-iap.iam.gserviceaccount.com roles/run.invoker & 403 org_internal OAuth telemetry signature) on 'sre-operator-portal' in europe-west1."`
