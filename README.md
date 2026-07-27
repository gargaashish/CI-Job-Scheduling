# AI-Assisted CI Job Scheduling on RFKK_MA_SCHEDULER

An AI-orchestration layer on top of SAP's existing FI-CA / Convergent Invoicing mass-activity
scheduler (`RFKK_MA_SCHEDULER`). Business users describe what they want in plain language
("run correspondence print for SG now", "schedule Malaysia print for 5pm"); the system maps
that to a governed, pre-approved SE38 variant, requires explicit confirmation, and only then
schedules the real SAP background job — never inventing programs, variants, or parameters.

See [`docs/ai_ci_job_scheduling_prd.md`](docs/ai_ci_job_scheduling_prd.md) for the product
requirements and [`docs/ai_ci_job_scheduling_design.md`](docs/ai_ci_job_scheduling_design.md)
for the technical design, corrected against what was actually found live in the SAP system
(package `ZFICA_IF`).

## Status

| Layer | State |
|---|---|
| Data model (`ZCI_JOB_VAR`, `ZCI_JOB_AUD`, `ZCI_JOB_TOK`) | Active in SAP |
| Core ABAP classes (repo, recommender, confirmation, audit, scheduler) | Active in SAP |
| Live variant discovery from `RFKK_MA_SCHEDULER` (via `RS_VARIANT_ADMIN_DATA`) | Active in SAP |
| RAP CDS interfaces, BDEFs, projections, service definition | Active in SAP |
| RAP behavior pool **local class logic** (`lhc_variant`, `lhc_request`/`lsc_request`/`lcl_buffer`) | Active in SAP (pasted + activated 2026-07-27, transport `S4HK903272`) |
| OData V4 service binding (`ZCI_JOB_SCHED_UI`) | Active + **published** in SAP (created via ADT API 2026-07-27); service URL `/sap/opu/odata4/sap/zci_job_sched_ui/srvd/sap/zci_job_sched_srvd/0001/` |
| Frontend | **Wired to the live OData service** (2026-07-27) via a local Node proxy (`frontend/server.mjs`): variants, recommend, confirm, and the request ledger all come from SAP. Run: `SAP_ENV_FILE=<path-to-sap-.env> node frontend/server.mjs` → http://localhost:8791 |
| **End-to-end scheduling** | **Working and verified live 2026-07-27.** Chat request → real recommendation → confirm → real `RFKK_MA_SCHEDULER` background job in SM37, with job name/count flowing back into the ledger. Proven jobs: `ZCI_JOB_SCHED` / `18030200` (SG, finished), `18052300` (MY), `18073400` (SG, from the UI) |

### Verified end-to-end trace (2026-07-27)

```
UI  "Run correspondence print for SG now"
 -> OData  POST /Requests/…recommend        -> SG_PRINT_TEMP, token issued, ZCI_JOB_TOK row ISSUED
 -> UI     "Run now"
 -> OData  POST /Requests(<token>)/…confirmSchedule -> accepted, QUEUED
 -> ABAP   ZCL_CI_JOB_SCHEDULER: JOB_OPEN + JOB_SUBMIT + JOB_CLOSE
 -> SAP    TBTCO ZCI_JOB_SCHED/18073400, TBTCP step RFKK_MA_SCHEDULER variant SG_PRINT_TEMP
 -> UI     ledger row "SG_PRINT_TEMP · ZCI_JOB_SCHED / 18073400 · EXECUTED"
```

## Repository layout

```
abap/
  tables/            DDIC tables (variant registry, audit log, confirmation tokens)
  classes/            Core business logic (governed, callable independent of RAP)
  cds/
    abstract/         Action parameter/result shapes for the RAP behavior definitions
    interface/         Root CDS views (ZI_*) backing the RAP entities
    projection/         Consumption views (ZC_*) exposed to the OData service
  bdef/                Behavior definitions for all four CDS entities
  behavior_pools/      Behavior pool classes; *.PENDING.abap = drafted but not yet
                       pasted into SAP (blocked on a tool limitation, see docs)
  srvd/                OData service definition
  reports/             Seed, test-flow, and dispatch/recovery reports (SE38)
  function_groups/     ZFG_CI_JOB - optional tRFC wrapper (not currently called)
docs/                  PRD, technical design, and the manual steps needed to finish
                       the RAP layer
frontend/              Standalone HTML/CSS/JS UX prototype (no build step, open directly)
```

## Real SAP grounding

This isn't a from-scratch mockup — every architectural decision here was checked against
what actually exists in a connected SAP system: `RFKK_MA_SCHEDULER`'s real source (no
country or date/time fields on its own selection screen — those live in the chosen
variant), four real variants already configured (`SG_PRINT_TEMP`, `SGCORP_PRNTTMP`,
`MY_PRINT_TEMP`, `PH_PRINT_TEMP`, all AKTYP `COPR`), and an existing proven RAP pattern in
this codebase (`ZBP_CM_CASE`) that the behavior pools here deliberately mirror.

## Known open items

- Authorization object `Z_CI_JOB` (fields `ACTVT`/`COUNTRY`/`AKTYP`/`RISKLVL`) created
  2026-07-27 (`AUTHX` field `RISKLVL`, `TOBJ`/`TOBJT` in class `FI`), and `SAP_ALL` regenerated
  via `RSUSR406` — **done, authorization now passes**. Still outstanding for real users: a
  proper PFCG role granting `Z_CI_JOB` per country/risk instead of relying on `SAP_ALL`.
- Two bugs found and fixed 2026-07-27 while proving the flow end to end:
  - `ZCL_CI_JOB_RECOMMENDER=>pick_most_recently_run` returned an **empty** variant whenever two
    variants tied on `rank_weight` (the SG case) and `ZCI_JOB_AUD` had no successful runs: its
    fallback was gated on a stale `sy-subrc` from an aggregate `SELECT`, which is always 0.
  - `ZCL_CI_JOB_SCHEDULER=>SCHEDULE` used the `SUBMIT` statement, which is **illegal inside the
    RAP save sequence** — `confirmSchedule` dumped with `BEHAVIOR_ILLEGAL_STATEMENT`. Replaced
    with FM `JOB_SUBMIT`, which also records the real governed variant name on the job step
    (`SUBMIT` stored an anonymous snapshot variant `&0000000000001`).
- Registry data fixed 2026-07-27: the four truncated seed rows (`MY_PRINT` etc., from before
  `VARIANT_KK` was widened to CHAR14) are deactivated as DEPRECATED; the four full-name rows
  (`MY_PRINT_TEMP`, `PH_PRINT_TEMP`, `SG_PRINT_TEMP`, `SGCORP_PRNTTMP`) are active.
- What distinguishes `SG_PRINT_TEMP` from `SGCORP_PRNTTMP` (likely a different company
  code/legal entity within Singapore) is unconfirmed.
- ~~The two behavior-pool local classes and the OData service binding~~ **Done** — see the
  completion note at the top of `docs/manual_rap_steps.md`; the OData V4 service is live.
