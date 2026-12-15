# 🛡️ NovaSRE — Agent Registration & Verification Guide (`europe-west1` Edition)

This guide provides step-by-step instructions for registering and verifying the **`outage-simulator`** and **`rca-telemetry-expert`** Vertex AI Reasoning Engines in your **Gemini Enterprise** web application.

---

## 📋 Dynamic Component & Environment Discovery

Extract your deployment's active live identifiers from your runtime host project (`<PROJECT_ID>`, region `europe-west1`):

```bash
# Set target Runtime Host Project, Central Audit Hub, and Region
export GCP_PROJECT_ID="your-gcp-project-id"
export LOGGING_PROJECT_ID="your-audit-logging-project-id"
export GCP_REGION="europe-west1"
export GCP_PROJECT_NUM="$(gcloud projects describe "$GCP_PROJECT_ID" --format='value(projectNumber)')"

# Extract active Reasoning Engine URNs from Vertex AI in europe-west1 (or read local deployed_urns.json)
export SIM_URN=$(curl -4 -s -H "Authorization: Bearer $(gcloud auth print-access-token)" \
  "https://${GCP_REGION}-aiplatform.googleapis.com/v1beta1/projects/${GCP_PROJECT_NUM}/locations/${GCP_REGION}/reasoningEngines" \
  | grep -B 1 '"displayName": "outage-simulator"' | grep 'projects/' | grep -o 'projects/[^"]*' | head -n 1)

export RCA_URN=$(curl -4 -s -H "Authorization: Bearer $(gcloud auth print-access-token)" \
  "https://${GCP_REGION}-aiplatform.googleapis.com/v1beta1/projects/${GCP_PROJECT_NUM}/locations/${GCP_REGION}/reasoningEngines" \
  | grep -B 1 '"displayName": "rca-telemetry-expert"' | grep 'projects/' | grep -o 'projects/[^"]*' | head -n 1)

export RCA_A2A_URL="https://${GCP_REGION}-aiplatform.googleapis.com/v1beta1/${RCA_URN}/a2a"

echo "========================================================"
echo "Runtime Host Project ID:            $GCP_PROJECT_ID ($GCP_PROJECT_NUM)"
echo "Central Logging & Audit Hub:        $LOGGING_PROJECT_ID"
echo "GCP Region:                         $GCP_REGION"
echo "Outage Simulator URN:               $SIM_URN"
echo "RCA Telemetry Expert URN:           $RCA_URN"
echo "RCA Telemetry Expert A2A URL:       $RCA_A2A_URL"
echo "OAuth Redirect URI:                 https://vertexaisearch.cloud.google.com/oauth-redirect"
echo "========================================================"
```

### Component Reference Matrix

| Component | Description | Format / Value |
| :--- | :--- | :--- |
| **Runtime Host Project ID** | Spoke project hosting Reasoning Engines & GKE | `<PROJECT_ID>` (`<PROJECT_NUMBER>`) |
| **Central Audit & Logging Hub** | Hub project hosting `sre_releases` BQ & Audit Sinks | `<LOGGING_PROJECT_ID>` (`central-audit-hub`) |
| **GCP Region** | Region hosting Vertex AI Reasoning Engines & GKE | `europe-west1` |
| **Per-Agent Service Accounts** | 4 Least-Privilege SAs in `<PROJECT_ID>` | `sre-investigator-sa`, `sre-remediator-sa`, `sre-reporter-sa`, `sre-simulator-sa` |
| **Gemini Models** | Verified Vertex AI Model Tiering | `gemini-2.5-flash` (default) / `gemini-3.1-pro-preview` (Tier 3) |
| **OAuth 2.0 Redirect URI** | Authorized redirect endpoint for 3LO | `https://vertexaisearch.cloud.google.com/oauth-redirect` |
| **Outage Simulator Engine URN** | Serverless runtime URN for Chaos Engine | `projects/<PROJECT_NUMBER>/locations/europe-west1/reasoningEngines/<SIM_ENGINE_ID>` |
| **RCA Telemetry Expert URN** | Serverless runtime URN for Diagnostician | `projects/<PROJECT_NUMBER>/locations/europe-west1/reasoningEngines/<RCA_ENGINE_ID>` |
| **RCA Telemetry Expert A2A URL** | Direct HTTP+JSON A2A protocol endpoint | `https://europe-west1-aiplatform.googleapis.com/v1beta1/<RCA_URN>/a2a` |

---

## 🔑 Step 1: Create OAuth 2.0 Web Client Credentials

The `rca-telemetry-expert` agent executes operations on behalf of the signed-in operator using Three-Legged OAuth (3LO).

1. Open the Google Cloud Console **APIs & Services -> Credentials** page (`https://console.cloud.google.com/apis/credentials?project=<PROJECT_ID>`).
2. If prompted to configure the **OAuth consent screen**:
   - Choose **Internal** (scoped to your Google Cloud organization, e.g., `example.com`) and click **Create**.
   - Set **App name**: `NovaSRE Assistant`.
   - Provide your support and developer contact email address.
3. In the **Credentials** page:
   - Click **+ Create Credentials** → **OAuth client ID**.
   - Set **Application type**: **Web application**.
   - Set **Name**: `Gemini Enterprise SRE Client`.
   - Under **Authorized redirect URIs**, add:
     ```text
     https://vertexaisearch.cloud.google.com/oauth-redirect
     ```
   - Click **Create** and securely store the **Client ID** and **Client Secret** in Google Cloud Secret Manager (`gcloud secrets`).

---

## 🤖 Step 2: Register the Outage Simulator in Gemini Enterprise

1. Open your Gemini Enterprise administrative console or Agent Gallery.
2. Click **Add Custom Agent** → **Agent Runtime** (Vertex AI Reasoning Engine).
3. Enter the registration parameters:
   - **Agent Name**: `outage-simulator`
   - **Display Name**: `NovaSRE Chaos Engine (11 Scenarios)`
   - **Reasoning Engine Resource Name / URN**: Use your resolved `$SIM_URN`:
     ```text
     projects/<PROJECT_NUMBER>/locations/europe-west1/reasoningEngines/<SIM_ENGINE_ID>
     ```
   - **Description**:
     ```text
     NovaSRE Chaos Engine (europe-west1). Injects 11 controlled failure modes across GKE Autopilot (online-boutique) and Enterprise GCP infrastructure (Direct Cloud Run IAP drift, Vertex AI 429 quota spikes, and Shared VPC / Log Sink lag).
     ```
4. Click **Save / Register**.

---

## 🩺 Step 3: Register the RCA Telemetry Expert in Gemini Enterprise

1. In the Gemini Enterprise Console, click **Add Custom Agent** → **Agent-to-Agent (A2A)**.
2. In the **OAuth 2.0 Authentication** section, provide:
   - **Client ID**: `<YOUR_CLIENT_ID_FROM_STEP_1>`
   - **Client Secret**: `<YOUR_CLIENT_SECRET_FROM_STEP_1>`
   - **Authorization URL**: `https://accounts.google.com/o/oauth2/auth?access_type=offline&prompt=consent`
   - **Token URL**: `https://oauth2.googleapis.com/token`
   - **Scope**: `https://www.googleapis.com/auth/cloud-platform`
3. In the **Agent Card** JSON field, paste the following specification (substituting `<PROJECT_NUMBER>` and `<RCA_ENGINE_ID>`):

```json
{
  "name": "rca-telemetry-expert",
  "description": "NovaSRE RCA Telemetry Expert (europe-west1). Performs dual-project root-cause analysis across the runtime host project and central audit hub, screens with Model Armor, and delegates remediation across 11 playbooks under Tier 1 Auto-Recovery and Tier 2 A2UI HITL + PAM JIT gating.",
  "version": "2.0",
  "protocolVersion": "0.3.0",
  "url": "https://europe-west1-aiplatform.googleapis.com/v1beta1/projects/<PROJECT_NUMBER>/locations/europe-west1/reasoningEngines/<RCA_ENGINE_ID>/a2a",
  "capabilities": {
    "streaming": true,
    "extensions": [
      {
        "uri": "https://a2ui.org/a2a-extension/a2ui/v0.8",
        "description": "Provides agent driven UI using the A2UI JSON format."
      }
    ]
  },
  "defaultInputModes": ["text/plain"],
  "defaultOutputModes": ["text/plain"],
  "skills": [],
  "preferredTransport": "HTTP+JSON"
}
```
4. Click **Save / Register**.

---

## 🧪 Step 4: Testing & Verification in Gemini Enterprise (11 Scenarios)

### Test A: Trigger GKE Scale Outage (`Scenario 1` — Tier 1 Auto-Recovery)
```text
@outage-simulator Run the gke-scale-outage simulation — scale the frontend deployment in namespace default in cluster online-boutique (europe-west1) to 0 replicas.
```
```text
@rca-telemetry-expert The online-boutique store in europe-west1 is returning HTTP 503 errors. Investigate root cause and remediate.
```

### Test B: Trigger Direct Cloud Run IAP Drift (`Scenario 9` — Tier 2 HITL + PAM JIT)
```text
@outage-simulator Run the gcp-cloudrun-iap-drift simulation on sre-operator-portal in europe-west1.
```
```text
@rca-telemetry-expert Direct Cloud Run IAP on sre-operator-portal is returning 403 Forbidden / 403 org_internal. Correlate audit logs in the central audit hub and propose Playbook 9 recovery.
```

### Test C: Trigger Vertex AI Quota Failover (`Scenario 10` — Tier 1 Auto-Recovery)
```text
@outage-simulator Run the gcp-vertex-quota-spike simulation in europe-west1.
```
```text
@rca-telemetry-expert Vertex AI Reasoning Engine requests are failing with HTTP 429 RESOURCE_EXHAUSTED and 404 gemini-3.7-flash. Correlate with agent_analytics in the central audit hub and execute Playbook 10 failover.
```
