# Workflows

Workflows chain saved HTTP requests into automated API test suites: each
step runs a request, extracts values from the response into variables,
branches on status codes or response content, and passes those variables
to later steps. A workflow run records every step's request, response and
outcome, and always runs its teardown steps — even on failure or
cancellation.

Typical use: end-to-end API lifecycle tests such as
*login → check resource → create if missing → poll until ready → assert →
clean up*.

## Concepts

| Concept | What it is |
| --- | --- |
| **Workflow** | An ordered list of steps plus inputs, teardown steps and limits. |
| **Step** | A reference to a saved HTTP request plus extraction, branching, assertion and retry configuration. |
| **Variable** | A named value usable as `{{name}}` in any request field of later steps. |
| **Extraction** | Pulls a value out of a response (`body.token`, `header.Location`, `status`, JSONPath) into a variable. |
| **Status rule** | Branches on the HTTP status: exact code, status class (2xx/4xx/…) or catch-all. |
| **Condition rule** | Branches on response content or variables; evaluated before status rules. |
| **Assertion** | A check that must hold after a step; a failure fails the step. |
| **Teardown** | Steps that always run after the main flow, best-effort, for cleanup. |
| **Run** | A recorded execution with per-step results, snapshots and timings. |

## Full YAML schema

Workflows are stored as YAML under `workflows/<workspace_id>/`. All fields
beyond `id`, `workspaceId`, `name` and `steps` are optional and default
safely; old files load unchanged.

```yaml
id: wf-acceptance
workspaceId: default-workspace
name: Pool lifecycle
description: Login, create a pool and volume, verify, clean up.

# Run inputs, overridable at run time. Defaults may use built-ins.
inputs:
  - name: pool_name
    default: "pool-{{$shortuuid}}"
    secret: false
    description: Unique pool name for this run

strictVariables: true        # fail a step before sending on unresolved {{var}}
timeoutSecs: 600             # overall run timeout
importScriptVars: true       # merge script env updates into workflow vars
failOnScriptTestFailure: true

steps:
  - id: login
    name: Login
    requestId: req-login
    maxVisits: 10            # loop guard (default 10)
    timeoutMs: 30000         # per-step HTTP timeout override
    continueOnFailure: false
    runIf:                   # skip this step unless the condition holds
      path: var.skip_login
      op: not_exists
    set:                     # set variables before the request runs
      - name: attempt
        value: "1"
    extract:
      - from: body.token     # dot-path, JSONPath ($.x), header.X, status
        to: token
        secret: true         # mask in runs and API output
        required: true       # fail the step when missing (default true)
        default: ""          # fallback when missing and not required
    expect:                  # assertions; a failure fails the step
      - path: status
        op: eq
        value: "200"
        message: login failed
    conditions:              # evaluated before status rules, first match wins
      - when:
          path: body.$.mfa.required   # JSONPath
          op: eq
          value: "true"
        action: !goto mfa
    onStatus:
      - status: 200
        action: !continue
      - status: 401
        action: !goto login          # re-login loop (bounded by maxVisits)
      - status: 500
        action: !retry
          maxAttempts: 3
          delayMs: 1000
          backoff: exponential       # fixed | exponential (capped at 30 s)
      - status: 0                    # catch-all (no statusClass)
        statusClass: 5               # …or match a whole class: 2/3/4/5
        action: !fail

teardown:                    # always runs: success, failure, cancel, timeout
  - id: delete-volume
    name: Delete volume
    requestId: req-del-vol
    runIf:
      path: var.vol_id
      op: exists

layout:                      # manual graph node positions (UI-managed)
  - stepId: login
    x: 40
    y: 80
```

### Actions

| Action | Effect |
| --- | --- |
| `!continue` | Proceed to the next step in order (the default for < 400). |
| `!goto <step_id>` | Jump to a step by id. Bounded by `maxVisits`. |
| `!stop` | End the run successfully. |
| `!fail` | End the run as failed. |
| `!retry {maxAttempts, delayMs, backoff}` | Re-run the same step after a delay. |

### Condition operators

`exists`, `not_exists`, `empty`, `not_empty`, `eq`, `ne`, `gt`, `gte`,
`lt`, `lte`, `contains`, `not_contains`, `matches` (regex).

Numeric comparisons parse both sides as numbers when possible. Paths:
`body.*` (dot-path or JSONPath starting with `$`), `header.*`
(case-insensitive), `status`, `var.<name>`.

## The acceptance example

Login → check pool exists → create if missing → create volume → poll
until available → verify → always clean up:

```yaml
steps:
  - id: login
    requestId: req-login
    extract: [{ from: body.token, to: token, secret: true }]

  - id: check-pool
    requestId: req-check-pool        # GET /pools?name={{pool_name}}
    extract:
      - { from: "body.$.pools[0].id", to: pool_id, required: false }
    conditions:
      - when: { path: "body.$.pools", op: empty }
        action: !goto create-pool
    onStatus:
      - { status: 200, action: !goto create-volume }

  - id: create-pool
    requestId: req-create-pool       # POST /pools {"name":"{{pool_name}}"}
    extract: [{ from: body.id, to: pool_id }]
    set: [{ name: pool_created, value: "true" }]
    onStatus: [{ status: 201, action: !continue }]

  - id: create-volume
    requestId: req-create-volume     # POST /pools/{{pool_id}}/volumes
    extract: [{ from: body.id, to: vol_id }]
    onStatus: [{ status: 202, action: !continue }]

  - id: poll
    requestId: req-poll              # GET /volumes/{{vol_id}}
    maxVisits: 20
    onStatus:
      - { status: 202, action: !goto poll }
      - { status: 200, action: !continue }

  - id: verify
    requestId: req-poll
    expect:
      - { path: status, op: eq, value: "200" }
      - { path: body.status, op: eq, value: available,
          message: volume never became available }

teardown:
  - id: delete-volume
    requestId: req-del-volume        # DELETE /volumes/{{vol_id}}
    runIf: { path: var.vol_id, op: exists }
  - id: delete-pool
    requestId: req-del-pool          # DELETE /pools/{{pool_id}}
    runIf: { path: var.pool_created, op: eq, value: "true" }
```

Note the separate `verify` step: assertions run on *every* visit of a
step, so an assertion that only holds at the end of a poll loop belongs
in its own step after the loop.

## Variable precedence

Later wins:

1. Built-ins (evaluated once per run)
2. Environment variables
3. Input defaults
4. Input overrides (passed at run time)
5. Accumulated workflow variables — extractions, script updates, `set`

## Built-in variables

| Variable | Value |
| --- | --- |
| `{{$uuid}}` | Random UUID v4 |
| `{{$shortuuid}}` | First 8 hex chars of a UUID |
| `{{$timestamp}}` | Unix seconds |
| `{{$isoTimestamp}}` | RFC 3339 timestamp |
| `{{$randomInt}}` | Random u32 |

Use them for unique-per-run names: `pool-{{$shortuuid}}`.

## Secret masking

A variable is secret when its extraction sets `secret: true` or its name
matches `(?i)(token|secret|password|passwd|authorization|api[-_]?key|cookie|bearer)`.
Secret values appear as `***` in persisted runs, API output and live
progress events. Request/response snapshots (64 KB truncated) also mask
Authorization-style headers and every occurrence of a secret value.

## Limits and safety

- **Loop guard**: a step runs at most `maxVisits` times per run
  (default 10) — polling loops can't spin forever.
- **Run timeout**: the whole run stops after `timeoutSecs` (default 600).
- **Unhandled error statuses**: a response ≥ 400 with no matching rule
  fails the run instead of silently continuing.
- **One active run per workflow**: starting a second run errors; cancel
  the first with `cancel_workflow_run`.
- **Validation before every run**: error-severity issues (missing goto
  targets, deleted requests, invalid regex/JSONPath, unbounded retries,
  exit-less goto cycles, …) block the run. Warnings (unreachable steps,
  undefined variables the environment may provide, built-in shadowing)
  are reported but don't block.
- **Retention**: the newest `workflowRunRetention` runs per workflow are
  kept (default 50; Settings).

## MCP tools

`list_workflows`, `get_workflow`, `save_workflow`, `delete_workflow`,
`run_workflow` (accepts `inputs` overrides), `cancel_workflow_run`,
`validate_workflow`, `list_workflow_runs`.
