# Pipeline diagram

**Finding:** every change passes the same checks twice before it reaches users.

**Why it exists:** a wrong balance is the worst bug this app can have, and Claude Code writes most
of the code, so automated gates decide what ships. The database deploys first, after your
approval, so a new app version never calls a table that does not exist yet.

**Where it is used:** gate 1 is `/check` and `scripts/check.sh`; gate 2 is
`.github/workflows/ci.yml`; releases are `deploy.yml` (web and database) and `release-mobile.yml`
(version tags). Protect `main` so a merge needs a green CI run.

```mermaid
flowchart TB
  subgraph Local["1. On your computer: VS Code + Claude Code"]
    A["Pick next task<br/>MEMORY.md and ROADMAP.md"] --> B["Plan first<br/>Plan mode, /start-phase N"]
    B --> C["Build a slice<br/>code and tests"]
    C --> D{"Run /check: green?"}
    D -->|"no: fix"| C
  end

  subgraph GitHub["2. On GitHub"]
    E["Commit and push a branch<br/>MEMORY.md updated"] --> F["Pull request<br/>template checklist"]
    F --> G{"CI checks green?<br/>same checks plus web builds"}
    G -->|"no: fix and push"| E
    G -->|"yes"| H["Review and merge to main"]
  end

  subgraph Release["3. Release from main: GitHub Actions"]
    I["Database first<br/>migrations and Edge Functions<br/>waits for your approval"]
    I --> J["User web app<br/>app.your-domain"]
    I --> K["Admin web app<br/>admin.your-domain"]
    I --> L["Landing page<br/>your-domain"]
    M["Version tag, for example v1.0.0"] --> N["Mobile builds<br/>signed AAB and iOS build"]
    N --> O["Test tracks<br/>Play internal test, TestFlight"]
    O --> P["You promote to production"]
  end

  subgraph After["4. After release"]
    Q["Monitor and learn<br/>crash reports, cost monitor, user reports"]
  end

  D -->|"yes"| E
  H --> I
  I -. "when ready" .-> M
  J --> Q
  K --> Q
  P --> Q
  Q -->|"next task"| A
```
