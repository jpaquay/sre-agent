# Engineering Learnings & Operational Notes — `sre-agent`

| Field | Value |
| :--- | :--- |
| **Module** | `sre-agent` |
| **Primary Region** | `europe-west1` |
| **Last Audited** | `2026-11-04` |

---

## 1. Architecture & Operational Learnings

- **Documentation Standard**: Standardized on lowercase `docs/` (`docs/LEARNINGS.md`) and canonical `AGENTS.md` with relative `GEMINI.md -> AGENTS.md` and `CLAUDE.md -> AGENTS.md` symlinks.
- **Security & FinOps Baseline**: Enforces least-privilege IAM, Secret Manager credential loading, regional anchoring in `europe-west1`, and bounded query/API resource guards.
- **AI Model Baseline**: Targets `gemini-2.5-flash` for baseline agentic reasoning and `gemini-3.1-pro-preview` for Tier 3 zero-day escalation workflows.
