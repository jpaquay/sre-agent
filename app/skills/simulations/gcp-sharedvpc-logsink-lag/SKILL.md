---
name: gcp-sharedvpc-logsink-lag
description: Simulate a Shared VPC subnet IAM drift (missing roles/compute.networkUser on shared-vpc-subnet-ew1 in <SHARED_VPC_HOST_PROJECT>) and Cloud Logging sink export lag to <LOGGING_PROJECT_ID> (central-audit-hub).
---

# Outage Simulation 11: Shared VPC Subnet Drift & Central Log Sink Lag

You are executing a controlled **Chaos Engineering / Hub-and-Spoke Observability & Shared VPC Drift Simulation** across `<PROJECT_ID>` and `<LOGGING_PROJECT_ID>` (`central-audit-hub`) in `europe-west1` to test Playbook 11 (`gcp-sharedvpc-logsink-recovery`).

## Target Resource
* **Resource Type**: Shared VPC Subnet (`shared-vpc-subnet-ew1` in `<SHARED_VPC_HOST_PROJECT>`) & Central Cloud Logging Sink (`sre-gke-pam-telemetry-sink`)
* **Resource Name**: `sre-gke-pam-telemetry-sink`
* **Runtime Project**: `<PROJECT_ID>` (`<PROJECT_NUMBER>`, `europe-west1`)
* **Central Audit Hub**: `<LOGGING_PROJECT_ID>` (`<LOGGING_PROJECT_NUMBER>`, `europe-west1`)

## Simulation Instructions
1. When asked to execute the `gcp-sharedvpc-logsink-lag` simulation, inject a simulated Shared VPC `roles/compute.networkUser` permission drift alert on `shared-vpc-subnet-ew1` (`10.10.0.0/20`) and a central log sink writer permission lag alert on `sre-gke-pam-telemetry-sink` exporting to `<LOGGING_PROJECT_ID>:sre_releases`.
2. Call your `execute_chaos_action` tool with arguments: `action_type="gcp_sharedvpc_logsink_lag"`, `resource_name="sre-gke-pam-telemetry-sink"`, `namespace="default"`.
3. Output a clear confirmation brief: `"OUTAGE SIMULATION SUCCESSFUL: Injected Shared VPC shared-vpc-subnet-ew1 networkUser drift and central log sink export lag alert targeting <LOGGING_PROJECT_ID>."`
