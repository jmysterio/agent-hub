# Lessons board

How the agents learn from their misses. Built by `python3 scripts/lessons-board.py` from the Lessons in `agents/` and `guides/playbook.md`; newest lesson: 2026-12-24. Justin runs it when he closes out a release (`agents/release-manager.md`, job 5).

```mermaid
flowchart TD
  W["⚠️ Something goes wrong<br/>(a check fails, a retry, a rejected pull request, a process miss)"] --> L["✍️ The agent writes a lesson<br/>(dated, in its rulebook or the playbook)"]
  L --> D["☀️ Dan reads it in the morning post<br/>(and flags repeats)"]
  D --> R["🗓️ Saturday review<br/>trims the lessons, lasting ones become rules"]
  R -. "fewer repeats" .-> W

  classDef me fill:#fde68a,stroke:#b45309,color:#111
  class R me
```

A lesson whose title ends with "(repeat)" counts under Repeats, and its row is marked ⟲.

| Agent | Role | Lessons | Repeats | Newest lesson |
|---|---|---|---|---|
| Dan | Project Manager | 3 | 0 | 2026-12-24 |
| Okufre | Solution Architect | 3 | 0 | 2026-12-19 |
| **Jesse** | Developer | 10 | **1** ⟲ | 2026-12-24 |
| Hyma | QA | 0 | 0 | none yet |
| Marie | Design | 1 | 0 | 2026-12-17 |
| Vera | Security | 0 | 0 | none yet |
| Justin | Release Manager | 4 | 0 | 2026-12-17 |

Not signed: 1 (playbook lessons that don't start with an agent's name).
