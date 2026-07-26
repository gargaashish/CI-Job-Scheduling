# Design Document: AI-Assisted CI Job Scheduling on RFKK_MA_SCHEDULER

Companion to `ai_ci_job_scheduling_prd.md`. This document grounds the PRD in the actual SAP objects
found live in the connected system via ABAP Development Tools (ADT), and gives an implementation-ready
technical design.

## 0. What was verified against the live SAP system

| PRD assumption | Verified reality | Impact |
|---|---|---|
| `RFKK_MA_SCHEDULER` is the scheduler program | Confirmed. SAP-standard, package `FKK_MASSACT`, executable program "Execute Mass Activity". Not locked/modified (`upgradeFlag: false`). | PRD's core premise holds. |
| "Variants" are a flat catalog | A variant is really the triple **AKTYP (activity type) + OBJECT_KK (business object) + VARIANT_KK (ABAP program variant name)**. Each AKTYP has its own selection-screen include (`RFKK_MASS_AKTYP_<xxxx>_SEL`), field-mapping include (`_MAP`), and events include (`_EVE`), dispatched by `RFKK_MASS_ACT_DISPATCHER`. | Registry table must key on this triple, not a made-up `VARIANT_ID`. See §2. |
| CI = generic "invoicing/billing jobs" | CI = **SAP Convergent Invoicing**. Confirmed activity types live in package `FCI_JOBS`: **AKTYP 8100 = Billing** (`CL_FKK_MASS_ACTIVITY_8100`, object `FBIX`, params `FKKBIX_MAD_PARAMS`), **AKTYP 2600 = Invoicing** (`CL_FKK_MASS_ACTIVITY_GENERAL`, object `FINV`, params `FKKINV_MAD_PARAMS`), **AKTYP 2610 = Invoice Reversal**. AKTYP 0020 (`FCI_JOBS`... actually `FKK_MASSACT`/adjustment) is a different, unrelated activity (open-item adjustment). | Recommendation engine's "job type" enum should be `BILLING (8100)` / `INVOICING (2600)` / `INVOICING_REVERSAL (2610)`, not free text. |
| Future scheduling needs to be built from scratch | Both AKTYP 2600 and 8100 selection screens **already carry native date/time fields**: `P_DATUM`/`P_TIME` (runtime check), and a run-reference field (`P_RUNREF` / `P_BILLRUN_REF`). They also carry `P_XSIMU` (simulation run) and `P_XTEST` (test run) flags. | The AI layer doesn't invent scheduling semantics — it populates fields SAP already exposes. Also gives a natural place to inject our own request/correlation ID (`P_RUNREF`) for end-to-end traceability into SM37/mass-activity monitor. |
| Country-based authorization | **Resolved by direct inspection.** `RFKK_MA_SCHEDULER`'s own selection screen (`P_AKTYP`/`P_COPYD`/`P_COPYI`) has no country field at all. This landscape already has real, working variants confirming the actual convention: `SG_PRINT_TEMP`, `SGCORP_PRNTTMP`, `MY_PRINT_TEMP`, `PH_PRINT_TEMP` — **one variant per country/entity, selected by name**. Country-specific selections live in the parameter run each variant's `P_COPYD`/`P_COPYI` copies forward, not in any field the scheduler program exposes. | `ZCI_JOB_VAR.COUNTRY_CODE` is descriptive metadata for recommendation/authorization filtering, matching the variant naming convention — it is not derived from or written into any RFKK_MA_SCHEDULER field. Picking a country **is** picking a variant. |
| Existing custom objects to build on | Searched `ZCI_JOB*` — **zero hits**. Nothing exists yet. | Confirmed greenfield. The names in the PRD (`ZCI_JOB_VARIANT_REG`, etc.) are free to use as-is. |
| Connected system = client's real CI landscape | Company codes returned (`0001` SAP AG Walldorf, `0003` SAP US, `1000` RR Consultants) look like a generic/demo client, not a live production CI configuration with real SG/DE/FR variants. | Everything below is a correct **framework-level** design; the **catalog contents** (which variants exist for which country) must be populated against the real target system in Phase 1. |

## 1. Revised architecture

```
┌─────────────────────────┐
│ Conversational UI /      │  "Schedule invoicing for SG at 5 PM"
│ Fiori Portal             │
└────────────┬─────────────┘
             │ NL request
             ▼
┌─────────────────────────┐
│ Claude (intent parsing)  │  → structured intent JSON (country, AKTYP, mode, date/time)
└────────────┬─────────────┘
             │ REST/OData calls
             ▼
┌───────────────────────────────────────────────────────────┐
│ SAP Orchestration Layer (all governed, all in ABAP)         │
│                                                              │
│  ZCI_JOB_VARIANT_SRV  → variant discovery (AKTYP-aware)      │
│  ZCI_JOB_RECOMMEND_SRV → deterministic ranking + explanation │
│  ZCI_JOB_CONFIRM_SRV   → confirmation token issuance         │
│  ZCI_JOB_EXECUTE_SRV   → SUBMIT/JOBOPEN wrapper per AKTYP    │
│  ZCI_JOB_STATUS_SRV    → SM37 job status + mass-activity log │
└──────────────┬───────────────────────────┬──────────────────┘
               │                           │
               ▼                           ▼
   RFKK_MASS_ACT_DISPATCHER      ZCI_JOB_AUDIT (persisted every step)
   (AKTYP 2600 / 8100 / 2610,
    via CL_FKK_MASS_ACTIVITY_*)
```

Everything downstream of "SAP Orchestration Layer" is exactly the governed RFKK_MA_SCHEDULER /
mass-activity framework already in the system — untouched. The new layer is additive.

## 2. Data model — `ZCI_JOB_VARIANT_REG`

Keyed on the real triple, with BUKRS retained for governance/authorization even though it isn't a
selection-screen field on 2600/8100 (see §9):

| Field | Type | Purpose |
|---|---|---|
| MANDT | CLNT | Client |
| AKTYP | AKTYP_KK | Activity type: `2600` (Invoicing), `8100` (Billing), `2610` (Invoice Reversal) |
| OBJECT_KK | OBJECT_KK | Business object (`FINV`, `FBIX`) — defaulted per AKTYP, stored for clarity |
| VARIANT_KK | VARIANT_KK | Real ABAP program variant name (SE38 variant of `RFKK_MA_SCHEDULER`) |
| DISPLAY_NAME | CHAR40 | Business-friendly label, e.g. "Singapore Standard Invoicing" |
| COUNTRY_CODE | LAND1 | Country this variant is governed for (derived/confirmed via BUKRS→T001, or set explicitly if scoping is by VKONT range) |
| COMPANY_CODE | BUKRS | Optional — only meaningful if this client's variants are scoped per company code |
| PURPOSE | CHAR10 | `STANDARD` / `RETRY` / `RERUN` — disambiguates shortlists (Journey 3) |
| ACTIVE_FLAG | CHAR1 | Governance on/off |
| ALLOW_IMMEDIATE | CHAR1 | Maps to whether P_DATUM/P_TIME may be set to "now" |
| ALLOW_FUTURE | CHAR1 | Maps to whether P_DATUM/P_TIME may be set ahead |
| ALLOW_SIMULATION | CHAR1 | Whether AI may request P_XSIMU/P_XTEST = 'X' (dry-run intent) |
| RISK_LEVEL | CHAR4 | LOW/MED/HIGH — gates maker-checker |
| AUTH_GROUP | CHAR10 | Maps to custom auth object `Z_CI_JOB` (see §6) |
| VALIDATION_RULE_ID | CHAR20 | Optional pre-check hook (FR-11) |
| RANK_WEIGHT | INT4 | Tie-break scoring |
| DESCRIPTION | STRING | Business explanation, feeds FR-10 explainability |
| LAST_CHANGED_BY / AT | SYUNAME / TIMESTAMPL | Governance |

`AKTYP + VARIANT_KK` is the natural key (OBJECT_KK is functionally dependent on AKTYP).

## 3. Execution service — grounded per AKTYP

`ZCI_JOB_EXECUTE_SRV` dispatches by AKTYP rather than treating all variants the same, because 2600
and 8100 carry different parameter structures (`FKKINV_MAD_PARAMS` vs `FKKBIX_MAD_PARAMS`):

```abap
METHOD schedule.
  " 1. Validate confirmation token (ZCI_JOB_CONFIRM_SRV) — reject if expired/tampered
  " 2. Look up registry row for confirmed AKTYP + VARIANT_KK
  " 3. Build the submit parameter set for that AKTYP:
  CASE variant_row-aktyp.
    WHEN '2600'.  " Invoicing
      " override h_addons-p_datum / p_time from resolved schedule timestamp
      " override h_addons-p_runref = iv_request_id  (bridges our audit trail into FI-CA's own run ref)
      " h_addons-p_xsimu/p_xtest left as registry-governed defaults unless dry-run requested
    WHEN '8100'.  " Billing
      " same pattern against FKKBIX_MAD_PARAMS (p_billdt, p_billrun_ref, p_datum/p_time)
    WHEN '2610'.  " Invoice Reversal
      " FKKINV_REV_MAD_PARAMS — requires p_revdat/p_revr, different confirmation copy in UI
  ENDCASE.
  " 4. Immediate: SUBMIT <RFKK_MA_SCHEDULER-equivalent report> WITH variant VARIANT_KK
  "    AND selection overrides VIA JOB <jobname> NUMBER <jobcount> IMMEDIATELY.
  "    Future: same SUBMIT ... VIA JOB, JOBSTARTTIME/JOBSTARTDATE = resolved timestamp
  "    (standard BP_JOBOPEN / BP_JOBSUBMIT / BP_JOBCLOSE sequence under the hood).
  " 5. Persist ZCI_JOB_AUDIT row with job name/count returned by BP_JOBOPEN.
ENDMETHOD.
```

**Execution adapter choice, corrected against `RFKK_MA_SCHEDULER`'s actual source:** the program's own
selection screen carries only `P_AKTYP`, `P_COPYD`/`P_COPYI` (source LAUFD/LAUFI to copy parameters
from), and dunning-specific `P_MAHND`/`P_MAHNI` — there is no country field and no date/time-of-run
field on this screen at all. Country is encoded entirely in **which named variant is selected**
(confirmed live: this landscape already has `SG_PRINT_TEMP`, `SGCORP_PRNTTMP`, `MY_PRINT_TEMP`,
`PH_PRINT_TEMP` — one variant per country/entity). Each variant's `P_COPYD`/`P_COPYI` point at that
country's own prior mass-activity parameter run, which is where country-specific selections
(BUKRS/GPART/VKONT ranges, and the `P_DATUM`/`P_TIME`/run-reference fields seen on the per-AKTYP
`_SEL` includes) actually live — those fields belong to the *copied-forward parameter set*, not to
anything the orchestration layer submits or overrides directly.

This means execution is simpler than originally modeled: `ZCI_JOB_EXECUTE_SRV` does **not** need to
override any selection-screen field. It only needs to (a) pick the right variant — which, given the
above, is exactly the same thing as picking the right country — and (b) control **when** by setting the
background job's own start time via `JOB_CLOSE` (`SDLSTRTDT`/`SDLSTRTTM`/`STRTIMMED`), after
`SUBMIT RFKK_MA_SCHEDULER USING SELECTION-SET <variant> VIA JOB ... AND RETURN`. Note also that
`RFKK_MA_SCHEDULER` runs its dispatch **synchronously within the job step** (it polls `TBTCO` in
15-second `WAIT` loops for the spawned `RFKK_MASS_ACT_DISPATCHER` jobs to finish) — so the "immediate
vs. future" distinction is entirely a property of when the wrapping background job itself starts, not
of any parameter passed into the report.

`BP_EVENT_RAISE`/event-chained execution (PRD Option A) remains a valid *alternative* adapter for
cases where ops wants one mass activity to trigger another on completion, but it is not needed to
satisfy "schedule at 5 PM" — that is satisfied by ordinary background-job start-time scheduling alone.

## 4. Recommendation logic (unchanged from PRD, now with real enum)

1. Authorization match mandatory (custom auth object `Z_CI_JOB`, fields `ACTVT`/`COUNTRY`/`AKTYP`/`RISKLVL`)
2. `ACTIVE_FLAG = 'X'` mandatory
3. Exact `COUNTRY_CODE` match preferred over fallback
4. Exact `AKTYP` match mandatory (2600 vs 8100 vs 2610 are never interchangeable)
5. `PURPOSE` match (standard vs retry vs rerun)
6. `VALIDATION_RULE_ID` check passes, if set
7. Higher `RANK_WEIGHT` preferred
8. Tie-break: most recently successfully run standard variant (via `ZCI_JOB_AUDIT`)

## 5. Confirmation payload (refined field types)

```json
{
  "requestId": "REQ-20260725-0001",
  "confirmationToken": "TOKEN-ABC",
  "aktyp": "2600",
  "objectKk": "FINV",
  "variantKk": "SG_INV_STANDARD",
  "displayName": "Singapore Standard Invoicing",
  "countryCode": "SG",
  "resolvedSchedule": {
    "mode": "SCHEDULED",
    "pDatum": "20260725",
    "pTime": "170000",
    "timezone": "Asia/Singapore"
  },
  "dryRun": false,
  "explanation": "Selected because this is the active standard AKTYP 2600 invoicing variant for Singapore."
}
```

Correction: `pDatum`/`pTime` here are **our own resolved background-job start time**, passed to
`JOB_CLOSE` (`SDLSTRTDT`/`SDLSTRTTM`) — not fields submitted into `RFKK_MA_SCHEDULER` itself, which
has no such fields on its screen (see §0/§3). Keeping the same names in the payload still gives
auditors a 1:1 trace from confirmation to the job's actual scheduled start time in SM37.

## 6. Authorization design

Custom authorization object `Z_CI_JOB`:
- `ACTVT` — 01 (immediate execute) vs 02 (future schedule) vs 03 (simulation/dry-run) — kept as
  separate activities per NFR "separate privilege for immediate vs future," now including dry-run
  since that's a real, distinct capability on these screens (`P_XSIMU`/`P_XTEST`).
- `COUNTRY` — from `ZCI_JOB_VARIANT_REG-COUNTRY_CODE`
- `AKTYP` — 2600/8100/2610, not a generic "job type" string
- `RISKLVL` — LOW/MED/HIGH, gates maker-checker for HIGH

## 7. Audit log — `ZCI_JOB_AUDIT`

Same field list as the PRD, with two additions justified by what's live in the system:
- `SAP_JOBNAME` / `SAP_JOBCOUNT` — the actual values returned by `BP_JOBOPEN`, distinct from our own
  `REQUEST_ID` (needed because ops will look this up in SM37, which indexes by job name/count, not
  by our request ID).
- `P_RUNREF_USED` — the value we wrote into the standard `P_RUNREF`/`P_BILLRUN_REF` field, so a support
  analyst can go from `ZCI_JOB_AUDIT` straight to the FI-CA invoicing/billing run reference without a
  join.

## 8. Implementation plan (adjusted)

**Phase 1 — Foundation (revised):**
- Confirm with the client's FI-CA/CI functional team: (a) which AKTYPs are actually in scope beyond
  2600/8100/2610, (b) how country scoping is actually enforced for the in-scope AKTYPs today (VKONT
  number ranges? one variant per country? shared variant with runtime partner filter?) — this is a
  hard blocker for populating `ZCI_JOB_VARIANT_REG.COUNTRY_CODE` correctly and cannot be guessed.
- Create `ZCI_JOB_VARIANT_REG` per §2.
- Inventory actual SE38 variants of the relevant AKTYPs in the real target system (this connected
  system has none configured — it's a generic demo client).

**Phase 2 — Core SAP services:** as PRD, with `ZCI_JOB_EXECUTE_SRV` built per §3 (AKTYP-dispatched,
not one-size-fits-all).

**Phase 3 onward:** unchanged from PRD.

## 9. Open items requiring client confirmation (blockers, not guesses)

1. ~~Country scoping mechanism for AKTYP 2600/8100~~ — **resolved**: confirmed live that
   `RFKK_MA_SCHEDULER` variants are named per country/entity (`SG_PRINT_TEMP`, `SGCORP_PRNTTMP`,
   `MY_PRINT_TEMP`, `PH_PRINT_TEMP` exist in this system today) and country selection is entirely a
   matter of which variant is chosen.
2. **Which AKTYP the `_PRINT_TEMP` variants actually run**, and **what distinguishes `SG_PRINT_TEMP`
   from `SGCORP_PRNTTMP`** (same country, presumably different company code/legal entity within
   Singapore) — needs decoding the variants' stored parameters (`VARI` cluster contents) or a direct
   answer from whoever set them up, to populate `ZCI_JOB_VAR.AKTYP`/`COMPANY_CODE` correctly.
3. **Which AKTYPs are truly in scope beyond whatever `_PRINT_TEMP` covers** — 2600 (Invoicing), 8100
   (Billing), 2610 (Invoice Reversal) exist as CI-flavored activity types in this landscape's ABAP
   repository, but the four real variants found so far are all one naming pattern (`_PRINT_TEMP`),
   suggesting they may all target a single AKTYP (possibly a dunning-print or correspondence-print
   step, given `RFKK_MA_SCHEDULER`'s own source special-cases `MAHN`/`VMAH`/`MAKT`/`VMAK`). Needs
   confirmation before assuming 2600/8100 have real variants configured too.

## 10. What did not need to change from the PRD

Confirmation-token flow, idempotency window, chat/portal UX, error taxonomy (FR-12), and the overall
"AI recommends, SAP enforces" principle are all sound as written — none of them depended on an
assumption that turned out to be wrong. The only corrections were: what a "variant" concretely is,
what CI concretely means in this landscape, that future-scheduling is a native SAP field rather than
something to build, and that country isn't a free filter on the two core activity types.
