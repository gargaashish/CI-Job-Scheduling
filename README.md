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
| Frontend | Clickable UX prototype only (`frontend/ci_dispatch_console.html`), simulated backend responses — not wired to the real OData service yet |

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
  reports/             One-time seed + test-flow executable reports (SE38)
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

- Authorization object `Z_CI_JOB` (fields `ACTVT`/`COUNTRY`/`AKTYP`/`RISKLVL`) doesn't exist
  yet — needs SU21/PFCG setup. Until then, every authorization check fails closed.
- What distinguishes `SG_PRINT_TEMP` from `SGCORP_PRNTTMP` (likely a different company
  code/legal entity within Singapore) is unconfirmed.
- The two behavior-pool local classes and the OData service binding need to be finished
  by hand in Eclipse ADT — see `docs/manual_rap_steps.md` for exact steps and code.
